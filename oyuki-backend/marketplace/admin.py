from django.contrib import admin

from .models import (
    LGA, Category, Market, Product, ProductImage, PromoBanner, State, StoreProfile, Wishlist,
)

admin.site.register(State)
admin.site.register(LGA)
admin.site.register(Market)
admin.site.register(Category)
admin.site.register(Product)
admin.site.register(ProductImage)
admin.site.register(Wishlist)


@admin.register(StoreProfile)
class StoreProfileAdmin(admin.ModelAdmin):
    list_display = ["seller", "store_name", "is_open", "opens_at", "closes_at", "updated_at"]
    list_filter = ["is_open"]
    search_fields = ["store_name", "seller__username"]


@admin.register(PromoBanner)
class PromoBannerAdmin(admin.ModelAdmin):
    list_display = ["title", "is_active", "sort_order", "link_type", "link_id", "starts_at", "ends_at"]
    list_editable = ["is_active", "sort_order"]
    list_filter = ["is_active", "link_type"]
