from django.contrib import admin

from .models import SupportTicket, TicketMessage


class TicketMessageInline(admin.TabularInline):
    """Earlier messages, plus an empty row to type a reply in."""

    model = TicketMessage
    extra = 1
    fields = ["created_at", "sender", "from_staff", "body", "attachment"]
    readonly_fields = ["created_at", "sender", "from_staff"]

    def has_change_permission(self, request, obj=None):
        return False  # messages already sent can't be edited


@admin.register(SupportTicket)
class SupportTicketAdmin(admin.ModelAdmin):
    list_display = ["id", "subject", "user", "category", "status", "last_message_at"]
    list_filter = ["status", "category"]
    search_fields = ["id", "subject", "user__username", "user__email"]
    raw_id_fields = ["order"]
    readonly_fields = ["user", "created_at", "last_message_at"]
    inlines = [TicketMessageInline]

    def save_formset(self, request, form, formset, change):
        # A message typed here is a staff reply; the user gets notified.
        for message in formset.save(commit=False):
            if message.pk is None:
                message.sender = request.user
                message.from_staff = True
            message.save()
        formset.save_m2m()
