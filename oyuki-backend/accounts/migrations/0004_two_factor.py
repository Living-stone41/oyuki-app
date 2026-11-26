from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("accounts", "0003_address"),
    ]

    operations = [
        migrations.AddField(
            model_name="user",
            name="phone_verified",
            field=models.BooleanField(default=False),
        ),
        migrations.AddField(
            model_name="user",
            name="two_factor_method",
            field=models.CharField(choices=[("NONE", "Off"), ("EMAIL", "Code by email"),
                                            ("SMS", "Code by text message")],
                                   default="NONE", max_length=8),
        ),
    ]
