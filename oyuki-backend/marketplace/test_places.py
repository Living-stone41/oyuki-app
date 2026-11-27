from django.contrib.auth import get_user_model
from rest_framework.test import APITestCase

from .models import LGA, Market, State


class PlacePickerTests(APITestCase):
    """The seller's market picker only shows states/LGAs that have markets."""

    def setUp(self):
        lagos = State.objects.create(name="Lagos")
        State.objects.create(name="Kano")  # no markets
        self.kosofe = LGA.objects.create(state=lagos, name="Kosofe")
        LGA.objects.create(state=lagos, name="Ikeja")  # no markets
        Market.objects.create(lga=self.kosofe, name="Mile 12 Market")
        self.lagos = lagos

    def names(self, url):
        data = self.client.get(url).json()["data"]
        return [p["name"] for p in data["results"]]

    def test_all_states_by_default(self):
        self.assertEqual(self.names("/api/v1/marketplace/states/"), ["Kano", "Lagos"])

    def test_states_with_markets(self):
        self.assertEqual(self.names("/api/v1/marketplace/states/?with_markets=1"), ["Lagos"])

    def test_market_counts(self):
        data = self.client.get("/api/v1/marketplace/states/").json()["data"]["results"]
        self.assertEqual({p["name"]: p["market_count"] for p in data}, {"Kano": 0, "Lagos": 1})
        url = f"/api/v1/marketplace/lgas/?state={self.lagos.id}"
        data = self.client.get(url).json()["data"]["results"]
        self.assertEqual({p["name"]: p["market_count"] for p in data}, {"Ikeja": 0, "Kosofe": 1})

    def test_lgas_with_markets(self):
        url = f"/api/v1/marketplace/lgas/?state={self.lagos.id}"
        self.assertEqual(self.names(url), ["Ikeja", "Kosofe"])
        self.assertEqual(self.names(url + "&with_markets=1"), ["Kosofe"])
