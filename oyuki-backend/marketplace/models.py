from django.db import models
from django.conf import settings
from common.models import TimeStampedModel
from common.storage import (
    category_image_path, product_image_path, promo_banner_path, store_banner_path, store_logo_path,
)
from common.validators import validate_image_file



class State(models.Model):
    name = models.CharField(max_length=100, unique=True)

    def __str__(self):
        return self.name


class LGA(models.Model):
    state = models.ForeignKey(State, on_delete=models.CASCADE, related_name="lgas")
    name = models.CharField(max_length=100)

    class Meta:
        unique_together = ("state", "name")

    def __str__(self):
        return f"{self.name}, {self.state.name}"


class Market(models.Model):
    lga = models.ForeignKey(LGA, on_delete=models.CASCADE, related_name="markets")
    name = models.CharField(max_length=100)

    class Meta:
        unique_together = ("lga", "name")

    def __str__(self):
        return f"{self.name} ({self.lga})"


class Category(models.Model):
    name = models.CharField(max_length=100, unique=True)
    # Optional picture/icon shown on the category tiles in the app.
    image = models.ImageField(upload_to=category_image_path, validators=[validate_image_file],
                              null=True, blank=True)

    def __str__(self):
        return self.name


class Unit(models.TextChoices):
    KG = "KG", "Kilogram"
    CUP = "CUP", "Cup"
    PIECE = "PIECE", "Piece"
    BAG = "BAG", "Bag"


class Product(TimeStampedModel):
    seller = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="products")
    market = models.ForeignKey(Market, on_delete=models.PROTECT, related_name="products")
    category = models.ForeignKey(Category, on_delete=models.PROTECT, related_name="products")

    name = models.CharField(max_length=150)
    description = models.TextField(blank=True)
    price = models.DecimalField(max_digits=10, decimal_places=2)
    unit = models.CharField(max_length=10, choices=Unit.choices)
    quantity_available = models.PositiveIntegerField(default=0)
    # How long the seller needs to get this item ready, in minutes (optional).
    preparation_time_minutes = models.PositiveIntegerField(null=True, blank=True)
    is_active = models.BooleanField(default=True)

    def __str__(self):
        return f"{self.name} ({self.seller})"


class ProductImage(TimeStampedModel):
    product = models.ForeignKey(Product, on_delete=models.CASCADE, related_name="images")
    image = models.ImageField(upload_to=product_image_path, validators=[validate_image_file])

class Wishlist(TimeStampedModel):
    customer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="wishlist")
    product = models.ForeignKey(Product, on_delete=models.CASCADE)

    class Meta:
        unique_together = ("customer", "product")


class StoreProfile(TimeStampedModel):
    """A seller's public shop: name, pictures, hours and open/closed switch.
    Created automatically the first time the seller opens "my store"."""

    seller = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
                                  related_name="store_profile")
    store_name = models.CharField(max_length=100, blank=True)
    description = models.TextField(blank=True)
    logo = models.ImageField(upload_to=store_logo_path, validators=[validate_image_file],
                             null=True, blank=True)
    banner = models.ImageField(upload_to=store_banner_path, validators=[validate_image_file],
                               null=True, blank=True)
    phone = models.CharField(max_length=20, blank=True)
    address = models.TextField(blank=True)
    opens_at = models.TimeField(null=True, blank=True)
    closes_at = models.TimeField(null=True, blank=True)
    # The seller's "Store status" switch. A closed store can't receive orders.
    is_open = models.BooleanField(default=True)
    # Typical time to get an order ready, in minutes.
    preparation_time_minutes = models.PositiveIntegerField(null=True, blank=True)

    def __str__(self):
        return self.display_name

    @property
    def display_name(self):
        return self.store_name or self.seller.username


def store_profile_for(user):
    """The seller's StoreProfile, or None if they haven't set one up."""
    try:
        return user.store_profile
    except StoreProfile.DoesNotExist:
        return None


class BannerLink(models.TextChoices):
    NONE = "NONE", "No link"
    CATEGORY = "CATEGORY", "Category"
    PRODUCT = "PRODUCT", "Product"
    STORE = "STORE", "Store"


class PromoBanner(TimeStampedModel):
    """Promotion slides on the customer home screen. Managed in Django admin."""

    title = models.CharField(max_length=100)
    subtitle = models.CharField(max_length=200, blank=True)
    image = models.ImageField(upload_to=promo_banner_path, validators=[validate_image_file],
                              null=True, blank=True)
    link_type = models.CharField(max_length=10, choices=BannerLink.choices, default=BannerLink.NONE)
    # Id of the category / product / seller the banner opens.
    link_id = models.PositiveIntegerField(null=True, blank=True)
    sort_order = models.IntegerField(default=0)
    is_active = models.BooleanField(default=True)
    starts_at = models.DateTimeField(null=True, blank=True)
    ends_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["sort_order", "-created_at"]

    def __str__(self):
        return self.title
