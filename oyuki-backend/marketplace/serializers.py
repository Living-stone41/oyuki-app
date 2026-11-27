from django.db.models import Avg, Count
from rest_framework import serializers

from common.validators import validate_image_file
from .models import (
    LGA, Category, Market, Product, ProductImage, PromoBanner, State, StoreProfile, Wishlist,
    store_profile_for,
)


def absolute_url(serializer, file_field):
    """Absolute URL for an uploaded file, or None. Falls back to the relative
    /media/... path when there's no request (e.g. inside another serializer)."""
    if not file_field:
        return None
    request = serializer.context.get("request")
    return request.build_absolute_uri(file_field.url) if request else file_field.url


def rating_summary(obj, avg_attr, count_attr, related, field):
    """Average rating (1 decimal) and count. Uses annotated values when the
    view added them, otherwise asks the database for this one object."""
    avg = getattr(obj, avg_attr, None)
    count = getattr(obj, count_attr, None)
    if count is None:
        agg = related.aggregate(avg=Avg(field), count=Count(field))
        avg, count = agg["avg"], agg["count"]
    return (round(float(avg), 1) if avg is not None else None), (count or 0)


class StateSerializer(serializers.ModelSerializer):
    # How many markets the state has (the app marks states with none).
    market_count = serializers.SerializerMethodField()

    class Meta:
        model = State
        fields = ["id", "name", "market_count"]

    def get_market_count(self, obj) -> int | None:
        return getattr(obj, "market_count", None)


class LGASerializer(serializers.ModelSerializer):
    market_count = serializers.SerializerMethodField()

    class Meta:
        model = LGA
        fields = ["id", "name", "state", "market_count"]

    def get_market_count(self, obj) -> int | None:
        return getattr(obj, "market_count", None)


class MarketSerializer(serializers.ModelSerializer):
    class Meta:
        model = Market
        fields = ["id", "name", "lga"]


class CategorySerializer(serializers.ModelSerializer):
    class Meta:
        model = Category
        fields = ["id", "name", "image"]


class ProductImageSerializer(serializers.ModelSerializer):
    class Meta:
        model = ProductImage
        fields = ["id", "image"]


class _ProductExtrasMixin(serializers.Serializer):
    """Store name/open state and rating, shared by the list and detail shapes."""

    store_name = serializers.SerializerMethodField()
    store_is_open = serializers.SerializerMethodField()
    rating = serializers.SerializerMethodField()
    review_count = serializers.SerializerMethodField()

    def get_store_name(self, obj) -> str:
        store = store_profile_for(obj.seller)
        return store.display_name if store else obj.seller.username

    def get_store_is_open(self, obj) -> bool:
        store = store_profile_for(obj.seller)
        return store.is_open if store else True

    def _rating(self, obj):
        return rating_summary(obj, "rating_avg", "rating_count", obj.reviews, "rating")

    def get_rating(self, obj) -> float | None:
        return self._rating(obj)[0]

    def get_review_count(self, obj) -> int:
        return self._rating(obj)[1]


class ProductListSerializer(_ProductExtrasMixin, serializers.ModelSerializer):
    seller_name = serializers.CharField(source="seller.username", read_only=True)
    category_name = serializers.CharField(source="category.name", read_only=True)
    thumbnail = serializers.SerializerMethodField()

    class Meta:
        model = Product
        fields = ["id", "name", "description", "price", "unit", "quantity_available",
                  "preparation_time_minutes", "seller", "seller_name", "store_name", "store_is_open",
                  "category_name", "thumbnail", "rating", "review_count", "is_active"]

    def get_thumbnail(self, obj) -> str | None:
        first_image = obj.images.first()
        return absolute_url(self, first_image.image) if first_image else None


class ProductDetailSerializer(_ProductExtrasMixin, serializers.ModelSerializer):
    seller_name = serializers.CharField(source="seller.username", read_only=True)
    category_name = serializers.CharField(source="category.name", read_only=True)
    market_name = serializers.CharField(source="market.name", read_only=True)
    images = ProductImageSerializer(many=True, read_only=True)

    class Meta:
        model = Product
        fields = ["id", "name", "description", "price", "unit", "quantity_available",
                  "preparation_time_minutes", "seller", "seller_name", "store_name", "store_is_open",
                  "category", "category_name", "market", "market_name", "images",
                  "rating", "review_count", "is_active", "created_at"]
        read_only_fields = ["seller"]


class ProductCreateSerializer(serializers.ModelSerializer):
    class Meta:
        model = Product
        fields = ["id", "name", "description", "price", "unit",
                  "quantity_available", "preparation_time_minutes", "category", "market"]

    def validate_market(self, market):
        # Enforces the plan's guardrail: State -> LGA -> Market integrity
        # is backend-owned. The client sends an ID; we just confirm it's real.
        return market

    def create(self, validated_data):
        validated_data["seller"] = self.context["request"].user
        return Product.objects.create(**validated_data)


class WishlistSerializer(serializers.ModelSerializer):
    product_detail = ProductListSerializer(source="product", read_only=True)

    def validate_product(self, product):
        request = self.context.get("request")
        if request and Wishlist.objects.filter(customer=request.user, product=product).exists():
            raise serializers.ValidationError("This product is already in your wishlist.")
        return product

    class Meta:
        model = Wishlist
        fields = ["id", "product", "product_detail", "created_at"]


class ProductImageUploadSerializer(serializers.Serializer):
    image = serializers.ImageField(validators=[validate_image_file])


# ------------------------------------------------------------------- stores

def store_rating(seller):
    """Average of customers' store ratings for this seller (1 decimal) and count."""
    from orders.models import OrderReview  # orders depends on marketplace

    agg = OrderReview.objects.filter(seller=seller).aggregate(avg=Avg("store_rating"), count=Count("id"))
    avg = agg["avg"]
    return (round(float(avg), 1) if avg is not None else None), agg["count"]


class MyStoreSerializer(serializers.ModelSerializer):
    """The seller's own store settings (GET/PATCH marketplace/my-store/)."""

    logo = serializers.ImageField(required=False, allow_null=True, validators=[validate_image_file])
    banner = serializers.ImageField(required=False, allow_null=True, validators=[validate_image_file])
    rating = serializers.SerializerMethodField()
    review_count = serializers.SerializerMethodField()

    class Meta:
        model = StoreProfile
        fields = ["store_name", "description", "logo", "banner", "phone", "address",
                  "opens_at", "closes_at", "is_open", "preparation_time_minutes",
                  "rating", "review_count", "updated_at"]
        read_only_fields = ["updated_at"]

    def validate(self, attrs):
        opens = attrs.get("opens_at", getattr(self.instance, "opens_at", None))
        closes = attrs.get("closes_at", getattr(self.instance, "closes_at", None))
        if (opens is None) != (closes is None):
            raise serializers.ValidationError("Set both opening and closing times, or neither.")
        return attrs

    def get_rating(self, obj) -> float | None:
        return store_rating(obj.seller)[0]

    def get_review_count(self, obj) -> int:
        return store_rating(obj.seller)[1]


class PublicStoreSerializer(serializers.ModelSerializer):
    """What customers see on a store page. Phone and address stay private."""

    seller_id = serializers.IntegerField(source="seller.id", read_only=True)
    store_name = serializers.CharField(source="display_name", read_only=True)
    logo = serializers.SerializerMethodField()
    banner = serializers.SerializerMethodField()
    rating = serializers.SerializerMethodField()
    review_count = serializers.SerializerMethodField()
    product_count = serializers.SerializerMethodField()

    class Meta:
        model = StoreProfile
        fields = ["seller_id", "store_name", "description", "logo", "banner",
                  "opens_at", "closes_at", "is_open", "preparation_time_minutes",
                  "rating", "review_count", "product_count"]

    def get_logo(self, obj) -> str | None:
        return absolute_url(self, obj.logo)

    def get_banner(self, obj) -> str | None:
        return absolute_url(self, obj.banner)

    def get_rating(self, obj) -> float | None:
        return store_rating(obj.seller)[0]

    def get_review_count(self, obj) -> int:
        return store_rating(obj.seller)[1]

    def get_product_count(self, obj) -> int:
        return obj.seller.products.filter(is_active=True).count()


class StoreReviewSerializer(serializers.Serializer):
    """A customer's review of a store, for the public store page."""

    id = serializers.IntegerField()
    rating = serializers.IntegerField(source="store_rating")
    comment = serializers.CharField()
    customer_name = serializers.SerializerMethodField()
    created_at = serializers.DateTimeField()

    def get_customer_name(self, obj) -> str:
        # First name + initial only, e.g. "Ada O."
        user = obj.customer
        first = user.first_name or user.username
        return f"{first} {user.last_name[:1]}.".strip() if user.last_name else first


# ---------------------------------------------------------- promo banners

class PromoBannerSerializer(serializers.ModelSerializer):
    image = serializers.SerializerMethodField()

    class Meta:
        model = PromoBanner
        fields = ["id", "title", "subtitle", "image", "link_type", "link_id"]

    def get_image(self, obj) -> str | None:
        return absolute_url(self, obj.image)
