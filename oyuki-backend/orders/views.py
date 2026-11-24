from decimal import Decimal
from django.db import transaction
from django.contrib.auth import get_user_model
from rest_framework import status, generics
from django.utils import timezone
from rest_framework.views import APIView
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import IsAuthenticated
from drf_spectacular.utils import extend_schema

from common.responses import success_response
from cart.models import Cart
from accounts.models import Role
from accounts.permissions import IsSeller, IsAdmin, IsLogisticsAdmin, IsRider
from marketplace.models import store_profile_for
from notifications.models import NotificationType
from notifications.services import notify
from .models import (
    DeliveryUpdate, Order, OrderItem, OrderReview, OrderStatus, OrderStatusHistory, ProductReview,
)
from .serializers import (
    OrderSerializer, CheckoutSerializer, SellerOrderActionSerializer,
    AssignRiderSerializer, RiderStatusUpdateSerializer, CreateReviewSerializer,
    DeliveryUpdateCreateSerializer, DeliveryUpdateSerializer, RiderLocationSerializer,
)

ORDER_PREFETCH = ("items", "status_history", "payments", "delivery_updates__rider",
                  "review", "product_reviews")

User = get_user_model()


class CheckoutView(APIView):
    permission_classes = [IsAuthenticated]

    @extend_schema(request=CheckoutSerializer)
    def post(self, request):
        serializer = CheckoutSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        address = serializer.validated_data["delivery_address"]

        cart = Cart.objects.filter(customer=request.user).first()
        if not cart or not cart.items.exists():
            return success_response(message="Cart is empty.", status_code=400)

        items_by_seller = {}
        for item in cart.items.select_related("product", "product__seller"):
            if item.quantity > item.product.quantity_available:
                return success_response(
                    message=f"'{item.product.name}' only has {item.product.quantity_available} left.",
                    status_code=400,
                )
            store = store_profile_for(item.product.seller)
            if store and not store.is_open:
                return success_response(
                    message=f"{store.display_name} is closed right now. Remove '{item.product.name}' to continue.",
                    status_code=400,
                )
            items_by_seller.setdefault(item.product.seller_id, []).append(item)

        created_orders = []

        with transaction.atomic():
            for seller_id, items in items_by_seller.items():
                subtotal = sum(item.product.price * item.quantity for item in items)
                delivery_fee = Decimal("0.00")  # TODO: real delivery fee logic later
                total = subtotal + delivery_fee

                order = Order.objects.create(
                    customer=request.user,
                    seller_id=seller_id,
                    delivery_address=address,
                    subtotal=subtotal,
                    delivery_fee=delivery_fee,
                    total=total,
                )

                for item in items:
                    OrderItem.objects.create(
                        order=order,
                        product=item.product,
                        product_name=item.product.name,
                        unit_price=item.product.price,
                        quantity=item.quantity,
                        line_total=item.product.price * item.quantity,
                    )
                    item.product.quantity_available -= item.quantity
                    item.product.save(update_fields=["quantity_available"])

                OrderStatusHistory.objects.create(
                    order=order, status=OrderStatus.PENDING,
                    changed_by=request.user, note="Order placed.",
                )
                created_orders.append(order)

            cart.items.all().delete()

        return success_response(
            data=OrderSerializer(created_orders, many=True, context={"request": request}).data,
            message="Checkout successful.",
            status_code=status.HTTP_201_CREATED,
        )


class MyOrdersView(generics.ListAPIView):
    serializer_class = OrderSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Order.objects.filter(customer=self.request.user).order_by("-created_at") \
            .prefetch_related(*ORDER_PREFETCH)


class MyOrderDetailView(generics.RetrieveAPIView):
    serializer_class = OrderSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Order.objects.filter(customer=self.request.user).prefetch_related(*ORDER_PREFETCH)


class SellerOrdersView(generics.ListAPIView):
    serializer_class = OrderSerializer
    permission_classes = [IsSeller]

    def get_queryset(self):
        return Order.objects.filter(seller=self.request.user).order_by("-created_at") \
            .prefetch_related(*ORDER_PREFETCH)


class SellerOrderActionView(APIView):
    permission_classes = [IsSeller]

    @extend_schema(request=SellerOrderActionSerializer)
    def post(self, request, pk):
        order = Order.objects.filter(pk=pk, seller=request.user).first()
        if not order:
            return success_response(message="Order not found.", status_code=404)
        if order.status != OrderStatus.PENDING:
            return success_response(message=f"Order already {order.status}.", status_code=400)

        serializer = SellerOrderActionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        action = serializer.validated_data["action"]

        if action == "ACCEPT":
            order.status = OrderStatus.ACCEPTED
            note = "Accepted by seller."
        else:
            order.status = OrderStatus.REJECTED
            order.reject_reason = serializer.validated_data.get("reject_reason", "")
            note = f"Rejected by seller: {order.reject_reason}"
            for item in order.items.all():
                item.product.quantity_available += item.quantity
                item.product.save(update_fields=["quantity_available"])

        order.save()
        OrderStatusHistory.objects.create(order=order, status=order.status,
                                           changed_by=request.user, note=note)
        return success_response(data=OrderSerializer(order, context={"request": request}).data)


class AdminOrdersView(generics.ListAPIView):
    serializer_class = OrderSerializer
    permission_classes = [IsAdmin | IsLogisticsAdmin]

    def get_queryset(self):
        return Order.objects.all().order_by("-created_at") \
            .prefetch_related(*ORDER_PREFETCH)


class AssignRiderView(APIView):
    permission_classes = [IsAdmin | IsLogisticsAdmin]

    @extend_schema(request=AssignRiderSerializer)
    def post(self, request, pk):
        order = Order.objects.filter(pk=pk).first()
        if not order:
            return success_response(message="Order not found.", status_code=404)
        if order.status != OrderStatus.ACCEPTED:
            return success_response(message="Order must be accepted before rider assignment.", status_code=400)

        serializer = AssignRiderSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        rider = User.objects.filter(id=serializer.validated_data["rider_id"], role=Role.RIDER).first()
        if not rider:
            return success_response(message="Invalid rider.", status_code=400)

        order.rider = rider
        order.status = OrderStatus.ASSIGNED
        order.save(update_fields=["rider", "status"])
        OrderStatusHistory.objects.create(order=order, status=order.status, changed_by=request.user,
                                           note=f"Assigned to rider {rider.username}")
        return success_response(data=OrderSerializer(order, context={"request": request}).data)


class RiderOrdersView(generics.ListAPIView):
    serializer_class = OrderSerializer
    permission_classes = [IsRider]

    def get_queryset(self):
        return Order.objects.filter(rider=self.request.user).order_by("-created_at") \
            .prefetch_related(*ORDER_PREFETCH)


class RiderUpdateStatusView(APIView):
    permission_classes = [IsRider]

    @extend_schema(request=RiderStatusUpdateSerializer)
    def post(self, request, pk):
        order = Order.objects.filter(pk=pk, rider=request.user).first()
        if not order:
            return success_response(message="Order not found.", status_code=404)

        serializer = RiderStatusUpdateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        new_status = serializer.validated_data["status"]

        valid_transitions = {
            OrderStatus.ASSIGNED: [OrderStatus.OUT_FOR_DELIVERY],
            OrderStatus.OUT_FOR_DELIVERY: [OrderStatus.DELIVERED],
        }
        if new_status not in valid_transitions.get(order.status, []):
            return success_response(message=f"Cannot move from {order.status} to {new_status}.", status_code=400)

        order.status = new_status
        order.save(update_fields=["status"])
        OrderStatusHistory.objects.create(order=order, status=new_status, changed_by=request.user,
                                           note=f"Marked {new_status} by rider.")
        return success_response(data=OrderSerializer(order, context={"request": request}).data)


class OrderReviewView(APIView):
    """The customer rates a delivered order: the store, optionally the rider,
    and optionally each product. Only once per order."""

    permission_classes = [IsAuthenticated]

    @extend_schema(request=CreateReviewSerializer, responses=OrderSerializer)
    def post(self, request, pk):
        order = Order.objects.filter(pk=pk, customer=request.user).first()
        if not order:
            return success_response(message="Order not found.", status_code=404)
        if order.status != OrderStatus.DELIVERED:
            return success_response(message="You can review an order once it has been delivered.",
                                    status_code=400)
        if OrderReview.objects.filter(order=order).exists():
            return success_response(message="You have already reviewed this order.", status_code=400)

        serializer = CreateReviewSerializer(data=request.data, context={"order": order})
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        with transaction.atomic():
            OrderReview.objects.create(
                order=order, customer=request.user, seller=order.seller, rider=order.rider,
                store_rating=data["store_rating"], rider_rating=data.get("rider_rating"),
                comment=data.get("comment", ""),
            )
            ProductReview.objects.bulk_create([
                ProductReview(order=order, product_id=row["product"], customer=request.user,
                              rating=row["rating"], comment=row.get("comment", ""))
                for row in data.get("products", [])
            ])

        notify(order.seller, NotificationType.GENERAL, "New review",
               f"Order #{order.id} got a {data['store_rating']}-star review.", "order", order.id)
        order = Order.objects.prefetch_related(*ORDER_PREFETCH).get(pk=order.pk)
        return success_response(data=OrderSerializer(order, context={"request": request}).data,
                                message="Thanks for your review.", status_code=status.HTTP_201_CREATED)


ACTIVE_DELIVERY = (OrderStatus.ASSIGNED, OrderStatus.OUT_FOR_DELIVERY)


class RiderDeliveryUpdateView(APIView):
    """The assigned rider posts a note (and optional photo) about the package.
    GET lists the updates for that order."""

    permission_classes = [IsRider]
    parser_classes = [JSONParser, MultiPartParser, FormParser]

    def _order(self, request, pk):
        return Order.objects.filter(pk=pk, rider=request.user).first()

    @extend_schema(responses=DeliveryUpdateSerializer(many=True))
    def get(self, request, pk):
        order = self._order(request, pk)
        if not order:
            return success_response(message="Order not found.", status_code=404)
        updates = order.delivery_updates.select_related("rider")
        return success_response(data=DeliveryUpdateSerializer(updates, many=True, context={"request": request}).data)

    @extend_schema(request=DeliveryUpdateCreateSerializer, responses=DeliveryUpdateSerializer)
    def post(self, request, pk):
        order = self._order(request, pk)
        if not order:
            return success_response(message="Order not found.", status_code=404)
        if order.status not in ACTIVE_DELIVERY:
            return success_response(message="You can only post updates while the delivery is active.",
                                    status_code=400)

        serializer = DeliveryUpdateCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        update = DeliveryUpdate.objects.create(
            order=order, rider=request.user,
            note=serializer.validated_data["note"],
            photo=serializer.validated_data.get("photo"),
        )
        notify(order.customer, NotificationType.ORDER, "Delivery update",
               f"Order #{order.id}: {update.note[:120]}", "order", order.id)
        return success_response(data=DeliveryUpdateSerializer(update, context={"request": request}).data,
                                message="Update sent.", status_code=status.HTTP_201_CREATED)


class RiderLocationView(APIView):
    """The rider app sends its position every so often while on the way.
    Customers see it on the order (rider_location) only while OUT_FOR_DELIVERY."""

    permission_classes = [IsRider]

    @extend_schema(request=RiderLocationSerializer)
    def post(self, request, pk):
        order = Order.objects.filter(pk=pk, rider=request.user).first()
        if not order:
            return success_response(message="Order not found.", status_code=404)
        if order.status != OrderStatus.OUT_FOR_DELIVERY:
            return success_response(message="Location is only shared while out for delivery.",
                                    status_code=400)

        serializer = RiderLocationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        order.rider_latitude = serializer.validated_data["latitude"]
        order.rider_longitude = serializer.validated_data["longitude"]
        order.rider_location_at = timezone.now()
        order.save(update_fields=["rider_latitude", "rider_longitude", "rider_location_at", "updated_at"])
        return success_response(data={"latitude": float(order.rider_latitude),
                                      "longitude": float(order.rider_longitude),
                                      "updated_at": order.rider_location_at},
                                message="Location updated.")
