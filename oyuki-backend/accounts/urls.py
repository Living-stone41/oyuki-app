from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView

from .views import (
    AddressDetailView, AddressListCreateView, AdminPingView, ChangePasswordView,
    DeleteAccountView, ForgotPasswordView, LoginView, LogoutView, MeView,
    RegisterView, ResendOTPView, ResetPasswordView, SendPhoneCodeView, SetDefaultAddressView,
    TwoFactorLoginView, TwoFactorResendView, TwoFactorSettingsView, VerifyOTPView, VerifyPhoneView,
)

urlpatterns = [
    path("refresh/", TokenRefreshView.as_view(), name="token-refresh"),
    path("register/", RegisterView.as_view(), name="register"),
    path("verify-otp/", VerifyOTPView.as_view(), name="verify-otp"),
    path("resend-otp/", ResendOTPView.as_view(), name="resend-otp"),
    path("login/", LoginView.as_view(), name="login"),
    path("login/verify-code/", TwoFactorLoginView.as_view(), name="login-2fa"),
    path("login/resend-code/", TwoFactorResendView.as_view(), name="login-2fa-resend"),
    path("forgot-password/", ForgotPasswordView.as_view(), name="forgot-password"),
    path("reset-password/", ResetPasswordView.as_view(), name="reset-password"),
    path("me/", MeView.as_view(), name="me"),
    path("change-password/", ChangePasswordView.as_view(), name="change-password"),
    path("delete-account/", DeleteAccountView.as_view(), name="delete-account"),
    path("phone/send-code/", SendPhoneCodeView.as_view(), name="phone-send-code"),
    path("phone/verify/", VerifyPhoneView.as_view(), name="phone-verify"),
    path("two-factor/", TwoFactorSettingsView.as_view(), name="two-factor"),
    path("addresses/", AddressListCreateView.as_view(), name="addresses"),
    path("addresses/<int:pk>/", AddressDetailView.as_view(), name="address-detail"),
    path("addresses/<int:pk>/set-default/", SetDefaultAddressView.as_view(), name="address-set-default"),
    path("admin-ping/", AdminPingView.as_view(), name="admin-ping"),
    path("logout/", LogoutView.as_view(), name="logout"),
]
