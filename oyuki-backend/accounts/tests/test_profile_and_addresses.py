from datetime import timedelta

from django.contrib.auth import get_user_model
from django.test import override_settings
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APITestCase

from accounts.models import OTP, AccountStatus, Address, Role
from accounts.utils import create_otp
from common.test_utils import create_user, login

User = get_user_model()

REGISTER = {"username": "newbie", "email": "newbie@example.com", "password": "StrongPass123!"}


class RegistrationRoleTests(APITestCase):
    def test_staff_roles_cannot_self_register(self):
        for role in ["ADMIN", "ACCOUNT_OFFICER", "LOGISTICS_ADMIN", "MARKET_AGENT"]:
            payload = {**REGISTER, "username": f"x_{role.lower()}", "email": f"{role.lower()}@x.com", "role": role}
            response = self.client.post(reverse("register"), payload, format="json")
            self.assertEqual(response.status_code, 400, role)
        self.assertFalse(User.objects.filter(username__startswith="x_").exists())

    def test_customer_seller_rider_can_register(self):
        for role in ["CUSTOMER", "SELLER", "RIDER"]:
            payload = {**REGISTER, "username": f"ok_{role.lower()}", "email": f"ok_{role.lower()}@x.com", "role": role}
            response = self.client.post(reverse("register"), payload, format="json")
            self.assertEqual(response.status_code, 201, role)

    def test_full_name_is_saved(self):
        payload = {**REGISTER, "role": "CUSTOMER", "full_name": "Titi Praise Babalola"}
        self.client.post(reverse("register"), payload, format="json")
        user = User.objects.get(username="newbie")
        self.assertEqual(user.first_name, "Titi")
        self.assertEqual(user.last_name, "Praise Babalola")

    def test_duplicate_email_rejected_case_insensitive(self):
        create_user(Role.CUSTOMER, username="taken", email="taken@example.com")
        payload = {**REGISTER, "email": "TAKEN@example.com", "role": "CUSTOMER"}
        response = self.client.post(reverse("register"), payload, format="json")
        self.assertEqual(response.status_code, 400)


class ResendOTPTests(APITestCase):
    def make_pending(self):
        user = User(username="pend", email="pend@example.com", role=Role.CUSTOMER, status=AccountStatus.PENDING)
        user.set_password("StrongPass123!")
        user.save()
        return user

    def test_resend_replaces_code_after_cooldown(self):
        user = self.make_pending()
        old_code = create_otp(user, purpose="VERIFY_EMAIL")
        OTP.objects.filter(user=user).update(created_at=timezone.now() - timedelta(minutes=1))

        response = self.client.post(reverse("resend-otp"), {"user_id": user.id}, format="json")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(OTP.objects.filter(user=user, purpose="VERIFY_EMAIL").count(), 1)

        # The old code no longer works.
        bad = self.client.post(reverse("verify-otp"), {"user_id": user.id, "code": old_code}, format="json")
        self.assertEqual(bad.status_code, 400)

    def test_resend_too_soon_is_refused(self):
        user = self.make_pending()
        create_otp(user, purpose="VERIFY_EMAIL")
        response = self.client.post(reverse("resend-otp"), {"user_id": user.id}, format="json")
        self.assertEqual(response.status_code, 429)

    def test_resend_for_active_or_unknown_user_sends_nothing(self):
        active = create_user(Role.CUSTOMER, username="already", email="already@example.com")
        for user_id in (active.id, 999999):
            response = self.client.post(reverse("resend-otp"), {"user_id": user_id}, format="json")
            self.assertEqual(response.status_code, 200)
        self.assertFalse(OTP.objects.filter(user=active).exists())

    @override_settings(DEBUG=True)
    def test_new_code_verifies(self):
        user = self.make_pending()
        response = self.client.post(reverse("resend-otp"), {"user_id": user.id}, format="json")
        code = response.data["data"]["debug_otp"]
        verify = self.client.post(reverse("verify-otp"), {"user_id": user.id, "code": code}, format="json")
        self.assertEqual(verify.status_code, 200)


class ProfileTests(APITestCase):
    def setUp(self):
        self.user = create_user(Role.CUSTOMER, username="me", email="me@example.com")
        login(self.client, "me")

    def test_get_me_includes_full_name(self):
        self.user.first_name, self.user.last_name = "Ada", "Obi"
        self.user.save()
        response = self.client.get(reverse("me"))
        self.assertEqual(response.data["data"]["full_name"], "Ada Obi")

    def test_patch_updates_profile(self):
        response = self.client.patch(reverse("me"), {
            "full_name": "Ada Obi", "email": "ada@example.com", "phone": "+2348000000001",
        }, format="json")
        self.assertEqual(response.status_code, 200)
        self.user.refresh_from_db()
        self.assertEqual((self.user.first_name, self.user.last_name), ("Ada", "Obi"))
        self.assertEqual(self.user.email, "ada@example.com")
        self.assertEqual(self.user.phone, "+2348000000001")

    def test_cannot_take_another_users_email_or_phone(self):
        create_user(Role.CUSTOMER, username="other", email="other@example.com", phone="+2348000000002")
        self.assertEqual(self.client.patch(reverse("me"), {"email": "other@example.com"}, format="json").status_code, 400)
        self.assertEqual(self.client.patch(reverse("me"), {"phone": "+2348000000002"}, format="json").status_code, 400)

    def test_role_and_status_cannot_be_changed(self):
        self.client.patch(reverse("me"), {"role": "ADMIN", "status": "ACTIVE", "username": "hacker"}, format="json")
        self.user.refresh_from_db()
        self.assertEqual(self.user.role, Role.CUSTOMER)
        self.assertEqual(self.user.username, "me")

    def test_change_password(self):
        wrong = self.client.post(reverse("change-password"),
                                 {"old_password": "nope", "new_password": "BrandNew123!"}, format="json")
        self.assertEqual(wrong.status_code, 400)

        ok = self.client.post(reverse("change-password"),
                              {"old_password": "TestPass123!", "new_password": "BrandNew123!"}, format="json")
        self.assertEqual(ok.status_code, 200)

        self.client.credentials()
        login_response = self.client.post(reverse("login"), {"username": "me", "password": "BrandNew123!"}, format="json")
        self.assertEqual(login_response.status_code, 200)


class DeleteAccountTests(APITestCase):
    def setUp(self):
        self.user = create_user(Role.CUSTOMER, username="leaver", email="leaver@example.com", phone="+2348000000003")
        login(self.client, "leaver")

    def test_wrong_password_keeps_account(self):
        response = self.client.post(reverse("delete-account"), {"password": "wrong"}, format="json")
        self.assertEqual(response.status_code, 400)
        self.user.refresh_from_db()
        self.assertEqual(self.user.status, AccountStatus.ACTIVE)

    def test_delete_anonymises_and_blocks_login(self):
        Address.objects.create(user=self.user, address="1 Test Street")
        response = self.client.post(reverse("delete-account"), {"password": "TestPass123!"}, format="json")
        self.assertEqual(response.status_code, 200)

        self.user.refresh_from_db()
        self.assertEqual(self.user.status, AccountStatus.DISABLED)
        self.assertFalse(self.user.is_active)
        self.assertIsNone(self.user.phone)
        self.assertNotEqual(self.user.email, "leaver@example.com")
        self.assertFalse(Address.objects.filter(user=self.user).exists())

        self.client.credentials()
        login_response = self.client.post(reverse("login"), {"username": "leaver", "password": "TestPass123!"}, format="json")
        self.assertEqual(login_response.status_code, 401)

        # The email and phone are free for a new account.
        payload = {**REGISTER, "email": "leaver@example.com", "phone": "+2348000000003", "role": "CUSTOMER"}
        self.assertEqual(self.client.post(reverse("register"), payload, format="json").status_code, 201)


class AddressTests(APITestCase):
    def setUp(self):
        self.user = create_user(Role.CUSTOMER, username="addr", email="addr@example.com")
        login(self.client, "addr")

    def create(self, address, **extra):
        return self.client.post(reverse("addresses"), {"address": address, **extra}, format="json")

    def test_first_address_becomes_default(self):
        response = self.create("1 Home Street", label="Home")
        self.assertEqual(response.status_code, 201)
        self.assertTrue(response.data["is_default"])
        second = self.create("2 Work Road", label="Work")
        self.assertFalse(second.data["is_default"])

    def test_only_one_default(self):
        self.create("1 Home Street")
        second = self.create("2 Work Road", is_default=True)
        self.assertTrue(second.data["is_default"])
        self.assertEqual(Address.objects.filter(user=self.user, is_default=True).count(), 1)

        first = Address.objects.get(address="1 Home Street")
        response = self.client.post(reverse("address-set-default", args=[first.id]))
        self.assertEqual(response.status_code, 200)
        self.assertEqual(Address.objects.get(is_default=True, user=self.user).id, first.id)

    def test_deleting_default_promotes_another(self):
        home = self.create("1 Home Street").data["id"]
        self.create("2 Work Road")
        self.assertEqual(self.client.delete(reverse("address-detail", args=[home])).status_code, 204)
        self.assertTrue(Address.objects.get(address="2 Work Road").is_default)

    def test_update_address(self):
        address_id = self.create("1 Home Street").data["id"]
        response = self.client.patch(reverse("address-detail", args=[address_id]),
                                     {"address": "10 New Street", "label": "Home"}, format="json")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(Address.objects.get(id=address_id).address, "10 New Street")

    def test_cannot_see_or_change_someone_elses_address(self):
        other = create_user(Role.CUSTOMER, username="other2", email="other2@example.com")
        theirs = Address.objects.create(user=other, address="Secret Street")
        self.assertEqual(self.client.get(reverse("address-detail", args=[theirs.id])).status_code, 404)
        self.assertEqual(self.client.delete(reverse("address-detail", args=[theirs.id])).status_code, 404)
        self.assertEqual(self.client.post(reverse("address-set-default", args=[theirs.id])).status_code, 404)
        listed = self.client.get(reverse("addresses")).data
        # Lists are paginated inside the envelope: {status, message, data: {count, results}}.
        rows = listed["data"]["results"]
        self.assertEqual(rows, [])


class BankDetailsTests(APITestCase):
    def setUp(self):
        create_user(Role.CUSTOMER, username="payer", email="payer@example.com")
        login(self.client, "payer")

    @override_settings(OYUKI_BANK_NAME="Test Bank", OYUKI_BANK_ACCOUNT_NAME="Oyuki Ltd",
                       OYUKI_BANK_ACCOUNT_NUMBER="0123456789")
    def test_returns_configured_details(self):
        response = self.client.get(reverse("bank-details"))
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["data"]["account_number"], "0123456789")

    @override_settings(OYUKI_BANK_NAME="", OYUKI_BANK_ACCOUNT_NAME="", OYUKI_BANK_ACCOUNT_NUMBER="")
    def test_missing_details_returns_503(self):
        self.assertEqual(self.client.get(reverse("bank-details")).status_code, 503)

    def test_requires_login(self):
        self.client.credentials()
        self.assertEqual(self.client.get(reverse("bank-details")).status_code, 401)
