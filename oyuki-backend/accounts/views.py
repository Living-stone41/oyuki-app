from django.conf import settings
from django.contrib.auth import authenticate, get_user_model
from django.core import signing
from django.db import transaction
from drf_spectacular.utils import extend_schema
from rest_framework import generics, status
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken

from common.responses import success_response
from common.sms import SMSError, sms_enabled
from .models import AccountStatus, Address, TwoFactorMethod
from .permissions import IsAdmin
from .serializers import (
    AddressSerializer, ChangePasswordSerializer, DeleteAccountSerializer,
    ForgotPasswordSerializer, LoginSerializer, LogoutSerializer, RegisterSerializer,
    ResendOTPSerializer, ResetPasswordSerializer, SetTwoFactorSerializer,
    TwoFactorLoginSerializer, TwoFactorResendSerializer, UpdateProfileSerializer,
    UserSerializer, VerifyOTPSerializer, VerifyPhoneSerializer,
)
from .utils import (
    EmailSendError, create_otp, mask_email, mask_phone, send_otp_email, send_otp_sms,
    seconds_since_last_otp, verify_otp,
)

SMS_SOON = "Text message codes are coming soon. Please use email for now."


User = get_user_model()

# Minimum wait before another verification code can be sent.
OTP_RESEND_COOLDOWN_SECONDS = 30


def tokens_for_user(user):
    refresh = RefreshToken.for_user(user)
    return {"access": str(refresh.access_token), "refresh": str(refresh)}


def _wait_response(user, purpose):
    """A 429 response if a code for `purpose` went out too recently, else None."""
    elapsed = seconds_since_last_otp(user, purpose)
    if elapsed is not None and elapsed < OTP_RESEND_COOLDOWN_SECONDS:
        wait = int(OTP_RESEND_COOLDOWN_SECONDS - elapsed) + 1
        return success_response(
            data={"retry_after": wait},
            message=f"Please wait {wait} seconds before requesting another code.",
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
        )
    return None


# ------------------------------------------------------- two-step login

# A login challenge proves "this person just typed the right password".
# It's signed by the server (not stored) and lasts as long as the code.
CHALLENGE_SALT = "oyuki.login-2fa"
CHALLENGE_MAX_AGE = 10 * 60


def make_challenge(user):
    return signing.dumps({"uid": user.id}, salt=CHALLENGE_SALT)


def read_challenge(challenge):
    """The user a challenge was made for, or None if it's invalid or expired."""
    try:
        data = signing.loads(challenge, salt=CHALLENGE_SALT, max_age=CHALLENGE_MAX_AGE)
    except signing.BadSignature:  # also covers SignatureExpired
        return None
    user = User.objects.filter(id=data.get("uid")).first()
    if not user or user.status != AccountStatus.ACTIVE or not user.is_active:
        return None
    return user


def login_code_method(user):
    """SMS only when the phone is confirmed; otherwise fall back to email."""
    if (user.two_factor_method == TwoFactorMethod.SMS and user.phone and user.phone_verified
            and sms_enabled()):
        return TwoFactorMethod.SMS
    return TwoFactorMethod.EMAIL


def send_login_code(user):
    """Sends a login code. Returns (method, masked destination, code).
    Raises SMSError if the text can't be sent."""
    method = login_code_method(user)
    code = create_otp(user, purpose="LOGIN_2FA")
    if method == TwoFactorMethod.SMS:
        send_otp_sms(user.phone, code, "LOGIN_2FA")
        return method, mask_phone(user.phone), code
    send_otp_email(user, code, "LOGIN_2FA")
    return method, mask_email(user.email), code


def two_factor_response(user, message="Enter the code we sent you to finish logging in."):
    try:
        method, sent_to, code = send_login_code(user)
    except (SMSError, EmailSendError) as e:
        return success_response(message=str(e), status_code=status.HTTP_503_SERVICE_UNAVAILABLE)
    data = {
        "two_factor_required": True,
        "challenge": make_challenge(user),
        "method": method,
        "sent_to": sent_to,
    }
    if settings.DEBUG:
        data["debug_otp"] = code
    return success_response(data=data, message=message)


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
        message = "Registered. Verify your email with the OTP sent."
        try:
            send_otp_email(user, code, "VERIFY_EMAIL")
        except EmailSendError:
            # The account exists; the user can ask for the code again.
            message = "Account created, but we couldn't send the email. Tap Resend code."

        data = {"user_id": user.id}
        if settings.DEBUG:
            data["debug_otp"] = code  # only visible in local dev, never in production

        return success_response(data=data, message=message, status_code=status.HTTP_201_CREATED)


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
        try:
            send_otp_email(user, code, "VERIFY_EMAIL")
        except EmailSendError as e:
            return success_response(message=str(e), status_code=status.HTTP_503_SERVICE_UNAVAILABLE)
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

        if user.two_factor_method != TwoFactorMethod.NONE:
            # Password was right; now the code. No tokens until it's checked.
            return two_factor_response(user)

        data = tokens_for_user(user)
        data["user"] = UserSerializer(user).data
        return success_response(data=data, message="Login successful.")


class TwoFactorLoginView(APIView):
    """Second step of login: the code we emailed or texted."""

    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=TwoFactorLoginSerializer)
    def post(self, request):
        serializer = TwoFactorLoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = read_challenge(serializer.validated_data["challenge"])
        if not user:
            return success_response(message="Your login has expired. Please log in again.", status_code=400)

        ok, msg = verify_otp(user, serializer.validated_data["code"], purpose="LOGIN_2FA")
        if not ok:
            return success_response(message=msg, status_code=400)

        data = tokens_for_user(user)
        data["user"] = UserSerializer(user).data
        return success_response(data=data, message="Login successful.")


class TwoFactorResendView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=TwoFactorResendSerializer)
    def post(self, request):
        serializer = TwoFactorResendSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = read_challenge(serializer.validated_data["challenge"])
        if not user:
            return success_response(message="Your login has expired. Please log in again.", status_code=400)
        wait = _wait_response(user, "LOGIN_2FA")
        if wait:
            return wait
        return two_factor_response(user, message="We sent you a new code.")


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
            try:
                send_otp_email(user, code, "RESET_PASSWORD")
            except EmailSendError as e:
                return success_response(message=str(e), status_code=status.HTTP_503_SERVICE_UNAVAILABLE)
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


# ------------------------------------------------------ phone verification

class SendPhoneCodeView(APIView):
    """Texts a code to the phone number on the account."""

    permission_classes = [IsAuthenticated]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=None)
    def post(self, request):
        user = request.user
        if not sms_enabled():
            return success_response(message=SMS_SOON, status_code=400)
        if not user.phone:
            return success_response(message="Add a phone number to your profile first.", status_code=400)
        if user.phone_verified:
            return success_response(message="Your phone number is already verified.", status_code=400)
        wait = _wait_response(user, "VERIFY_PHONE")
        if wait:
            return wait

        code = create_otp(user, purpose="VERIFY_PHONE")
        try:
            send_otp_sms(user.phone, code, "VERIFY_PHONE")
        except SMSError as e:
            return success_response(message=str(e), status_code=status.HTTP_503_SERVICE_UNAVAILABLE)
        data = {"sent_to": mask_phone(user.phone)}
        if settings.DEBUG:
            data["debug_otp"] = code
        return success_response(data=data, message="We texted you a code.")


class VerifyPhoneView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "otp"

    @extend_schema(request=VerifyPhoneSerializer, responses=UserSerializer)
    def post(self, request):
        serializer = VerifyPhoneSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = request.user
        ok, msg = verify_otp(user, serializer.validated_data["code"], purpose="VERIFY_PHONE")
        if not ok:
            return success_response(message=msg, status_code=400)
        user.phone_verified = True
        user.save(update_fields=["phone_verified"])
        return success_response(data=UserSerializer(user).data, message="Phone number verified.")


class TwoFactorSettingsView(APIView):
    """Turn two-step login on or off, and choose email or SMS."""

    permission_classes = [IsAuthenticated]

    @extend_schema(request=SetTwoFactorSerializer, responses=UserSerializer)
    def post(self, request):
        serializer = SetTwoFactorSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = request.user
        if not user.check_password(serializer.validated_data["password"]):
            return success_response(message="Incorrect password.", status_code=400)

        method = serializer.validated_data["method"]
        if method == TwoFactorMethod.SMS and not sms_enabled():
            return success_response(message=SMS_SOON, status_code=400)
        if method == TwoFactorMethod.SMS and not (user.phone and user.phone_verified):
            return success_response(message="Verify your phone number before choosing text messages.",
                                    status_code=400)
        if method == TwoFactorMethod.EMAIL and not user.email:
            return success_response(message="Add an email address first.", status_code=400)

        user.two_factor_method = method
        user.save(update_fields=["two_factor_method"])
        message = "Two-step login is off." if method == TwoFactorMethod.NONE else "Two-step login is on."
        return success_response(data=UserSerializer(user).data, message=message)
