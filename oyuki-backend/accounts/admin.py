from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin

from .models import Address, User


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    """Staff accounts (admins, account officers, logistics admins, riders from
    the delivery partner...) are created here, because public sign-up only
    allows customers, sellers and riders."""

    list_display = ("username", "email", "phone", "role", "status", "is_staff", "date_joined")
    list_filter = ("role", "status", "is_staff", "is_active")
    search_fields = ("username", "email", "phone", "first_name", "last_name")
    fieldsets = BaseUserAdmin.fieldsets + (
        ("Oyuki", {"fields": ("role", "status", "phone")}),
    )
    add_fieldsets = BaseUserAdmin.add_fieldsets + (
        ("Oyuki", {"fields": ("email", "role", "status", "phone")}),
    )


@admin.register(Address)
class AddressAdmin(admin.ModelAdmin):
    list_display = ("user", "label", "address", "is_default", "updated_at")
    search_fields = ("user__username", "address", "label")
