from django.db.models.signals import post_save
from django.dispatch import receiver

from notifications.models import NotificationType
from notifications.services import notify
from .models import TicketMessage, TicketStatus


@receiver(post_save, sender=TicketMessage)
def staff_reply_notifies_user(sender, instance, created, **kwargs):
    """Covers replies from the staff endpoints and from Django admin."""
    if not created or not instance.from_staff:
        return
    ticket = instance.ticket
    ticket.last_message_at = instance.created_at
    if ticket.status != TicketStatus.CLOSED:
        ticket.status = TicketStatus.ANSWERED
    ticket.save(update_fields=["last_message_at", "status", "updated_at"])
    notify(ticket.user, NotificationType.GENERAL, "Oyuki support replied",
           f"{ticket.subject}: {instance.body[:120]}", "ticket", ticket.id)
