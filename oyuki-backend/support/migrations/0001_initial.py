import common.storage
import common.validators
import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    initial = True

    dependencies = [
        ("orders", "0002_delivery_updates_reviews_location"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="SupportTicket",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("subject", models.CharField(max_length=150)),
                ("category", models.CharField(choices=[("ORDER", "An order"), ("PAYMENT", "Payment"),
                                                       ("DELIVERY", "Delivery"), ("ACCOUNT", "My account"),
                                                       ("STORE", "My store"), ("OTHER", "Something else")],
                                              default="OTHER", max_length=10)),
                ("status", models.CharField(choices=[("OPEN", "Waiting for Oyuki"), ("ANSWERED", "Oyuki replied"),
                                                     ("CLOSED", "Closed")],
                                            default="OPEN", max_length=10)),
                ("last_message_at", models.DateTimeField(blank=True, null=True)),
                ("order", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL,
                                            related_name="support_tickets", to="orders.order")),
                ("user", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE,
                                           related_name="support_tickets", to=settings.AUTH_USER_MODEL)),
            ],
            options={
                "ordering": ["-last_message_at", "-created_at"],
            },
        ),
        migrations.CreateModel(
            name="TicketMessage",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("from_staff", models.BooleanField(default=False)),
                ("body", models.TextField()),
                ("attachment", models.ImageField(blank=True, null=True,
                                                 upload_to=common.storage.support_attachment_path,
                                                 validators=[common.validators.validate_image_file])),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("sender", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL,
                                             related_name="support_messages", to=settings.AUTH_USER_MODEL)),
                ("ticket", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE,
                                             related_name="messages", to="support.supportticket")),
            ],
            options={
                "ordering": ["created_at"],
            },
        ),
    ]
