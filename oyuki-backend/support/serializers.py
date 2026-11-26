from django.db.models import Q
from rest_framework import serializers

from common.validators import validate_image_file
from orders.models import Order
from .models import SupportTicket, TicketCategory, TicketMessage


def _url(serializer, file_field):
    if not file_field:
        return None
    request = serializer.context.get("request")
    return request.build_absolute_uri(file_field.url) if request else file_field.url


class TicketMessageSerializer(serializers.ModelSerializer):
    sender_name = serializers.SerializerMethodField()
    attachment = serializers.SerializerMethodField()

    class Meta:
        model = TicketMessage
        fields = ["id", "body", "attachment", "from_staff", "sender_name", "created_at"]

    def get_sender_name(self, obj) -> str:
        if obj.from_staff:
            return "Oyuki Support"
        if obj.sender is None:
            return "Deleted user"
        return obj.sender.get_full_name() or obj.sender.username

    def get_attachment(self, obj) -> str | None:
        return _url(self, obj.attachment)


class TicketSerializer(serializers.ModelSerializer):
    """List shape: no messages, just the latest one as a preview."""

    last_message = serializers.SerializerMethodField()
    user_name = serializers.CharField(source="user.username", read_only=True)
    user_role = serializers.CharField(source="user.role", read_only=True)

    class Meta:
        model = SupportTicket
        fields = ["id", "subject", "category", "status", "order", "user_name", "user_role",
                  "last_message", "last_message_at", "created_at"]

    def get_last_message(self, obj) -> str:
        last = obj.messages.order_by("-created_at").first()
        return last.body[:140] if last else ""


class TicketDetailSerializer(TicketSerializer):
    messages = TicketMessageSerializer(many=True, read_only=True)

    class Meta(TicketSerializer.Meta):
        fields = TicketSerializer.Meta.fields + ["messages"]


class CreateTicketSerializer(serializers.Serializer):
    subject = serializers.CharField(max_length=150)
    category = serializers.ChoiceField(choices=TicketCategory.choices, default=TicketCategory.OTHER)
    order = serializers.IntegerField(required=False, allow_null=True)
    message = serializers.CharField(max_length=4000)
    attachment = serializers.ImageField(required=False, validators=[validate_image_file])

    def validate_order(self, order_id):
        if order_id is None:
            return None
        user = self.context["request"].user
        order = Order.objects.filter(pk=order_id) \
            .filter(Q(customer=user) | Q(seller=user) | Q(rider=user)).first()
        if not order:
            raise serializers.ValidationError("That order isn't one of yours.")
        return order


class ReplySerializer(serializers.Serializer):
    body = serializers.CharField(max_length=4000)
    attachment = serializers.ImageField(required=False, validators=[validate_image_file])


class StaffStatusSerializer(serializers.Serializer):
    status = serializers.ChoiceField(choices=[("OPEN", "Open"), ("ANSWERED", "Answered"), ("CLOSED", "Closed")])


class ChatTurnSerializer(serializers.Serializer):
    sender = serializers.ChoiceField(choices=["user", "bot"], source="from")
    text = serializers.CharField(max_length=2000)

    def to_internal_value(self, data):
        # The app sends {"from": "user", "text": ...}; "from" is a Python keyword.
        if isinstance(data, dict) and "from" in data and "sender" not in data:
            data = {**data, "sender": data["from"]}
        return super().to_internal_value(data)


class ChatMessageSerializer(serializers.Serializer):
    message = serializers.CharField(max_length=2000, allow_blank=True)
    history = ChatTurnSerializer(many=True, required=False, default=list)


class ChatHandoffSerializer(serializers.Serializer):
    history = ChatTurnSerializer(many=True, min_length=1)
    order = serializers.IntegerField(required=False, allow_null=True)
