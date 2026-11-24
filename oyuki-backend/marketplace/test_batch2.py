import shutil
import tempfile
from datetime import timedelta

from django.test import override_settings
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APITestCase

from accounts.models import Role
from common.test_utils import create_user, login, make_test_image
from .models import Category, LGA, Market, Product, PromoBanner, State, StoreProfile, Unit

TEMP_MEDIA = tempfile.mkdtemp()


def make_location():
    state = State.objects.create(name="Lagos")
    lga = LGA.objects.create(state=state, name="Ikeja")
    market = Market.objects.create(lga=lga, name="Computer Village")
    category = Category.objects.create(name="Vegetables")
    return market, category


@override_settings(MEDIA_ROOT=TEMP_MEDIA)
class MyStoreTests(APITestCase):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(TEMP_MEDIA, ignore_errors=True)

    def setUp(self):
        self.seller = create_user(Role.SELLER, username="storeseller", email="storeseller@example.com")
        login(self.client, "storeseller")

    def test_store_is_created_on_first_get(self):
        response = self.client.get(reverse("my-store"))
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.json()["data"]["is_open"])
        self.assertTrue(StoreProfile.objects.filter(seller=self.seller).exists())

    def test_seller_can_update_store_details(self):
        response = self.client.patch(reverse("my-store"), {
            "store_name": "Mama Nkechi Foods", "description": "Fresh soup ingredients",
            "opens_at": "08:00", "closes_at": "22:00", "preparation_time_minutes": 20,
            "is_open": False,
        }, format="json")
        self.assertEqual(response.status_code, 200)
        store = StoreProfile.objects.get(seller=self.seller)
        self.assertEqual(store.store_name, "Mama Nkechi Foods")
        self.assertFalse(store.is_open)
        self.assertEqual(store.preparation_time_minutes, 20)

    def test_opening_hours_need_both_times(self):
        response = self.client.patch(reverse("my-store"), {"opens_at": "08:00"}, format="json")
        self.assertEqual(response.status_code, 400)

    def test_seller_can_upload_logo(self):
        response = self.client.patch(reverse("my-store"), {"logo": make_test_image("logo.jpg")},
                                     format="multipart")
        self.assertEqual(response.status_code, 200)
        self.assertIn("/media/", response.json()["data"]["logo"])

    def test_customer_cannot_use_my_store(self):
        create_user(Role.CUSTOMER, username="nostorecust", email="nostorecust@example.com")
        login(self.client, "nostorecust")
        self.assertEqual(self.client.get(reverse("my-store")).status_code, 403)


class PublicStoreTests(APITestCase):
    def setUp(self):
        self.market, self.category = make_location()
        self.seller = create_user(Role.SELLER, username="pubseller", email="pubseller@example.com",
                                  phone="08011112222")
        StoreProfile.objects.create(seller=self.seller, store_name="Pub Store", phone="08011112222",
                                    address="Secret address")
        Product.objects.create(seller=self.seller, market=self.market, category=self.category,
                               name="Yam", price="2000.00", unit=Unit.PIECE, quantity_available=5)

    def test_anyone_can_view_a_store(self):
        response = self.client.get(reverse("store-detail", args=[self.seller.id]))
        self.assertEqual(response.status_code, 200)
        data = response.json()["data"]
        self.assertEqual(data["store_name"], "Pub Store")
        self.assertEqual(data["product_count"], 1)
        self.assertIsNone(data["rating"])
        self.assertNotIn("phone", data)
        self.assertNotIn("address", data)

    def test_seller_without_profile_still_has_a_store_page(self):
        other = create_user(Role.SELLER, username="bareseller", email="bareseller@example.com")
        response = self.client.get(reverse("store-detail", args=[other.id]))
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["data"]["store_name"], "bareseller")

    def test_non_seller_id_is_404(self):
        customer = create_user(Role.CUSTOMER, username="notastore", email="notastore@example.com")
        self.assertEqual(self.client.get(reverse("store-detail", args=[customer.id])).status_code, 404)

    def test_products_show_store_name_and_open_state(self):
        response = self.client.get(reverse("product-list"))
        row = response.json()["data"]["results"][0]
        self.assertEqual(row["store_name"], "Pub Store")
        self.assertTrue(row["store_is_open"])
        self.assertEqual(row["review_count"], 0)

    def test_store_reviews_list_is_public(self):
        response = self.client.get(reverse("store-reviews", args=[self.seller.id]))
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["data"]["count"], 0)


class ProductPrepTimeTests(APITestCase):
    def setUp(self):
        self.market, self.category = make_location()
        create_user(Role.SELLER, username="prepseller", email="prepseller@example.com")
        login(self.client, "prepseller")

    def test_seller_can_set_preparation_time(self):
        response = self.client.post(reverse("my-product-list-create"), {
            "name": "Egusi", "price": "3000.00", "unit": Unit.CUP, "quantity_available": 4,
            "category": self.category.id, "market": self.market.id, "preparation_time_minutes": 15,
        }, format="json")
        self.assertEqual(response.status_code, 201)
        self.assertEqual(Product.objects.get(name="Egusi").preparation_time_minutes, 15)


class PromoBannerTests(APITestCase):
    def test_only_live_banners_are_listed_in_order(self):
        now = timezone.now()
        PromoBanner.objects.create(title="Second", sort_order=2)
        PromoBanner.objects.create(title="First", sort_order=1)
        PromoBanner.objects.create(title="Off", is_active=False)
        PromoBanner.objects.create(title="Expired", ends_at=now - timedelta(days=1))
        PromoBanner.objects.create(title="Future", starts_at=now + timedelta(days=1))

        response = self.client.get(reverse("promo-banners"))
        self.assertEqual(response.status_code, 200)
        titles = [b["title"] for b in response.json()["data"]]
        self.assertEqual(titles, ["First", "Second"])


class CategoryImageTests(APITestCase):
    def test_categories_include_image_field(self):
        Category.objects.create(name="Fruits")
        response = self.client.get(reverse("category-list"))
        rows = response.json()["data"]["results"]
        self.assertIn("image", rows[0])
        self.assertIsNone(rows[0]["image"])
