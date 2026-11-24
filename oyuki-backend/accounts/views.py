from django.conf import settings
from django.contrib.auth import authenticate, get_user_model
from django.db import transaction
from drf_spectacular.utils import extend_schema
from rest_framework import generics, status
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken

from common.responses import success_response
from .models import AccountStatus, Address
from .permissions import IsAdmin
from .serializers import (
    AddressSerializer, ChangePasswordSerializer, DeleteAccountSerializer,
    ForgotPasswordSerializer, LoginSerializer, LogoutSerializer, RegisterSerializer,
    ResendOTPSerializer, ResetPasswordSerializer, UpdateProfileSerializer,
    UserSerializer, VerifyOTPSerializer,
)
from .utils import create_otp, send_otp_email, seconds_since_last_otp, verify_otp

User = get_user_model()

# Minimum wait before another verification code can be sent.
OTP_RESEND_COOLDOWN_SECONDS = 30


def tokens_for_user(user):
    refresh = RefreshToken.for_user(user)
    return {"access": str(refresh.access_token), "refresh": str(refresh)}


class RegisterView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=RegisterSerializer)
    def post(self, request):
        serializer = RegisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()

        code = create_otp(user, purpose="VERIFY_EMAIL")
        send_otp_email(user, code, "VERIFY_EMAIL")

        data = {"user_id": user.id}
        if settings.DEBUG:
            data["debug_otp"] = code  # only visible in local dev, never in production

        return success_response(
            data=data,
            message="Registered. Verify your email with the OTP sent.",
            status_code=status.HTTP_201_CREATED,
        )


class ResendOTPView(APIView):
    """Sends a new sign-up verification code to a PENDING account."""

    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=ResendOTPSerializer)
    def post(self, request):
        serializer = ResendOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        generic = "If that account is waiting for verification, a new code was sent."

        user = User.objects.filter(id=serializer.validated_data["user_id"]).first()
        if not user or user.status != AccountStatus.PENDING:
            return success_response(message=generic)

        elapsed = seconds_since_last_otp(user, "VERIFY_EMAIL")
        if elapsed is not None and elapsed < OTP_RESEND_COOLDOWN_SECONDS:
            wait = int(OTP_RESEND_COOLDOWN_SECONDS - elapsed) + 1
            return success_response(
                data={"retry_after": wait},
                message=f"Please wait {wait} seconds before requesting another code.",
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            )

        code = create_otp(user, purpose="VERIFY_EMAIL")
        send_otp_email(user, code, "VERIFY_EMAIL")
        data = {"debug_otp": code} if settings.DEBUG else None
        return success_response(data=data, message=generic)


class VerifyOTPView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=VerifyOTPSerializer)
    def post(self, request):
        serializer = VerifyOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        user = User.objects.filter(id=serializer.validated_data["user_id"]).first()
        if not user:
            return success_response(message="Invalid user.", status_code=400)

        ok, msg = verify_otp(user, serializer.validated_data["code"], purpose="VERIFY_EMAIL")
        if not ok:
            return success_response(message=msg, status_code=400)

        user.status = AccountStatus.ACTIVE
        user.save(update_fields=["status"])
        return success_response(data=tokens_for_user(user), message="Email verified.")


class LoginView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "login"

    @extend_schema(request=LoginSerializer)
    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        user = authenticate(
            username=serializer.validated_data["username"],
            password=serializer.validated_data["password"],
        )
        if not user:
            return success_response(message="Invalid credentials.", status_code=401)
        if user.status != AccountStatus.ACTIVE:
            return success_response(message=f"Account is {user.status}.", status_code=403)

        data = tokens_for_user(user)
        data["user"] = UserSerializer(user).data
        return success_response(data=data, message="Login successful.")


class ForgotPasswordView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=ForgotPasswordSerializer)
    def post(self, request):
        serializer = ForgotPasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        user = User.objects.filter(email__iexact=serializer.validated_data["email"]).first()
        if user:
            code = create_otp(user, purpose="RESET_PASSWORD")
            send_otp_email(user, code, "RESET_PASSWORD")
            data = {"debug_otp": code} if settings.DEBUG else None
            return success_response(message="If that email exists, an OTP was sent.", data=data)
        return success_response(message="If that email exists, an OTP was sent.")


class ResetPasswordView(APIView):
    permission_classes = [AllowAny]

    @extend_schema(request=ResetPasswordSerializer)
    def post(self, request):
        serializer = ResetPasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        user = User.objects.filter(email__iexact=serializer.validated_data["email"]).first()
        if not user:
            return success_response(message="Invalid request.", status_code=400)

        ok, msg = verify_otp(user, serializer.validated_data["code"], purpose="RESET_PASSWORD")
        if not ok:
            return success_response(message=msg, status_code=400)

        user.set_password(serializer.validated_data["new_password"])
        user.save()
        return success_response(message="Password reset successful.")


class MeView(APIView):
    """GET your profile; PATCH full_name / email / phone."""

    permission_classes = [IsAuthenticated]

    @extend_schema(responses=UserSerializer)
    def get(self, request):
        return success_response(data=UserSerializer(request.user).data)

    @extend_schema(request=UpdateProfileSerializer, responses=UserSerializer)
    def patch(self, request):
        serializer = UpdateProfileSerializer(request.user, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        return success_response(data=UserSerializer(user).data, message="Profile updated.")


class ChangePasswordView(APIView):
    permission_classes = [IsAuthenticated]

    @extend_schema(request=ChangePasswordSerializer)
    def post(self, request):
        serializer = ChangePasswordSerializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        request.user.set_password(serializer.validated_data["new_password"])
        request.user.save(update_fields=["password"])
        return success_response(message="Password changed.")


def _blacklist_all_tokens(user):
    from rest_framework_simplejwt.token_blacklist.models import BlacklistedToken, OutstandingToken

    for token in OutstandingToken.objects.filter(user=user):
        BlacklistedToken.objects.get_or_create(token=token)


class DeleteAccountView(APIView):
    """Closes the account. Orders and payments must keep their history, so the
    user is anonymised and disabled instead of being removed from the database."""

    permission_classes = [IsAuthenticated]

    @extend_schema(request=DeleteAccountSerializer)
    def post(self, request):
        serializer = DeleteAccountSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = request.user
        if not user.check_password(serializer.validated_data["password"]):
            return success_response(message="Incorrect password.", status_code=400)

        from marketplace.models import Product  # local import avoids an app import cycle

        with transaction.atomic():
            Product.objects.filter(seller=user).update(is_active=False)
            Address.objects.filter(user=user).delete()
            _blacklist_all_tokens(user)

            user.username = f"deleted_user_{user.id}"
            user.email = f"deleted_user_{user.id}@deleted.invalid"
            user.first_name = ""
            user.last_name = ""
            user.phone = None
            user.status = AccountStatus.DISABLED
            user.is_active = False
            user.set_unusable_password()
            user.save()

        return success_response(message="Your account has been deleted.")


class AdminPingView(APIView):
    permission_classes = [IsAdmin]

    def get(self, request):
        return success_response(message="You are an authenticated ADMIN. Access granted.")


class LogoutView(APIView):
    permission_classes = [IsAuthenticated]

    @extend_schema(request=LogoutSerializer)
    def post(self, request):
        serializer = LogoutSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            token = RefreshToken(serializer.validated_data["refresh"])
            token.blacklist()
        except TokenError:
            return success_response(message="Invalid or already-expired token.", status_code=400)
        return success_response(message="Logged out.")


# ---------------------------------------------------------------- addresses

class AddressListCreateView(generics.ListCreateAPIView):
    """Your saved delivery addresses. The first one you add becomes the default."""

    serializer_class = AddressSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Address.objects.filter(user=self.request.user)

    def perform_create(self, serializer):
        user = self.request.user
        with transaction.atomic():
            make_default = serializer.validated_data.get("is_default") or not Address.objects.filter(user=user).exists()
            if make_default:
                Address.objects.filter(user=user, is_default=True).update(is_default=False)
            serializer.save(user=user, is_default=make_default)


class AddressDetailView(generics.RetrieveUpdateDestroyAPIView):
    serializer_class = AddressSerializer
    permission_classes = [IsAuthenticated]
    http_method_names = ["get", "patch", "delete", "head", "options"]

    def get_queryset(self):
        return Address.objects.filter(user=self.request.user)

    def perform_update(self, serializer):
        with transaction.atomic():
            if serializer.validated_data.get("is_default"):
                Address.objects.filter(user=self.request.user, is_default=True) \
                    .exclude(pk=serializer.instance.pk).update(is_default=False)
            serializer.save()

    def perform_destroy(self, instance):
        with transaction.atomic():
            was_default = instance.is_default
            instance.delete()
            if was_default:
                newest = Address.objects.filter(user=self.request.user).order_by("-updated_at").first()
                if newest:
                    newest.is_default = True
                    newest.save(update_fields=["is_default"])


class SetDefaultAddressView(APIView):
    permission_classes = [IsAuthenticated]

    @extend_schema(request=None, responses=AddressSerializer)
    def post(self, request, pk):
        address = Address.objects.filter(pk=pk, user=request.user).first()
        if not address:
            return success_response(message="Address not found.", status_code=404)
        with transaction.atomic():
            Address.objects.filter(user=request.user, is_default=True).update(is_default=False)
            address.is_default = True
            address.save(update_fields=["is_default"])
        return success_response(data=AddressSerializer(address).data, message="Default address updated.")
