from django.contrib import admin

from .models import DeliveryUpdate, Order, OrderItem, OrderReview, OrderStatusHistory, ProductReview


class OrderItemInline(admin.TabularInline):
    model = OrderItem
    extra = 0


class DeliveryUpdateInline(admin.TabularInline):
    model = DeliveryUpdate
    extra = 0


@admin.register(Order)
class OrderAdmin(admin.ModelAdmin):
    list_display = ["id", "customer", "seller", "rider", "status", "total", "created_at"]
    list_filter = ["status"]
    search_fields = ["id", "customer__username", "seller__username", "rider__username"]
    inlines = [OrderItemInline, DeliveryUpdateInline]


admin.site.register(OrderStatusHistory)


@admin.register(OrderReview)
class OrderReviewAdmin(admin.ModelAdmin):
    list_display = ["order", "customer", "seller", "store_rating", "rider", "rider_rating", "created_at"]


@admin.register(ProductReview)
class ProductReviewAdmin(admin.ModelAdmin):
    list_display = ["order", "product", "customer", "rating", "created_at"]
