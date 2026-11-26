from decimal import Decimal

from rest_framework import serializers

from common.validators import validate_image_file
from .models import DeliveryUpdate, Order, OrderItem, OrderReview, OrderStatus, OrderStatusHistory


class OrderItemSerializer(serializers.ModelSerializer):
    class Meta:
        model = OrderItem
        fields = ["id", "product", "product_name", "unit_price", "quantity", "line_total"]


class OrderStatusHistorySerializer(serializers.ModelSerializer):
    changed_by_name = serializers.CharField(source="changed_by.username", read_only=True)

    class Meta:
        model = OrderStatusHistory
        fields = ["id", "status", "changed_by_name", "note", "created_at"]


class DeliveryUpdateSerializer(serializers.ModelSerializer):
    rider_name = serializers.CharField(source="rider.username", read_only=True, default=None)
    photo = serializers.SerializerMethodField()

    class Meta:
        model = DeliveryUpdate
        fields = ["id", "note", "photo", "rider_name", "created_at"]

    def get_photo(self, obj) -> str | None:
        if not obj.photo:
            return None
        request = self.context.get("request")
        return request.build_absolute_uri(obj.photo.url) if request else obj.photo.url


class OrderReviewSerializer(serializers.ModelSerializer):
    products = serializers.SerializerMethodField()

    class Meta:
        model = OrderReview
        fields = ["store_rating", "rider_rating", "comment", "products", "created_at"]

    def get_products(self, obj) -> list:
        return [{"product": r.product_id, "rating": r.rating, "comment": r.comment}
                for r in obj.order.product_reviews.all()]


class OrderSerializer(serializers.ModelSerializer):
    items = OrderItemSerializer(many=True, read_only=True)
    delivery_updates = DeliveryUpdateSerializer(many=True, read_only=True)
    rider_location = serializers.SerializerMethodField()
    review = serializers.SerializerMethodField()
    can_review = serializers.SerializerMethodField()
    status_history = OrderStatusHistorySerializer(many=True, read_only=True)
    customer_name = serializers.CharField(source="customer.username", read_only=True)
    seller_name = serializers.CharField(source="seller.username", read_only=True)
    store_name = serializers.SerializerMethodField()
    rider_name = serializers.CharField(source="rider.username", read_only=True)
    customer_phone = serializers.SerializerMethodField()
    rider_phone = serializers.SerializerMethodField()
    payment_status = serializers.SerializerMethodField()

    class Meta:
        model = Order
        fields = ["id", "customer", "customer_name", "customer_phone", "seller", "seller_name", "store_name",
                  "rider", "rider_name", "rider_phone", "status", "delivery_address",
                  "delivery_fee", "subtotal", "total", "payment_status",
                  "reject_reason", "items", "status_history", "delivery_updates",
                  "rider_location", "review", "can_review", "created_at"]
        read_only_fields = ["customer", "seller", "subtotal", "total"]

    # Phone numbers let the seller/rider reach the customer and the customer
    # call their rider. Only people on the order can see it (the order views
    # already restrict who can load an order).
    def get_store_name(self, obj) -> str:
        from marketplace.models import store_profile_for

        store = store_profile_for(obj.seller)
        return store.display_name if store else obj.seller.username

    def get_customer_phone(self, obj) -> str | None:
        return obj.customer.phone or None

    def get_rider_phone(self, obj) -> str | None:
        return obj.rider.phone if obj.rider and obj.rider.phone else None

    def get_rider_location(self, obj) -> dict | None:
        # Only shared while the rider is actually on the way.
        if obj.status != OrderStatus.OUT_FOR_DELIVERY or obj.rider_latitude is None:
            return None
        return {"latitude": float(obj.rider_latitude), "longitude": float(obj.rider_longitude),
                "updated_at": obj.rider_location_at}

    def _review(self, obj):
        try:
            return obj.review
        except OrderReview.DoesNotExist:
            return None

    def get_review(self, obj) -> dict | None:
        review = self._review(obj)
        return OrderReviewSerializer(review).data if review else None

    def get_can_review(self, obj) -> bool:
        return obj.status == OrderStatus.DELIVERED and self._review(obj) is None

    def get_payment_status(self, obj):
        latest = obj.payments.order_by("-created_at").first()
        return latest.status if latest else None


class CheckoutSerializer(serializers.Serializer):
    delivery_address = serializers.CharField()

class SellerOrderActionSerializer(serializers.Serializer):
    action = serializers.ChoiceField(choices=["ACCEPT", "REJECT"])
    reject_reason = serializers.CharField(required=False, allow_blank=True)


class AssignRiderSerializer(serializers.Serializer):
    rider_id = serializers.IntegerField()


class RiderStatusUpdateSerializer(serializers.Serializer):
    status = serializers.ChoiceField(choices=["OUT_FOR_DELIVERY", "DELIVERED"])


class DeliveryUpdateCreateSerializer(serializers.Serializer):
    note = serializers.CharField(max_length=1000)
    photo = serializers.ImageField(required=False, validators=[validate_image_file])


class RiderLocationSerializer(serializers.Serializer):
    latitude = serializers.DecimalField(max_digits=9, decimal_places=6, min_value=Decimal("-90"), max_value=Decimal("90"))
    longitude = serializers.DecimalField(max_digits=9, decimal_places=6, min_value=Decimal("-180"), max_value=Decimal("180"))


class ProductRatingSerializer(serializers.Serializer):
    product = serializers.IntegerField()
    rating = serializers.IntegerField(min_value=1, max_value=5)
    comment = serializers.CharField(required=False, allow_blank=True, max_length=1000, default="")


class CreateReviewSerializer(serializers.Serializer):
    store_rating = serializers.IntegerField(min_value=1, max_value=5)
    rider_rating = serializers.IntegerField(min_value=1, max_value=5, required=False, allow_null=True)
    comment = serializers.CharField(required=False, allow_blank=True, max_length=2000, default="")
    products = ProductRatingSerializer(many=True, required=False, default=list)

    def validate(self, attrs):
        order = self.context["order"]
        if attrs.get("rider_rating") is not None and not order.rider_id:
            raise serializers.ValidationError({"rider_rating": "This order had no rider."})
        order_products = set(order.items.values_list("product_id", flat=True))
        seen = set()
        for row in attrs.get("products", []):
            if row["product"] not in order_products:
                raise serializers.ValidationError({"products": f"Product {row['product']} is not in this order."})
            if row["product"] in seen:
                raise serializers.ValidationError({"products": f"Product {row['product']} is rated twice."})
            seen.add(row["product"])
        return attrs
