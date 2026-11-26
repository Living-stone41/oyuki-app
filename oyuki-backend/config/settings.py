import importlib.util
import sys
from datetime import timedelta
from pathlib import Path

from decouple import Csv, config as env

TESTING = "test" in sys.argv

BASE_DIR = Path(__file__).resolve().parent.parent

SECRET_KEY = env("SECRET_KEY")
DEBUG = env("DEBUG", default=False, cast=bool)
SECURE_SSL_REDIRECT = not DEBUG
SESSION_COOKIE_SECURE = not DEBUG
CSRF_COOKIE_SECURE = not DEBUG
SECURE_HSTS_SECONDS = 0 if DEBUG else 31536000
SECURE_HSTS_INCLUDE_SUBDOMAINS = not DEBUG
SECURE_HSTS_PRELOAD = not DEBUG
SECURE_CONTENT_TYPE_NOSNIFF = True
ALLOWED_HOSTS = env("ALLOWED_HOSTS", default="127.0.0.1,localhost", cast=Csv())

# Railway sets RAILWAY_PUBLIC_DOMAIN (e.g. oyuki-backend-production.up.railway.app).
RAILWAY_PUBLIC_DOMAIN = env("RAILWAY_PUBLIC_DOMAIN", default="")
if RAILWAY_PUBLIC_DOMAIN and RAILWAY_PUBLIC_DOMAIN not in ALLOWED_HOSTS:
    ALLOWED_HOSTS.append(RAILWAY_PUBLIC_DOMAIN)
CSRF_TRUSTED_ORIGINS = env("CSRF_TRUSTED_ORIGINS", default="", cast=Csv())
if RAILWAY_PUBLIC_DOMAIN:
    CSRF_TRUSTED_ORIGINS.append(f"https://{RAILWAY_PUBLIC_DOMAIN}")

# Railway (and most hosts) handle HTTPS in front of Django and pass the
# original scheme in this header. Without it, the HTTPS redirect loops forever.
SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")

# whitenoise serves the admin site's CSS/JS in production. Optional locally.
HAS_WHITENOISE = importlib.util.find_spec("whitenoise") is not None

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",

    "rest_framework",
    "rest_framework_simplejwt",
    "corsheaders",
    "drf_spectacular",

    "accounts",
    "marketplace",
    "cart",
    "orders",
    "payments",
    "notifications",
    "support",
    "common",

    "django_filters",
    "rest_framework_simplejwt.token_blacklist",
]

AUTH_USER_MODEL = "accounts.User"

MIDDLEWARE = [
    "corsheaders.middleware.CorsMiddleware",
    "django.middleware.security.SecurityMiddleware",
    *(["whitenoise.middleware.WhiteNoiseMiddleware"] if HAS_WHITENOISE else []),
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]

WSGI_APPLICATION = "config.wsgi.application"

# Railway's Postgres (or any database) gives a DATABASE_URL such as
# postgresql://user:pass@host:5432/railway. Without it: local SQLite file.
DATABASE_URL = env("DATABASE_URL", default="")
if DATABASE_URL:
    import dj_database_url

    DATABASES = {"default": dj_database_url.parse(DATABASE_URL, conn_max_age=600, conn_health_checks=True)}
else:
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.sqlite3",
            "NAME": BASE_DIR / "db.sqlite3",
        }
    }

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator"},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "en-us"
TIME_ZONE = "Africa/Lagos"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"  # filled by `collectstatic` on deploy
STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {
        "BACKEND": "whitenoise.storage.CompressedStaticFilesStorage" if HAS_WHITENOISE
        else "django.contrib.staticfiles.storage.StaticFilesStorage",
    },
}

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": (
        "rest_framework_simplejwt.authentication.JWTAuthentication",
    ),
    "DEFAULT_PERMISSION_CLASSES": (
        "rest_framework.permissions.IsAuthenticated",
    ),
        "DEFAULT_THROTTLE_CLASSES": [
        "rest_framework.throttling.AnonRateThrottle",
        "rest_framework.throttling.UserRateThrottle",
    ],
     "DEFAULT_THROTTLE_RATES": {
        "anon": "60/minute",
        "user": "120/minute",
        "login": "1000/minute" if TESTING else "10/minute",
        "otp": "1000/minute" if TESTING else "5/minute",
    },
    "DEFAULT_RENDERER_CLASSES": ["common.renderers.EnvelopeJSONRenderer"],
    "DEFAULT_SCHEMA_CLASS": "drf_spectacular.openapi.AutoSchema",
    "DEFAULT_PAGINATION_CLASS": "common.pagination.StandardResultsSetPagination",
    "EXCEPTION_HANDLER": "common.exceptions.custom_exception_handler",
}

SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=15),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=7),
    "ROTATE_REFRESH_TOKENS": True,
}

SPECTACULAR_SETTINGS = {
    "TITLE": "Oyuki API",
    "DESCRIPTION": "Backend API for the Oyuki marketplace mobile app. All endpoints are versioned under /api/v1/.",
    "VERSION": "v1",
}
CORS_ALLOWED_ORIGINS = env("CORS_ALLOWED_ORIGINS", default="", cast=Csv())

# Email (sign-up codes, password resets, login codes). Without EMAIL_HOST_USER
# the emails are printed in the server console. With Gmail, set in .env:
#   EMAIL_HOST_USER=you@gmail.com
#   EMAIL_HOST_PASSWORD=the 16-letter app password (not your normal password)
# and test it with: python manage.py send_test_email you@gmail.com
EMAIL_HOST = env("EMAIL_HOST", default="smtp.gmail.com")
EMAIL_PORT = env("EMAIL_PORT", default=587, cast=int)
EMAIL_USE_TLS = env("EMAIL_USE_TLS", default=True, cast=bool)
EMAIL_HOST_USER = env("EMAIL_HOST_USER", default="")
EMAIL_HOST_PASSWORD = env("EMAIL_HOST_PASSWORD", default="")
EMAIL_TIMEOUT = 20
# Railway's Hobby plan blocks SMTP, so on Railway use an email service's web API.
# Resend (what Oyuki uses):
#   RESEND_API_KEY=re_...   DEFAULT_FROM_EMAIL=Oyuki <no-reply@a-domain-verified-in-resend>
# Brevo also works: BREVO_API_KEY=xkeysib-...
RESEND_API_KEY = env("RESEND_API_KEY", default="")
BREVO_API_KEY = env("BREVO_API_KEY", default="")
if RESEND_API_KEY:
    _default_backend = "anymail.backends.resend.EmailBackend"
    ANYMAIL = {"RESEND_API_KEY": RESEND_API_KEY}
elif BREVO_API_KEY:
    _default_backend = "anymail.backends.brevo.EmailBackend"
    ANYMAIL = {"BREVO_API_KEY": BREVO_API_KEY}
elif EMAIL_HOST_USER:
    _default_backend = "django.core.mail.backends.smtp.EmailBackend"
else:
    _default_backend = "django.core.mail.backends.console.EmailBackend"
EMAIL_BACKEND = env("EMAIL_BACKEND", default=_default_backend)
DEFAULT_FROM_EMAIL = env(
    "DEFAULT_FROM_EMAIL",
    default=f"Oyuki <{EMAIL_HOST_USER}>" if EMAIL_HOST_USER else "no-reply@oyuki.local",
)
MEDIA_URL = "media/"
# Uploaded pictures. On Railway, point this at a volume (e.g. /data/media),
# otherwise every redeploy deletes them.
MEDIA_ROOT = Path(env("MEDIA_ROOT", default=str(BASE_DIR / "media")))
# Let Django itself serve uploaded pictures when DEBUG is off. Fine for a
# small launch; move to Cloudinary/S3 when traffic grows.
SERVE_MEDIA = env("SERVE_MEDIA", default=True, cast=bool)

# Bank account shown to customers paying by bank transfer
# (payments/bank-details/). Set these in .env.
OYUKI_BANK_NAME = env("OYUKI_BANK_NAME", default="")
OYUKI_BANK_ACCOUNT_NAME = env("OYUKI_BANK_ACCOUNT_NAME", default="")
OYUKI_BANK_ACCOUNT_NUMBER = env("OYUKI_BANK_ACCOUNT_NUMBER", default="")

# Text messages (login codes, phone verification) via Termii. Without
# TERMII_API_KEY the texts are printed in the server console instead.
# TERMII_BASE_URL is shown on your Termii dashboard.
TERMII_API_KEY = env("TERMII_API_KEY", default="")
TERMII_SENDER_ID = env("TERMII_SENDER_ID", default="Oyuki")
TERMII_BASE_URL = env("TERMII_BASE_URL", default="https://api.ng.termii.com")
TERMII_CHANNEL = env("TERMII_CHANNEL", default="dnd")


# Errors go to the console, which is what Railway's Logs tab shows.
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "handlers": {"console": {"class": "logging.StreamHandler"}},
    "root": {"handlers": ["console"], "level": "WARNING"},
}
