import common.storage
import common.validators
import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("marketplace", "0002_alter_productimage_image"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.AddField(
            model_name="category",
            name="image",
            field=models.ImageField(blank=True, null=True, upload_to=common.storage.category_image_path,
                                    validators=[common.validators.validate_image_file]),
        ),
        migrations.AddField(
            model_name="product",
            name="preparation_time_minutes",
            field=models.PositiveIntegerField(blank=True, null=True),
        ),
        migrations.CreateModel(
            name="StoreProfile",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("store_name", models.CharField(blank=True, max_length=100)),
                ("description", models.TextField(blank=True)),
                ("logo", models.ImageField(blank=True, null=True, upload_to=common.storage.store_logo_path,
                                           validators=[common.validators.validate_image_file])),
                ("banner", models.ImageField(blank=True, null=True, upload_to=common.storage.store_banner_path,
                                             validators=[common.validators.validate_image_file])),
                ("phone", models.CharField(blank=True, max_length=20)),
                ("address", models.TextField(blank=True)),
                ("opens_at", models.TimeField(blank=True, null=True)),
                ("closes_at", models.TimeField(blank=True, null=True)),
                ("is_open", models.BooleanField(default=True)),
                ("preparation_time_minutes", models.PositiveIntegerField(blank=True, null=True)),
                ("seller", models.OneToOneField(on_delete=django.db.models.deletion.CASCADE,
                                                related_name="store_profile", to=settings.AUTH_USER_MODEL)),
            ],
            options={
                "abstract": False,
            },
        ),
        migrations.CreateModel(
            name="PromoBanner",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("title", models.CharField(max_length=100)),
                ("subtitle", models.CharField(blank=True, max_length=200)),
                ("image", models.ImageField(blank=True, null=True, upload_to=common.storage.promo_banner_path,
                                            validators=[common.validators.validate_image_file])),
                ("link_type", models.CharField(choices=[("NONE", "No link"), ("CATEGORY", "Category"),
                                                        ("PRODUCT", "Product"), ("STORE", "Store")],
                                               default="NONE", max_length=10)),
                ("link_id", models.PositiveIntegerField(blank=True, null=True)),
                ("sort_order", models.IntegerField(default=0)),
                ("is_active", models.BooleanField(default=True)),
                ("starts_at", models.DateTimeField(blank=True, null=True)),
                ("ends_at", models.DateTimeField(blank=True, null=True)),
            ],
            options={
                "ordering": ["sort_order", "-created_at"],
            },
        ),
    ]
