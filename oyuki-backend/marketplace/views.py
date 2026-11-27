from django.contrib.auth import get_user_model
from django.db.models import Avg, Count, Q
from django.utils import timezone
from django_filters.rest_framework import DjangoFilterBackend
from drf_spectacular.utils import extend_schema
from rest_framework import filters, generics
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.views import APIView

from accounts.models import Role
from accounts.permissions import IsSeller
from common.responses import success_response
from .models import (
    LGA, Category, Market, Product, ProductImage, PromoBanner, State, StoreProfile, Wishlist,
)
from .serializers import (
    CategorySerializer, LGASerializer, MarketSerializer, MyStoreSerializer,
    ProductCreateSerializer, ProductDetailSerializer, ProductImageUploadSerializer,
    ProductListSerializer, PromoBannerSerializer, PublicStoreSerializer, StateSerializer,
    StoreReviewSerializer, WishlistSerializer,
)

User = get_user_model()


def with_ratings(queryset):
    """Adds rating_avg / rating_count so product serializers don't query per row."""
    return queryset.annotate(rating_avg=Avg("reviews__rating"), rating_count=Count("reviews"))


def wants_markets_only(request):
    """?with_markets=1 hides places that have no markets yet. (The app shows
    them all and uses market_count to mark the empty ones instead.)"""
    return request.query_params.get("with_markets") in ("1", "true", "True")


class StateListView(generics.ListAPIView):
    serializer_class = StateSerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        qs = State.objects.annotate(
            market_count=Count("lgas__markets", distinct=True)).order_by("name")
        if wants_markets_only(self.request):
            qs = qs.filter(lgas__markets__isnull=False).distinct()
        return qs


class LGAListView(generics.ListAPIView):
    serializer_class = LGASerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        qs = LGA.objects.annotate(market_count=Count("markets")).order_by("name")
        state_id = self.request.query_params.get("state")
        if state_id:
            qs = qs.filter(state_id=state_id)
        if wants_markets_only(self.request):
            qs = qs.filter(markets__isnull=False).distinct()
        return qs


class MarketListView(generics.ListAPIView):
    serializer_class = MarketSerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        qs = Market.objects.order_by("name")
        lga_id = self.request.query_params.get("lga")
        if lga_id:
            qs = qs.filter(lga_id=lga_id)
        return qs


class CategoryListView(generics.ListAPIView):
    queryset = Category.objects.order_by("name")
    serializer_class = CategorySerializer
    permission_classes = [AllowAny]


class ProductListView(generics.ListAPIView):
    serializer_class = ProductListSerializer
    permission_classes = [AllowAny]
    filter_backends = [DjangoFilterBackend, filters.SearchFilter]
    filterset_fields = ["category", "market", "seller"]
    search_fields = ["name", "description"]

    def get_queryset(self):
        return with_ratings(
            Product.objects.filter(is_active=True)
            .select_related("seller", "seller__store_profile", "category")
            .prefetch_related("images")
        ).order_by("-created_at")


class ProductDetailView(generics.RetrieveAPIView):
    serializer_class = ProductDetailSerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        return with_ratings(Product.objects.filter(is_active=True))


class MyProductListCreateView(generics.ListCreateAPIView):
    permission_classes = [IsSeller]

    def get_queryset(self):
        return with_ratings(Product.objects.filter(seller=self.request.user))

    def get_serializer_class(self):
        return ProductCreateSerializer if self.request.method == "POST" else ProductDetailSerializer


class MyProductDetailView(generics.RetrieveUpdateDestroyAPIView):
    serializer_class = ProductDetailSerializer
    permission_classes = [IsSeller]

    def get_queryset(self):
        return Product.objects.filter(seller=self.request.user)


class WishlistListCreateView(generics.ListCreateAPIView):
    serializer_class = WishlistSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Wishlist.objects.filter(customer=self.request.user).order_by("-created_at")

    def perform_create(self, serializer):
        serializer.save(customer=self.request.user)


class WishlistDeleteView(generics.DestroyAPIView):
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Wishlist.objects.filter(customer=self.request.user)


class ProductImageUploadView(APIView):
    permission_classes = [IsSeller]
    parser_classes = [MultiPartParser, FormParser]

    @extend_schema(request=ProductImageUploadSerializer)
    def post(self, request, pk):
        product = Product.objects.filter(pk=pk, seller=request.user).first()
        if not product:
            return success_response(message="Product not found.", status_code=404)

        serializer = ProductImageUploadSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        image = ProductImage.objects.create(product=product, image=serializer.validated_data["image"])
        return success_response(
            data={"id": image.id, "url": request.build_absolute_uri(image.image.url)},
            status_code=201,
        )


class ProductImageDeleteView(APIView):
    permission_classes = [IsSeller]

    def delete(self, request, pk):
        image = ProductImage.objects.filter(pk=pk, product__seller=request.user).first()
        if not image:
            return success_response(message="Image not found.", status_code=404)
        image.delete()
        return success_response(message="Image deleted.")


# ------------------------------------------------------------------- stores

class MyStoreView(APIView):
    """The seller's own store: GET to read, PATCH (JSON or multipart for the
    logo/banner) to update. The store is created on first use."""

    permission_classes = [IsSeller]
    parser_classes = [JSONParser, MultiPartParser, FormParser]

    def _store(self, request):
        store, _ = StoreProfile.objects.get_or_create(seller=request.user)
        return store

    @extend_schema(responses=MyStoreSerializer)
    def get(self, request):
        return success_response(data=MyStoreSerializer(self._store(request), context={"request": request}).data)

    @extend_schema(request=MyStoreSerializer, responses=MyStoreSerializer)
    def patch(self, request):
        store = self._store(request)
        serializer = MyStoreSerializer(store, data=request.data, partial=True, context={"request": request})
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return success_response(data=serializer.data, message="Store updated.")


def _seller_or_none(seller_id):
    return User.objects.filter(pk=seller_id, role=Role.SELLER, is_active=True).first()


class PublicStoreView(APIView):
    """A store page for customers (by the seller's user id)."""

    permission_classes = [AllowAny]

    @extend_schema(responses=PublicStoreSerializer)
    def get(self, request, seller_id):
        seller = _seller_or_none(seller_id)
        if not seller:
            return success_response(message="Store not found.", status_code=404)
        # An unsaved profile still gives sensible defaults (name = username, open).
        store = StoreProfile.objects.filter(seller=seller).first() or StoreProfile(seller=seller)
        return success_response(data=PublicStoreSerializer(store, context={"request": request}).data)


class StoreReviewListView(generics.ListAPIView):
    """Customers' reviews of a store, newest first."""

    serializer_class = StoreReviewSerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        from orders.models import OrderReview  # orders depends on marketplace

        return OrderReview.objects.filter(seller_id=self.kwargs["seller_id"]) \
            .select_related("customer").order_by("-created_at")


class PromoBannerListView(generics.ListAPIView):
    """Active promo banners for the home screen (managed in Django admin)."""

    serializer_class = PromoBannerSerializer
    permission_classes = [AllowAny]
    pagination_class = None

    def get_queryset(self):
        now = timezone.now()
        return PromoBanner.objects.filter(is_active=True) \
            .filter(Q(starts_at__isnull=True) | Q(starts_at__lte=now)) \
            .filter(Q(ends_at__isnull=True) | Q(ends_at__gte=now))
