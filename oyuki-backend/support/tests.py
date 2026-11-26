import shutil
import tempfile

from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from common.test_utils import create_user, login, make_test_image
from notifications.models import Notification
from orders.models import Order
from .models import SupportTicket, TicketMessage, TicketStatus

TEMP_MEDIA = tempfile.mkdtemp()


@override_settings(MEDIA_ROOT=TEMP_MEDIA)
class SupportTicketTests(APITestCase):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(TEMP_MEDIA, ignore_errors=True)

    def setUp(self):
        self.customer = create_user(Role.CUSTOMER, username="helpme", email="helpme@example.com")
        self.other = create_user(Role.CUSTOMER, username="nosy", email="nosy@example.com")
        self.seller = create_user(Role.SELLER, username="supseller", email="supseller@example.com")
        self.admin = create_user(Role.ADMIN, username="supadmin", email="supadmin@example.com")
        self.order = Order.objects.create(customer=self.customer, seller=self.seller,
                                          delivery_address="1 Test St", subtotal="100.00", total="100.00")

    def open_ticket(self, **extra):
        login(self.client, "helpme")
        payload = {"subject": "Missing tomatoes", "category": "ORDER", "message": "Only 2 of 3 came.", **extra}
        return self.client.post(reverse("my-tickets"), payload, format="json")

    def test_open_a_ticket_and_see_it(self):
        response = self.open_ticket(order=self.order.id)
        self.assertEqual(response.status_code, 201)
        data = response.json()["data"]
        self.assertEqual(data["status"], "OPEN")
        self.assertEqual(data["messages"][0]["body"], "Only 2 of 3 came.")
        self.assertTrue(Notification.objects.filter(user=self.admin, title="New support ticket").exists())

        listed = self.client.get(reverse("my-tickets")).json()["data"]
        self.assertEqual(len(listed), 1)
        self.assertEqual(listed[0]["last_message"], "Only 2 of 3 came.")

    def test_ticket_with_a_photo(self):
        login(self.client, "helpme")
        response = self.client.post(reverse("my-tickets"), {
            "subject": "Damaged", "category": "DELIVERY", "message": "See photo",
            "attachment": make_test_image("damage.jpg"),
        }, format="multipart")
        self.assertEqual(response.status_code, 201)
        self.assertIn("/media/", response.json()["data"]["messages"][0]["attachment"])

    def test_order_must_be_yours(self):
        other_order = Order.objects.create(customer=self.other, seller=self.seller,
                                           delivery_address="2 Test St", subtotal="1.00", total="1.00")
        self.assertEqual(self.open_ticket(order=other_order.id).status_code, 400)

    def test_others_cannot_see_your_ticket(self):
        ticket_id = self.open_ticket().json()["data"]["id"]
        login(self.client, "nosy")
        self.assertEqual(self.client.get(reverse("my-ticket-detail", args=[ticket_id])).status_code, 404)

    def test_staff_reply_notifies_and_user_can_answer_and_close(self):
        ticket_id = self.open_ticket().json()["data"]["id"]

        login(self.client, "supadmin")
        reply = self.client.post(reverse("staff-ticket-reply", args=[ticket_id]),
                                 {"body": "Sorry! We'll refund one."}, format="json")
        self.assertEqual(reply.status_code, 201)
        self.assertEqual(SupportTicket.objects.get(pk=ticket_id).status, TicketStatus.ANSWERED)
        self.assertTrue(Notification.objects.filter(user=self.customer, title="Oyuki support replied").exists())

        login(self.client, "helpme")
        detail = self.client.get(reverse("my-ticket-detail", args=[ticket_id])).json()["data"]
        self.assertEqual(detail["messages"][1]["sender_name"], "Oyuki Support")
        self.client.post(reverse("my-ticket-reply", args=[ticket_id]), {"body": "Thanks"}, format="json")
        self.assertEqual(SupportTicket.objects.get(pk=ticket_id).status, TicketStatus.OPEN)

        self.client.post(reverse("my-ticket-close", args=[ticket_id]))
        self.assertEqual(SupportTicket.objects.get(pk=ticket_id).status, TicketStatus.CLOSED)
        self.assertEqual(TicketMessage.objects.filter(ticket_id=ticket_id).count(), 3)

    def test_customers_cannot_use_staff_endpoints(self):
        ticket_id = self.open_ticket().json()["data"]["id"]
        self.assertEqual(self.client.get(reverse("staff-tickets")).status_code, 403)
        self.assertEqual(self.client.post(reverse("staff-ticket-reply", args=[ticket_id]),
                                          {"body": "hi"}, format="json").status_code, 403)

    def test_staff_can_filter_by_status(self):
        self.open_ticket()
        login(self.client, "supadmin")
        open_rows = self.client.get(reverse("staff-tickets"), {"status": "OPEN"}).json()["data"]["results"]
        closed_rows = self.client.get(reverse("staff-tickets"), {"status": "CLOSED"}).json()["data"]["results"]
        self.assertEqual(len(open_rows), 1)
        self.assertEqual(len(closed_rows), 0)


class ChatbotTests(APITestCase):
    def setUp(self):
        self.customer = create_user(Role.CUSTOMER, username="chatty", email="chatty@example.com")
        login(self.client, "chatty")

    def ask(self, message, history=None):
        return self.client.post(reverse("chat"), {"message": message, "history": history or []},
                                format="json")

    def test_greeting_and_suggestions(self):
        data = self.ask("Hello").json()["data"]
        self.assertIn("Oyuki Assistant", data["reply"])
        self.assertIn("Talk to a person", data["suggestions"])

    def test_known_question(self):
        data = self.ask("How do I pay for my order?").json()["data"]
        self.assertIn("bank transfer", data["reply"])

    def test_unknown_question_offers_a_person(self):
        data = self.ask("What's the weather on Mars?").json()["data"]
        self.assertTrue(data["offer_handoff"])

    def test_handoff_makes_a_ticket_with_the_transcript(self):
        history = [
            {"from": "bot", "text": "Hi! How can I help?"},
            {"from": "user", "text": "My yams were rotten"},
        ]
        response = self.client.post(reverse("chat-handoff"), {"history": history}, format="json")
        self.assertEqual(response.status_code, 201)
        ticket = SupportTicket.objects.get(user=self.customer)
        self.assertEqual(ticket.subject, "My yams were rotten")
        self.assertIn("Assistant: Hi! How can I help?", ticket.messages.first().body)

    def test_needs_login(self):
        self.client.credentials()
        self.assertIn(self.ask("hi").status_code, (401, 403))
