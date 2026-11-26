from django.conf import settings
from django.db import models

from common.models import TimeStampedModel
from common.storage import support_attachment_path
from common.validators import validate_image_file


class TicketCategory(models.TextChoices):
    ORDER = "ORDER", "An order"
    PAYMENT = "PAYMENT", "Payment"
    DELIVERY = "DELIVERY", "Delivery"
    ACCOUNT = "ACCOUNT", "My account"
    STORE = "STORE", "My store"
    OTHER = "OTHER", "Something else"


class TicketStatus(models.TextChoices):
    OPEN = "OPEN", "Waiting for Oyuki"
    ANSWERED = "ANSWERED", "Oyuki replied"
    CLOSED = "CLOSED", "Closed"


class SupportTicket(TimeStampedModel):
    """A question or problem from a customer, seller or rider, answered by
    Oyuki staff in the app or in Django admin."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
                             related_name="support_tickets")
    subject = models.CharField(max_length=150)
    category = models.CharField(max_length=10, choices=TicketCategory.choices, default=TicketCategory.OTHER)
    order = models.ForeignKey("orders.Order", on_delete=models.SET_NULL, null=True, blank=True,
                              related_name="support_tickets")
    status = models.CharField(max_length=10, choices=TicketStatus.choices, default=TicketStatus.OPEN)
    last_message_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-last_message_at", "-created_at"]

    def __str__(self):
        return f"#{self.id} {self.subject}"


class TicketMessage(models.Model):
    ticket = models.ForeignKey(SupportTicket, on_delete=models.CASCADE, related_name="messages")
    sender = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, blank=True,
                               related_name="support_messages")
    # True for replies from Oyuki staff.
    from_staff = models.BooleanField(default=False)
    body = models.TextField()
    attachment = models.ImageField(upload_to=support_attachment_path, validators=[validate_image_file],
                                   null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["created_at"]

    def __str__(self):
        return f"Message on ticket #{self.ticket_id}"
