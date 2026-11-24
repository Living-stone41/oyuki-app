from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView

from .views import (
    AddressDetailView, AddressListCreateView, AdminPingView, ChangePasswordView,
    DeleteAccountView, ForgotPasswordView, LoginView, LogoutView, MeView,
    RegisterView, ResendOTPView, ResetPasswordView, SetDefaultAddressView, VerifyOTPView,
)

urlpatterns = [
    path("refresh/", TokenRefreshView.as_view(), name="token-refresh"),
    path("register/", RegisterView.as_view(), name="register"),
    path("verify-otp/", VerifyOTPView.as_view(), name="verify-otp"),
    path("resend-otp/", ResendOTPView.as_view(), name="resend-otp"),
    path("login/", LoginView.as_view(), name="login"),
    path("forgot-password/", ForgotPasswordView.as_view(), name="forgot-password"),
    path("reset-password/", ResetPasswordView.as_view(), name="reset-password"),
    path("me/", MeView.as_view(), name="me"),
    path("change-password/", ChangePasswordView.as_view(), name="change-password"),
    path("delete-account/", DeleteAccountView.as_view(), name="delete-account"),
    path("addresses/", AddressListCreateView.as_view(), name="addresses"),
    path("addresses/<int:pk>/", AddressDetailView.as_view(), name="address-detail"),
    path("addresses/<int:pk>/set-default/", SetDefaultAddressView.as_view(), name="address-set-default"),
    path("admin-ping/", AdminPingView.as_view(), name="admin-ping"),
    path("logout/", LogoutView.as_view(), name="logout"),
]
