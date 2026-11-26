"""Creates the first admin account from environment variables, once.

Set on Railway: DJANGO_SUPERUSER_USERNAME, DJANGO_SUPERUSER_EMAIL and
DJANGO_SUPERUSER_PASSWORD. Runs on every deploy (see railway.json) and does
nothing if the variables are missing or the user already exists. You can
delete the password variable after the first deploy.
"""
import os

from django.contrib.auth import get_user_model
from django.core.management.base import BaseCommand

from accounts.models import AccountStatus, Role


class Command(BaseCommand):
    help = "Create the admin account from DJANGO_SUPERUSER_* variables if it doesn't exist."

    def handle(self, *args, **options):
        username = os.environ.get("DJANGO_SUPERUSER_USERNAME", "").strip()
        email = os.environ.get("DJANGO_SUPERUSER_EMAIL", "").strip()
        password = os.environ.get("DJANGO_SUPERUSER_PASSWORD", "")
        if not (username and password):
            self.stdout.write("ensure_admin: no DJANGO_SUPERUSER_* variables, skipping.")
            return

        User = get_user_model()
        if User.objects.filter(username=username).exists():
            self.stdout.write(f"ensure_admin: {username} already exists.")
            return

        user = User.objects.create_superuser(username=username, email=email, password=password)
        user.role = Role.ADMIN
        user.status = AccountStatus.ACTIVE
        user.save(update_fields=["role", "status"])
        self.stdout.write(self.style.SUCCESS(f"ensure_admin: created admin {username}."))
