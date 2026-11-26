from django.contrib.auth import get_user_model
from django.db import transaction
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import generics, status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import BasePermission, IsAuthenticated
from rest_framework.views import APIView

from accounts.models import Role
from common.responses import success_response
from notifications.models import NotificationType
from notifications.services import notify
from .chatbot import get_reply
from .models import SupportTicket, TicketCategory, TicketMessage, TicketStatus
from .serializers import (
    ChatHandoffSerializer, ChatMessageSerializer, CreateTicketSerializer, ReplySerializer,
    StaffStatusSerializer, TicketDetailSerializer, TicketSerializer,
)

User = get_user_model()

STAFF_ROLES = (Role.ADMIN, Role.ACCOUNT_OFFICER, Role.LOGISTICS_ADMIN)
PARSERS = [JSONParser, MultiPartParser, FormParser]


class IsSupportStaff(BasePermission):
    def has_permission(self, request, view):
        user = request.user
        return bool(user and user.is_authenticated and (user.is_staff or user.role in STAFF_ROLES))


def _detail(ticket, request):
    ticket = SupportTicket.objects.prefetch_related("messages__sender").get(pk=ticket.pk)
    return TicketDetailSerializer(ticket, context={"request": request}).data


# ------------------------------------------------------------ users' side

class MyTicketsView(APIView):
    """GET: your tickets. POST: open a new one (multipart for a photo)."""

    permission_classes = [IsAuthenticated]
    parser_classes = PARSERS

    @extend_schema(responses=TicketSerializer(many=True))
    def get(self, request):
        tickets = SupportTicket.objects.filter(user=request.user).prefetch_related("messages")
        return success_response(data=TicketSerializer(tickets, many=True, context={"request": request}).data)

    @extend_schema(request=CreateTicketSerializer, responses=TicketDetailSerializer)
    def post(self, request):
        serializer = CreateTicketSerializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        with transaction.atomic():
            ticket = SupportTicket.objects.create(
                user=request.user, subject=data["subject"], category=data["category"],
                order=data.get("order"), last_message_at=timezone.now(),
            )
            TicketMessage.objects.create(ticket=ticket, sender=request.user, body=data["message"],
                                         attachment=data.get("attachment"))
        for staff in User.objects.filter(role=Role.ADMIN, is_active=True):
            notify(staff, NotificationType.GENERAL, "New support ticket",
                   f"#{ticket.id} from {request.user.username}: {ticket.subject}", "ticket", ticket.id)
        return success_response(data=_detail(ticket, request), message="Ticket sent. We'll reply here.",
                                status_code=status.HTTP_201_CREATED)


class MyTicketDetailView(APIView):
    permission_classes = [IsAuthenticated]

    @extend_schema(responses=TicketDetailSerializer)
    def get(self, request, pk):
        ticket = SupportTicket.objects.filter(pk=pk, user=request.user).first()
        if not ticket:
            return success_response(message="Ticket not found.", status_code=404)
        return success_response(data=_detail(ticket, request))


class MyTicketReplyView(APIView):
    """Adds your message. Replying to a closed ticket opens it again."""

    permission_classes = [IsAuthenticated]
    parser_classes = PARSERS

    @extend_schema(request=ReplySerializer, responses=TicketDetailSerializer)
    def post(self, request, pk):
        ticket = SupportTicket.objects.filter(pk=pk, user=request.user).first()
        if not ticket:
            return success_response(message="Ticket not found.", status_code=404)
        serializer = ReplySerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        message = TicketMessage.objects.create(
            ticket=ticket, sender=request.user, body=serializer.validated_data["body"],
            attachment=serializer.validated_data.get("attachment"),
        )
        ticket.status = TicketStatus.OPEN
        ticket.last_message_at = message.created_at
        ticket.save(update_fields=["status", "last_message_at", "updated_at"])
        return success_response(data=_detail(ticket, request), message="Message sent.",
                                status_code=status.HTTP_201_CREATED)


class MyTicketCloseView(APIView):
    permission_classes = [IsAuthenticated]

    @extend_schema(request=None, responses=TicketDetailSerializer)
    def post(self, request, pk):
        ticket = SupportTicket.objects.filter(pk=pk, user=request.user).first()
        if not ticket:
            return success_response(message="Ticket not found.", status_code=404)
        ticket.status = TicketStatus.CLOSED
        ticket.save(update_fields=["status", "updated_at"])
        return success_response(data=_detail(ticket, request), message="Ticket closed.")


# ------------------------------------------------------------ staff side

class StaffTicketsView(generics.ListAPIView):
    """All tickets for Oyuki staff, newest activity first. ?status=OPEN to filter."""

    serializer_class = TicketSerializer
    permission_classes = [IsSupportStaff]

    def get_queryset(self):
        qs = SupportTicket.objects.select_related("user").prefetch_related("messages")
        wanted = self.request.query_params.get("status")
        return qs.filter(status=wanted) if wanted else qs


class StaffTicketDetailView(APIView):
    permission_classes = [IsSupportStaff]

    @extend_schema(responses=TicketDetailSerializer)
    def get(self, request, pk):
        ticket = SupportTicket.objects.filter(pk=pk).first()
        if not ticket:
            return success_response(message="Ticket not found.", status_code=404)
        return success_response(data=_detail(ticket, request))


class StaffReplyView(APIView):
    """A staff reply. The user is notified (see support/signals.py)."""

    permission_classes = [IsSupportStaff]
    parser_classes = PARSERS

    @extend_schema(request=ReplySerializer, responses=TicketDetailSerializer)
    def post(self, request, pk):
        ticket = SupportTicket.objects.filter(pk=pk).first()
        if not ticket:
            return success_response(message="Ticket not found.", status_code=404)
        serializer = ReplySerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        TicketMessage.objects.create(
            ticket=ticket, sender=request.user, from_staff=True,
            body=serializer.validated_data["body"],
            attachment=serializer.validated_data.get("attachment"),
        )
        return success_response(data=_detail(ticket, request), message="Reply sent.",
                                status_code=status.HTTP_201_CREATED)


class StaffStatusView(APIView):
    permission_classes = [IsSupportStaff]

    @extend_schema(request=StaffStatusSerializer, responses=TicketDetailSerializer)
    def post(self, request, pk):
        ticket = SupportTicket.objects.filter(pk=pk).first()
        if not ticket:
            return success_response(message="Ticket not found.", status_code=404)
        serializer = StaffStatusSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        ticket.status = serializer.validated_data["status"]
        ticket.save(update_fields=["status", "updated_at"])
        return success_response(data=_detail(ticket, request), message="Status updated.")


# ------------------------------------------------------- Oyuki Assistant

class ChatView(APIView):
    """One message to the Oyuki Assistant; returns its reply.
    The brain is support/chatbot.py (a placeholder for now)."""

    permission_classes = [IsAuthenticated]

    @extend_schema(request=ChatMessageSerializer)
    def post(self, request):
        serializer = ChatMessageSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        reply = get_reply(serializer.validated_data["message"],
                          history=serializer.validated_data["history"], user=request.user)
        return success_response(data={
            "reply": reply.text,
            "suggestions": reply.suggestions,
            "offer_handoff": reply.offer_handoff,
        })


class ChatHandoffView(APIView):
    """"Talk to a person": turns the chat so far into a support ticket,
    so a staff member can carry on from where the assistant stopped."""

    permission_classes = [IsAuthenticated]

    @extend_schema(request=ChatHandoffSerializer, responses=TicketDetailSerializer)
    def post(self, request):
        serializer = ChatHandoffSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        turns = serializer.validated_data["history"]

        asked = [t["text"] for t in turns if t["from"] == "user"]
        subject = (asked[-1] if asked else "Chat with the Oyuki Assistant")[:150]
        transcript = "\n".join(
            f"{'Me' if t['from'] == 'user' else 'Assistant'}: {t['text']}" for t in turns
        )

        order = None
        order_id = serializer.validated_data.get("order")
        if order_id:
            order = CreateTicketSerializer(context={"request": request}).validate_order(order_id)

        with transaction.atomic():
            ticket = SupportTicket.objects.create(
                user=request.user, subject=subject,
                category=TicketCategory.ORDER if order else TicketCategory.OTHER,
                order=order, last_message_at=timezone.now(),
            )
            TicketMessage.objects.create(
                ticket=ticket, sender=request.user,
                body=f"I need help from a person. Here is my chat with the assistant:\n\n{transcript}",
            )
        for staff in User.objects.filter(role=Role.ADMIN, is_active=True):
            notify(staff, NotificationType.GENERAL, "New support ticket",
                   f"#{ticket.id} from {request.user.username} (from chat): {ticket.subject}",
                   "ticket", ticket.id)
        return success_response(data=_detail(ticket, request),
                                message="A support person will reply here.",
                                status_code=status.HTTP_201_CREATED)
