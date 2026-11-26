from rest_framework import serializers
from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password

from .models import Address, Role, TwoFactorMethod

User = get_user_model()

# Staff roles are created by an admin (Django admin / createsuperuser), never
# through public sign-up.
SELF_REGISTER_ROLES = (Role.CUSTOMER, Role.SELLER, Role.RIDER)


def split_full_name(full_name: str):
    parts = (full_name or "").strip().split(None, 1)
    first = parts[0] if parts else ""
    last = parts[1] if len(parts) > 1 else ""
    return first[:150], last[:150]


def email_in_use(email, exclude_user=None):
    qs = User.objects.filter(email__iexact=email)
    if exclude_user is not None:
        qs = qs.exclude(pk=exclude_user.pk)
    return qs.exists()


class RegisterSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, validators=[validate_password])
    full_name = serializers.CharField(write_only=True, required=False, allow_blank=True, max_length=300)
    role = serializers.ChoiceField(choices=[(r.value, r.label) for r in SELF_REGISTER_ROLES])

    class Meta:
        model = User
        fields = ["id", "username", "email", "phone", "password", "role", "full_name"]
        extra_kwargs = {"email": {"required": True, "allow_blank": False}}

    def validate_email(self, value):
        if email_in_use(value):
            raise serializers.ValidationError("An account with this email already exists.")
        return value

    def validate_phone(self, value):
        # Store "" as NULL so several users without a phone don't clash on the
        # unique constraint.
        return value or None

    def create(self, validated_data):
        password = validated_data.pop("password")
        first, last = split_full_name(validated_data.pop("full_name", ""))
        user = User(first_name=first, last_name=last, **validated_data)
        user.set_password(password)
        user.save()
        return user


class UserSerializer(serializers.ModelSerializer):
    full_name = serializers.SerializerMethodField()
    # False until an SMS company is set up: the app shows "Coming soon".
    sms_codes_available = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = ["id", "username", "full_name", "email", "phone", "phone_verified",
                  "two_factor_method", "sms_codes_available", "role", "status"]
        read_only_fields = fields

    def get_full_name(self, obj) -> str:
        return obj.get_full_name()

    def get_sms_codes_available(self, obj) -> bool:
        from common.sms import sms_enabled

        return sms_enabled()


class UpdateProfileSerializer(serializers.ModelSerializer):
    """PATCH accounts/me/ — every field is optional."""

    full_name = serializers.CharField(required=False, allow_blank=True, max_length=300)

    class Meta:
        model = User
        fields = ["full_name", "email", "phone"]
        extra_kwargs = {
            "email": {"required": False, "allow_blank": False},
            "phone": {"required": False, "allow_null": True, "allow_blank": True},
        }

    def validate_email(self, value):
        if email_in_use(value, exclude_user=self.instance):
            raise serializers.ValidationError("An account with this email already exists.")
        return value

    def validate_phone(self, value):
        return value or None

    def update(self, instance, validated_data):
        if "full_name" in validated_data:
            instance.first_name, instance.last_name = split_full_name(validated_data.pop("full_name"))
        if "phone" in validated_data and validated_data["phone"] != instance.phone:
            # A new number has to be confirmed again before codes go to it.
            instance.phone_verified = False
            if instance.two_factor_method == TwoFactorMethod.SMS:
                instance.two_factor_method = TwoFactorMethod.EMAIL
        for field, value in validated_data.items():
            setattr(instance, field, value)
        instance.save()
        return instance


class ChangePasswordSerializer(serializers.Serializer):
    old_password = serializers.CharField(write_only=True)
    new_password = serializers.CharField(write_only=True)

    def validate(self, attrs):
        user = self.context["request"].user
        if not user.check_password(attrs["old_password"]):
            raise serializers.ValidationError({"old_password": "Your current password is incorrect."})
        validate_password(attrs["new_password"], user=user)
        return attrs


class DeleteAccountSerializer(serializers.Serializer):
    password = serializers.CharField(write_only=True)


class ResendOTPSerializer(serializers.Serializer):
    user_id = serializers.IntegerField()


class LoginSerializer(serializers.Serializer):
    username = serializers.CharField()
    password = serializers.CharField(write_only=True)


class VerifyOTPSerializer(serializers.Serializer):
    user_id = serializers.IntegerField()
    code = serializers.CharField(max_length=6)


class ForgotPasswordSerializer(serializers.Serializer):
    email = serializers.EmailField()


class ResetPasswordSerializer(serializers.Serializer):
    email = serializers.EmailField()
    code = serializers.CharField(max_length=6)
    new_password = serializers.CharField(write_only=True, validators=[validate_password])


class LogoutSerializer(serializers.Serializer):
    refresh = serializers.CharField()


class AddressSerializer(serializers.ModelSerializer):
    class Meta:
        model = Address
        fields = ["id", "label", "address", "latitude", "longitude", "is_default",
                  "created_at", "updated_at"]
        read_only_fields = ["id", "created_at", "updated_at"]


class VerifyPhoneSerializer(serializers.Serializer):
    code = serializers.CharField(max_length=6)


class SetTwoFactorSerializer(serializers.Serializer):
    """Turn two-step login on (EMAIL / SMS) or off (NONE). Needs the password."""

    method = serializers.ChoiceField(choices=TwoFactorMethod.choices)
    password = serializers.CharField(write_only=True)


class TwoFactorLoginSerializer(serializers.Serializer):
    challenge = serializers.CharField()
    code = serializers.CharField(max_length=6)


class TwoFactorResendSerializer(serializers.Serializer):
    challenge = serializers.CharField()
