import hashlib
import logging

from django.utils import timezone
from datetime import timedelta
from .models import OTP
from django.core.mail import send_mail
from django.utils.html import escape
from django.conf import settings

from common.sms import send_sms

logger = logging.getLogger(__name__)


class EmailSendError(Exception):
    """The email server refused the message or couldn't be reached."""

def hash_code(code: str) -> str:
    return hashlib.sha256(code.encode()).hexdigest()


def create_otp(user, purpose: str, ttl_minutes: int = 10) -> str:
    # Only the newest code is ever checked, so drop older ones for this purpose.
    OTP.objects.filter(user=user, purpose=purpose).delete()
    code = OTP.generate_code()
    OTP.objects.create(
        user=user,
        code_hash=hash_code(code),
        purpose=purpose,
        expires_at=timezone.now() + timedelta(minutes=ttl_minutes),
    )
    return code  # plain code goes out via email; only the hash is stored


def verify_otp(user, code: str, purpose: str) -> tuple[bool, str]:
    otp = OTP.objects.filter(user=user, purpose=purpose).order_by("-created_at").first()
    if not otp:
        return False, "No OTP found."
    if otp.is_expired():
        return False, "OTP expired."
    if otp.attempts >= 5:
        return False, "Too many attempts."

    otp.attempts += 1
    otp.save(update_fields=["attempts"])

    if otp.code_hash != hash_code(code):
        return False, "Incorrect code."

    otp.delete()
    return True, "OK"


def send_otp_email(user, code: str, purpose: str):
    subject_map = {
        "VERIFY_EMAIL": "Verify your Oyuki account",
        "RESET_PASSWORD": "Reset your Oyuki password",
        "LOGIN_2FA": "Your Oyuki login code",
    }
    subject = subject_map.get(purpose, "Your Oyuki verification code")
    intro = {
        "VERIFY_EMAIL": "Welcome to Oyuki! Use this code to verify your email address:",
        "RESET_PASSWORD": "Use this code to reset your Oyuki password:",
        "LOGIN_2FA": "Use this code to finish logging in to Oyuki:",
    }.get(purpose, "Your Oyuki verification code is:")
    name = user.first_name or user.username
    message = (
        f"Hi {name},\n\n{intro}\n\n    {code}\n\n"
        "The code expires in 10 minutes. If you didn't ask for it, you can ignore this email; "
        "nobody can use it without your password.\n\nThe Oyuki team"
    )
    # Brevo refuses emails without an HTML version, so send both.
    html = (
        '<div style="font-family:Arial,sans-serif;font-size:15px;color:#212529;line-height:1.5">'
        f"<p>Hi {escape(name)},</p><p>{escape(intro)}</p>"
        '<p style="font-size:28px;font-weight:bold;letter-spacing:6px;color:#198754">'
        f"{escape(code)}</p>"
        "<p>The code expires in 10 minutes. If you didn't ask for it, you can ignore this email; "
        "nobody can use it without your password.</p><p>The Oyuki team</p></div>"
    )
    try:
        send_mail(subject, message, settings.DEFAULT_FROM_EMAIL, [user.email],
                  fail_silently=False, html_message=html)
    except Exception as e:  # SMTP errors, or the email API (Brevo) refusing
        logger.error("Couldn't email %s to %s: %s", purpose, user.email, e)
        raise EmailSendError("We couldn't send the email right now. Please try again in a moment.") from e


def seconds_since_last_otp(user, purpose: str):
    """Seconds since the latest code for this purpose was created, or None."""
    otp = OTP.objects.filter(user=user, purpose=purpose).order_by("-created_at").first()
    if not otp:
        return None
    return (timezone.now() - otp.created_at).total_seconds()


def send_otp_sms(phone: str, code: str, purpose: str):
    """Texts a code. Raises common.sms.SMSError if it can't be sent."""
    what = {
        "VERIFY_PHONE": "Your Oyuki phone verification code is",
        "LOGIN_2FA": "Your Oyuki login code is",
    }.get(purpose, "Your Oyuki code is")
    send_sms(phone, f"{what} {code}. It expires in 10 minutes. Don't share it with anyone.")


def mask_email(email: str) -> str:
    """"adaeze@gmail.com" -> "ad****@gmail.com"."""
    name, _, domain = (email or "").partition("@")
    if not domain:
        return email
    return f"{name[:2]}{'*' * max(len(name) - 2, 2)}@{domain}"


def mask_phone(phone: str) -> str:
    """"+2348031234567" -> "*********4567"."""
    digits = phone or ""
    return f"{'*' * max(len(digits) - 4, 0)}{digits[-4:]}"
