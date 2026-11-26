import re
import smtplib
from unittest import mock

from django.core import mail
from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from rest_framework_simplejwt.tokens import RefreshToken

from accounts.models import Role, TwoFactorMethod
from common.sms import SMSError, normalize_phone
from common.test_utils import create_user

PASSWORD = "TestPass123!"


def sign_in(client, user):
    """Acts as `user` without the login endpoint (which may ask for a code)."""
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {RefreshToken.for_user(user).access_token}")


def code_in(text):
    return re.search(r"\b(\d{6})\b", text).group(1)


class TwoFactorBase(APITestCase):
    def setUp(self):
        self.user = create_user(Role.CUSTOMER, username="twofa", email="twofa@example.com",
                                phone="+2348031234567")

    def login_password(self):
        return self.client.post(reverse("login"), {"username": "twofa", "password": PASSWORD}, format="json")

    def set_method(self, method, password=PASSWORD):
        sign_in(self.client, self.user)
        response = self.client.post(reverse("two-factor"), {"method": method, "password": password},
                                    format="json")
        self.client.credentials()
        return response


class EmailTwoFactorTests(TwoFactorBase):
    def test_login_without_two_factor_still_returns_tokens(self):
        response = self.login_password()
        self.assertEqual(response.status_code, 200)
        self.assertIn("access", response.data["data"])

    def test_turning_on_needs_the_right_password(self):
        self.assertEqual(self.set_method("EMAIL", password="wrong").status_code, 400)
        self.user.refresh_from_db()
        self.assertEqual(self.user.two_factor_method, TwoFactorMethod.NONE)

    def test_login_asks_for_emailed_code_then_signs_in(self):
        self.assertEqual(self.set_method("EMAIL").status_code, 200)
        mail.outbox.clear()

        first = self.login_password()
        self.assertEqual(first.status_code, 200)
        data = first.data["data"]
        self.assertTrue(data["two_factor_required"])
        self.assertNotIn("access", data)
        self.assertEqual(data["method"], "EMAIL")
        self.assertEqual(len(mail.outbox), 1)

        second = self.client.post(reverse("login-2fa"),
                                  {"challenge": data["challenge"], "code": code_in(mail.outbox[0].body)},
                                  format="json")
        self.assertEqual(second.status_code, 200)
        self.assertIn("access", second.data["data"])
        self.assertEqual(second.data["data"]["user"]["username"], "twofa")

    def test_wrong_code_is_refused(self):
        self.set_method("EMAIL")
        challenge = self.login_password().data["data"]["challenge"]
        response = self.client.post(reverse("login-2fa"), {"challenge": challenge, "code": "000000"},
                                    format="json")
        self.assertEqual(response.status_code, 400)

    def test_forged_challenge_is_refused(self):
        response = self.client.post(reverse("login-2fa"), {"challenge": "not-a-real-one", "code": "123456"},
                                    format="json")
        self.assertEqual(response.status_code, 400)

    def test_resend_waits_30_seconds(self):
        self.set_method("EMAIL")
        challenge = self.login_password().data["data"]["challenge"]
        response = self.client.post(reverse("login-2fa-resend"), {"challenge": challenge}, format="json")
        self.assertEqual(response.status_code, 429)

    def test_turning_off(self):
        self.set_method("EMAIL")
        self.assertEqual(self.set_method("NONE").status_code, 200)
        self.assertIn("access", self.login_password().data["data"])


class SmsComingSoonTests(TwoFactorBase):
    """Without an SMS company set up, text codes are switched off."""

    def test_sms_option_is_refused(self):
        self.user.phone_verified = True
        self.user.save(update_fields=["phone_verified"])
        response = self.set_method("SMS")
        self.assertEqual(response.status_code, 400)
        self.assertIn("coming soon", response.data["message"])

    def test_phone_code_is_refused(self):
        sign_in(self.client, self.user)
        self.assertEqual(self.client.post(reverse("phone-send-code")).status_code, 400)

    def test_profile_says_sms_is_not_available(self):
        sign_in(self.client, self.user)
        self.assertFalse(self.client.get(reverse("me")).data["data"]["sms_codes_available"])


@mock.patch("accounts.utils.send_mail", side_effect=smtplib.SMTPException("bad password"))
class EmailFailureTests(TwoFactorBase):
    def test_sign_up_still_works_and_says_to_resend(self, send_mail):
        payload = {"username": "brandnew", "email": "brandnew@example.com",
                   "password": "StrongPass123!", "role": "CUSTOMER"}
        response = self.client.post(reverse("register"), payload, format="json")
        self.assertEqual(response.status_code, 201)
        self.assertIn("Resend", response.data["message"])

    def test_forgot_password_reports_the_problem(self, send_mail):
        response = self.client.post(reverse("forgot-password"), {"email": "twofa@example.com"}, format="json")
        self.assertEqual(response.status_code, 503)


@override_settings(TERMII_API_KEY="test-key")
@mock.patch("accounts.utils.send_sms")
class SmsTwoFactorTests(TwoFactorBase):
    def verify_phone(self, send_sms):
        sign_in(self.client, self.user)
        sent = self.client.post(reverse("phone-send-code"))
        self.assertEqual(sent.status_code, 200)
        code = code_in(send_sms.call_args[0][1])
        verified = self.client.post(reverse("phone-verify"), {"code": code}, format="json")
        self.client.credentials()
        return verified

    def test_sms_needs_a_verified_phone(self, send_sms):
        self.assertEqual(self.set_method("SMS").status_code, 400)

    def test_verify_phone_then_login_by_text(self, send_sms):
        verified = self.verify_phone(send_sms)
        self.assertEqual(verified.status_code, 200)
        self.assertTrue(verified.data["data"]["phone_verified"])
        self.assertEqual(self.set_method("SMS").status_code, 200)

        data = self.login_password().data["data"]
        self.assertEqual(data["method"], "SMS")
        self.assertTrue(data["sent_to"].endswith("4567"))
        code = code_in(send_sms.call_args[0][1])
        response = self.client.post(reverse("login-2fa"), {"challenge": data["challenge"], "code": code},
                                    format="json")
        self.assertIn("access", response.data["data"])

    def test_new_phone_number_must_be_verified_again(self, send_sms):
        self.verify_phone(send_sms)
        self.set_method("SMS")
        sign_in(self.client, self.user)
        self.client.patch(reverse("me"), {"phone": "08099998888"}, format="json")
        self.user.refresh_from_db()
        self.assertFalse(self.user.phone_verified)
        self.assertEqual(self.user.two_factor_method, TwoFactorMethod.EMAIL)

    def test_no_phone_number(self, send_sms):
        sign_in(self.client, create_user(Role.CUSTOMER, username="nophone", email="nophone@example.com"))
        self.assertEqual(self.client.post(reverse("phone-send-code")).status_code, 400)

    def test_sms_company_failure_is_a_503(self, send_sms):
        send_sms.side_effect = SMSError("We couldn't send the text message.")
        sign_in(self.client, self.user)
        self.assertEqual(self.client.post(reverse("phone-send-code")).status_code, 503)


class NormalizePhoneTests(APITestCase):
    def test_nigerian_formats(self):
        self.assertEqual(normalize_phone("0803 123 4567"), "2348031234567")
        self.assertEqual(normalize_phone("+234 803 123 4567"), "2348031234567")
        self.assertEqual(normalize_phone("2348031234567"), "2348031234567")
