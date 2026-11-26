"""Sending text messages.

Uses Termii (https://developer.termii.com) when TERMII_API_KEY is set in
.env. Without a key, the message is printed to the server console instead,
so codes can still be tested locally (the same way emails are printed).
"""
import json
import logging
import urllib.error
import urllib.request

from django.conf import settings

logger = logging.getLogger(__name__)


class SMSError(Exception):
    """The SMS company refused or couldn't be reached."""


def sms_enabled() -> bool:
    """Text-message codes are offered only once an SMS company is set up."""
    return bool(getattr(settings, "TERMII_API_KEY", ""))


def normalize_phone(phone: str) -> str:
    """Nigerian numbers in the international form Termii expects:
    "0803 123 4567" / "+2348031234567" -> "2348031234567"."""
    digits = "".join(ch for ch in (phone or "") if ch.isdigit())
    if digits.startswith("0") and len(digits) == 11:
        digits = "234" + digits[1:]
    return digits


def send_sms(phone: str, message: str) -> None:
    to = normalize_phone(phone)
    if not to:
        raise SMSError("No phone number.")

    api_key = getattr(settings, "TERMII_API_KEY", "")
    if not api_key:
        # Local development: show the text where the developer can see it.
        print(f"\n----- SMS to {to} (TERMII_API_KEY not set) -----\n{message}\n-----\n")
        logger.warning("SMS not sent (no TERMII_API_KEY) -> %s", to)
        return

    payload = {
        "api_key": api_key,
        "to": to,
        "from": settings.TERMII_SENDER_ID,
        "sms": message,
        "type": "plain",
        # "dnd" reaches numbers on Do-Not-Disturb, which matters for codes.
        # It needs a sender ID approved by Termii for DND.
        "channel": settings.TERMII_CHANNEL,
    }
    request = urllib.request.Request(
        settings.TERMII_BASE_URL.rstrip("/") + "/api/sms/send",
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            body = response.read().decode(errors="replace")
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")[:300]
        logger.error("Termii refused SMS to %s: %s %s", to, e.code, detail)
        raise SMSError("We couldn't send the text message. Please try again later.") from e
    except (urllib.error.URLError, TimeoutError) as e:
        logger.error("Termii unreachable: %s", e)
        raise SMSError("We couldn't send the text message. Please try again later.") from e
    logger.info("SMS sent to %s: %s", to, body[:200])
