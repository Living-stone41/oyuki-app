import shutil
import tempfile

from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from common.test_utils import create_user, login, make_test_image
from marketplace.models import Category, LGA, Market, Product, State, StoreProfile, Unit
from notifications.models import Notification
from .models import DeliveryUpdate, Order, OrderItem, OrderReview, OrderStatus, ProductReview

TEMP_MEDIA = tempfile.mkdtemp()


class Fixture:
    def make_world(self):
        state = State.objects.create(name="Lagos")
        lga = LGA.objects.create(state=state, name="Ikeja")
        self.market = Market.objects.create(lga=lga, name="Computer Village")
        self.category = Category.objects.create(name="Vegetables")
        self.seller = create_user(Role.SELLER, username="b2seller", email="b2seller@example.com")
        self.customer = create_user(Role.CUSTOMER, username="b2cust", email="b2cust@example.com")
        self.rider = create_user(Role.RIDER, username="b2rider", email="b2rider@example.com")
        self.product = Product.objects.create(
            seller=self.seller, market=self.market, category=self.category,
            name="Pepper", price="500.00", unit=Unit.KG, quantity_available=20,
        )

    def make_order(self, status=OrderStatus.DELIVERED, rider=True):
        order = Order.objects.create(
            customer=self.customer, seller=self.seller, rider=self.rider if rider else None,
            status=status, delivery_address="1 Test St", subtotal="500.00", total="500.00",
        )
        OrderItem.objects.create(order=order, product=self.product, product_name="Pepper",
                                 unit_price="500.00", quantity=1, line_total="500.00")
        return order


class ClosedStoreCheckoutTests(Fixture, APITestCase):
    def setUp(self):
        self.make_world()
        login(self.client, "b2cust")
        self.client.post(reverse("cart-add"), {"product_id": self.product.id, "quantity": 1}, format="json")

    def test_cannot_checkout_from_closed_store(self):
        StoreProfile.objects.create(seller=self.seller, store_name="Shut", is_open=False)
        response = self.client.post(reverse("checkout"), {"delivery_address": "1 Test St"}, format="json")
        self.assertEqual(response.status_code, 400)
        self.assertFalse(Order.objects.exists())

    def test_open_store_checkout_works(self):
        StoreProfile.objects.create(seller=self.seller, store_name="Open", is_open=True)
        response = self.client.post(reverse("checkout"), {"delivery_address": "1 Test St"}, format="json")
        self.assertEqual(response.status_code, 201)


class ReviewTests(Fixture, APITestCase):
    def setUp(self):
        self.make_world()
        login(self.client, "b2cust")

    def review(self, order, payload):
        return self.client.post(reverse("order-review", args=[order.id]), payload, format="json")

    def test_customer_can_review_delivered_order(self):
        order = self.make_order()
        response = self.review(order, {
            "store_rating": 5, "rider_rating": 4, "comment": "Fresh!",
            "products": [{"product": self.product.id, "rating": 5}],
        })
        self.assertEqual(response.status_code, 201)
        self.assertFalse(response.json()["data"]["can_review"])
        self.assertEqual(response.json()["data"]["review"]["store_rating"], 5)
        self.assertEqual(OrderReview.objects.get(order=order).rider, self.rider)
        self.assertEqual(ProductReview.objects.filter(order=order).count(), 1)
        self.assertTrue(Notification.objects.filter(user=self.seller, title="New review").exists())

    def test_ratings_show_on_store_and_product(self):
        self.review(self.make_order(), {"store_rating": 4, "products": [{"product": self.product.id, "rating": 3}]})
        self.review(self.make_order(), {"store_rating": 5})

        store = self.client.get(reverse("store-detail", args=[self.seller.id])).json()["data"]
        self.assertEqual(store["rating"], 4.5)
        self.assertEqual(store["review_count"], 2)

        product = self.client.get(reverse("product-detail", args=[self.product.id])).json()["data"]
        self.assertEqual(product["rating"], 3.0)
        self.assertEqual(product["review_count"], 1)

        reviews = self.client.get(reverse("store-reviews", args=[self.seller.id])).json()["data"]
        self.assertEqual(reviews["count"], 2)

    def test_cannot_review_twice(self):
        order = self.make_order()
        self.review(order, {"store_rating": 5})
        self.assertEqual(self.review(order, {"store_rating": 1}).status_code, 400)

    def test_cannot_review_undelivered_order(self):
        order = self.make_order(status=OrderStatus.OUT_FOR_DELIVERY)
        self.assertEqual(self.review(order, {"store_rating": 5}).status_code, 400)

    def test_rating_must_be_1_to_5(self):
        self.assertEqual(self.review(self.make_order(), {"store_rating": 6}).status_code, 400)

    def test_product_must_be_in_order(self):
        other = Product.objects.create(seller=self.seller, market=self.market, category=self.category,
                                       name="Onion", price="100.00", unit=Unit.KG, quantity_available=5)
        response = self.review(self.make_order(), {"store_rating": 5, "products": [{"product": other.id, "rating": 4}]})
        self.assertEqual(response.status_code, 400)

    def test_no_rider_rating_without_rider(self):
        response = self.review(self.make_order(rider=False), {"store_rating": 5, "rider_rating": 5})
        self.assertEqual(response.status_code, 400)

    def test_cannot_review_someone_elses_order(self):
        order = self.make_order()
        create_user(Role.CUSTOMER, username="b2other", email="b2other@example.com")
        login(self.client, "b2other")
        self.assertEqual(self.review(order, {"store_rating": 5}).status_code, 404)


@override_settings(MEDIA_ROOT=TEMP_MEDIA)
class DeliveryUpdateTests(Fixture, APITestCase):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(TEMP_MEDIA, ignore_errors=True)

    def setUp(self):
        self.make_world()
        login(self.client, "b2rider")

    def post_update(self, order, payload, fmt="json"):
        return self.client.post(reverse("rider-delivery-updates", args=[order.id]), payload, format=fmt)

    def test_rider_can_post_note_and_customer_is_notified(self):
        order = self.make_order(status=OrderStatus.ASSIGNED)
        response = self.post_update(order, {"note": "Picked up from the store"})
        self.assertEqual(response.status_code, 201)
        self.assertEqual(DeliveryUpdate.objects.filter(order=order).count(), 1)
        self.assertTrue(Notification.objects.filter(user=self.customer, title="Delivery update").exists())

    def test_rider_can_attach_photo(self):
        order = self.make_order(status=OrderStatus.OUT_FOR_DELIVERY)
        response = self.post_update(order, {"note": "At the gate", "photo": make_test_image("p.jpg")}, "multipart")
        self.assertEqual(response.status_code, 201)
        self.assertIn("/media/", response.json()["data"]["photo"])

    def test_customer_sees_updates_on_order(self):
        order = self.make_order(status=OrderStatus.ASSIGNED)
        self.post_update(order, {"note": "On my way"})
        login(self.client, "b2cust")
        data = self.client.get(reverse("my-order-detail", args=[order.id])).json()["data"]
        self.assertEqual(data["delivery_updates"][0]["note"], "On my way")

    def test_no_updates_after_delivery(self):
        order = self.make_order(status=OrderStatus.DELIVERED)
        self.assertEqual(self.post_update(order, {"note": "late"}).status_code, 400)

    def test_other_rider_cannot_post(self):
        order = self.make_order(status=OrderStatus.ASSIGNED)
        create_user(Role.RIDER, username="b2rider2", email="b2rider2@example.com")
        login(self.client, "b2rider2")
        self.assertEqual(self.post_update(order, {"note": "hi"}).status_code, 404)


class RiderLocationTests(Fixture, APITestCase):
    def setUp(self):
        self.make_world()
        login(self.client, "b2rider")

    def send(self, order, lat="6.601838", lng="3.351486"):
        return self.client.post(reverse("rider-location", args=[order.id]),
                                {"latitude": lat, "longitude": lng}, format="json")

    def test_location_shared_while_out_for_delivery(self):
        order = self.make_order(status=OrderStatus.OUT_FOR_DELIVERY)
        self.assertEqual(self.send(order).status_code, 200)
        login(self.client, "b2cust")
        data = self.client.get(reverse("my-order-detail", args=[order.id])).json()["data"]
        self.assertAlmostEqual(data["rider_location"]["latitude"], 6.601838)

    def test_location_hidden_once_delivered(self):
        order = self.make_order(status=OrderStatus.OUT_FOR_DELIVERY)
        self.send(order)
        order.status = OrderStatus.DELIVERED
        order.save(update_fields=["status"])
        login(self.client, "b2cust")
        data = self.client.get(reverse("my-order-detail", args=[order.id])).json()["data"]
        self.assertIsNone(data["rider_location"])

    def test_location_rejected_before_pickup(self):
        order = self.make_order(status=OrderStatus.ASSIGNED)
        self.assertEqual(self.send(order).status_code, 400)

    def test_bad_coordinates_rejected(self):
        order = self.make_order(status=OrderStatus.OUT_FOR_DELIVERY)
        self.assertEqual(self.send(order, lat="123.0").status_code, 400)
