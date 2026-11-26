import uuid
import os


def safe_upload_path(filename, subfolder):
    ext = os.path.splitext(filename)[1].lower()
    return f"{subfolder}/{uuid.uuid4().hex}{ext}"


def product_image_path(instance, filename):
    return safe_upload_path(filename, "products")


def payment_proof_path(instance, filename):
    return safe_upload_path(filename, "payment_proofs")

def store_logo_path(instance, filename):
    return safe_upload_path(filename, "stores/logos")


def store_banner_path(instance, filename):
    return safe_upload_path(filename, "stores/banners")


def category_image_path(instance, filename):
    return safe_upload_path(filename, "categories")


def promo_banner_path(instance, filename):
    return safe_upload_path(filename, "promo_banners")


def delivery_photo_path(instance, filename):
    return safe_upload_path(filename, "delivery_updates")


def support_attachment_path(instance, filename):
    return safe_upload_path(filename, "support")
