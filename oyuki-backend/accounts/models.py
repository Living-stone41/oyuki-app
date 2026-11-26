from django.contrib.auth.models import AbstractUser
from django.db import models
import random
from django.utils import timezone
from datetime import timedelta

class Role(models.TextChoices):
    CUSTOMER = "CUSTOMER", "Customer"
    SELLER = "SELLER", "Seller/Farmer"
    ADMIN = "ADMIN", "Admin"
    ACCOUNT_OFFICER = "ACCOUNT_OFFICER", "Account Officer"
    LOGISTICS_ADMIN = "LOGISTICS_ADMIN", "Logistics Admin"
    RIDER = "RIDER", "Rider"
    MARKET_AGENT = "MARKET_AGENT", "Market Agent"
    MARKET_SUPERVISOR = "MARKET_SUPERVISOR", "Market Supervisor"
    MARKETER = "MARKETER", "Marketer"


class AccountStatus(models.TextChoices):
    ACTIVE = "ACTIVE", "Active"
    PENDING = "PENDING", "Pending Activation"
    DISABLED = "DISABLED", "Disabled"
    SUSPENDED = "SUSPENDED", "Suspended"


class TwoFactorMethod(models.TextChoices):
    NONE = "NONE", "Off"
    EMAIL = "EMAIL", "Code by email"
    SMS = "SMS", "Code by text message"


class User(AbstractUser):
    role = models.CharField(max_length=32, choices=Role.choices)
    status = models.CharField(max_length=16, choices=AccountStatus.choices, default=AccountStatus.PENDING)
    phone = models.CharField(max_length=20, blank=True, null=True, unique=True)
    # Set once the user typed the code we texted to `phone`.
    phone_verified = models.BooleanField(default=False)
    # Two-step login: after the password, a code by email or SMS.
    two_factor_method = models.CharField(max_length=8, choices=TwoFactorMethod.choices,
                                         default=TwoFactorMethod.NONE)

    def __str__(self):
        return f"{self.username} ({self.role})"


class OTP(models.Model):
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="otps")
    code_hash = models.CharField(max_length=128)
    purpose = models.CharField(max_length=32)  # e.g. "VERIFY_EMAIL", "RESET_PASSWORD"
    attempts = models.PositiveSmallIntegerField(default=0)
    expires_at = models.DateTimeField()
    created_at = models.DateTimeField(auto_now_add=True)

    def is_expired(self):
        return timezone.now() > self.expires_at

    @staticmethod
    def generate_code():
        return f"{random.randint(0, 999999):06d}"

class Address(models.Model):
    """A saved delivery address (e.g. "Home", "Work"). One per user is the default."""

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="addresses")
    label = models.CharField(max_length=50, blank=True)
    address = models.TextField()
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    is_default = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-is_default", "-updated_at"]

    def __str__(self):
        return f"{self.label or 'Address'}: {self.address[:40]}"
