from django.conf import settings
from django.core.mail import send_mail
from django.core.management.base import BaseCommand, CommandError


class Command(BaseCommand):
    help = "Sends a test email to check the email settings in .env."

    def add_arguments(self, parser):
        parser.add_argument("to", help="Address to send the test email to")

    def handle(self, *args, **options):
        to = options["to"]
        self.stdout.write(f"Backend: {settings.EMAIL_BACKEND}")
        self.stdout.write(f"Server:  {settings.EMAIL_HOST}:{settings.EMAIL_PORT} as {settings.EMAIL_HOST_USER or '(nobody)'}")
        if "console" in settings.EMAIL_BACKEND:
            self.stdout.write(self.style.WARNING(
                "Emails are only printed here. Set BREVO_API_KEY (on Railway) or EMAIL_HOST_USER and "
                "EMAIL_HOST_PASSWORD (Gmail, on your laptop), and remove any EMAIL_BACKEND line."))
        try:
            send_mail("Oyuki test email", "If you can read this, Oyuki can send email.",
                      settings.DEFAULT_FROM_EMAIL, [to], fail_silently=False,
                      html_message="<p>If you can read this, Oyuki can send email.</p>")
        except Exception as e:  # show the real reason (wrong password, blocked port...)
            raise CommandError(f"Sending failed: {e}") from e
        self.stdout.write(self.style.SUCCESS(f"Sent to {to}. Check the inbox (and spam)."))
