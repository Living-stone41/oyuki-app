"""Fills a new database with starter data, so nothing has to be typed in admin.

    python manage.py seed_demo

Always adds (skips anything that already exists):
  * all 36 states + FCT
  * the LGAs of Lagos, FCT, Ogun, Oyo and Rivers
  * a few well-known markets in those states
  * the product categories
  * the Oyuki promo banners on the customer home screen (only while there
    are no banners at all, so banners deleted in admin don't come back as
    long as one is left; to hide one, untick "Is active" instead)

Only when DEMO_PASSWORD is set (Railway variable or .env), also adds demo
accounts that are already active, so nobody needs an email code to try the app:
  * demo_customer
  * demo_seller1 ... demo_seller4, each with a store and some products
All of them use DEMO_PASSWORD. Delete them in admin before going live.

Safe to run on every deploy: it never changes or duplicates existing data.
"""
import os
from datetime import time
from decimal import Decimal
from pathlib import Path

from django.contrib.auth import get_user_model
from django.core.files import File
from django.core.management.base import BaseCommand
from django.db import transaction

from accounts.models import AccountStatus, Role
from marketplace.models import (
    LGA, Category, Market, Product, PromoBanner, State, StoreProfile, Unit,
)

STATES = [
    "Abia", "Adamawa", "Akwa Ibom", "Anambra", "Bauchi", "Bayelsa", "Benue", "Borno",
    "Cross River", "Delta", "Ebonyi", "Edo", "Ekiti", "Enugu", "FCT", "Gombe", "Imo",
    "Jigawa", "Kaduna", "Kano", "Katsina", "Kebbi", "Kogi", "Kwara", "Lagos", "Nasarawa",
    "Niger", "Ogun", "Ondo", "Osun", "Oyo", "Plateau", "Rivers", "Sokoto", "Taraba",
    "Yobe", "Zamfara",
]

LGAS = {
    "Lagos": [
        "Agege", "Ajeromi-Ifelodun", "Alimosho", "Amuwo-Odofin", "Apapa", "Badagry", "Epe",
        "Eti-Osa", "Ibeju-Lekki", "Ifako-Ijaiye", "Ikeja", "Ikorodu", "Kosofe", "Lagos Island",
        "Lagos Mainland", "Mushin", "Ojo", "Oshodi-Isolo", "Shomolu", "Surulere",
    ],
    "FCT": ["Abaji", "Abuja Municipal", "Bwari", "Gwagwalada", "Kuje", "Kwali"],
    "Ogun": [
        "Abeokuta North", "Abeokuta South", "Ado-Odo/Ota", "Ewekoro", "Ifo", "Ijebu East",
        "Ijebu North", "Ijebu North East", "Ijebu Ode", "Ikenne", "Imeko Afon", "Ipokia",
        "Obafemi Owode", "Odeda", "Odogbolu", "Ogun Waterside", "Remo North", "Sagamu",
        "Yewa North", "Yewa South",
    ],
    "Oyo": [
        "Afijio", "Akinyele", "Atiba", "Atisbo", "Egbeda", "Ibadan North", "Ibadan North-East",
        "Ibadan North-West", "Ibadan South-East", "Ibadan South-West", "Ibarapa Central",
        "Ibarapa East", "Ibarapa North", "Ido", "Irepo", "Iseyin", "Itesiwaju", "Iwajowa",
        "Kajola", "Lagelu", "Ogbomosho North", "Ogbomosho South", "Ogo Oluwa", "Olorunsogo",
        "Oluyole", "Ona Ara", "Orelope", "Ori Ire", "Oyo East", "Oyo West", "Saki East",
        "Saki West", "Surulere",
    ],
    "Rivers": [
        "Abua/Odual", "Ahoada East", "Ahoada West", "Akuku-Toru", "Andoni", "Asari-Toru",
        "Bonny", "Degema", "Eleme", "Emohua", "Etche", "Gokana", "Ikwerre", "Khana",
        "Obio/Akpor", "Ogba/Egbema/Ndoni", "Ogu/Bolo", "Okrika", "Omuma", "Opobo/Nkoro",
        "Oyigbo", "Port Harcourt", "Tai",
    ],
}

# (state, LGA, market)
MARKETS = [
    ("Lagos", "Kosofe", "Mile 12 Market"),
    ("Lagos", "Kosofe", "Ketu Market"),
    ("Lagos", "Lagos Mainland", "Oyingbo Market"),
    ("Lagos", "Alimosho", "Ikotun Market"),
    ("Lagos", "Lagos Island", "Oke-Arin Market"),
    ("FCT", "Abuja Municipal", "Wuse Market"),
    ("FCT", "Abuja Municipal", "Garki Market"),
    ("FCT", "Bwari", "Dei-Dei Market"),
    ("Ogun", "Abeokuta South", "Kuto Market"),
    ("Ogun", "Abeokuta North", "Lafenwa Market"),
    ("Oyo", "Ibadan North", "Bodija Market"),
    ("Oyo", "Ibadan North-East", "Oje Market"),
    ("Rivers", "Port Harcourt", "Mile 1 Market"),
    ("Rivers", "Obio/Akpor", "Oil Mill Market"),
]

CATEGORIES = [
    "Grains & Cereals", "Tubers", "Vegetables", "Fruits", "Peppers & Spices",
    "Beans & Legumes", "Meat & Poultry", "Fish & Seafood", "Oils", "Dairy & Eggs",
]

BANNER_DIR = Path(__file__).resolve().parents[2] / "seed_assets" / "banners"

# (file, title, subtitle). The pictures carry their own text; title and
# subtitle are for admin and screen readers.
BANNERS = [
    ("banner_1.jpg", "Fresh & Healthy Vegetables",
     "Pure goodness, straight from the farm. Discount off your first order."),
    ("banner_2.jpg", "Bringing Goodness Home Everyday",
     "Fresh ingredients for meals that bring smiles to every table."),
    ("banner_3.jpg", "Better Choices, Easier Shopping",
     "Fresh from the farm, directly to you, all on Oyuki."),
]

# username, store name, (state, LGA, market), description, products
# product: (name, category, price, unit, quantity, prep minutes)
SELLERS = [
    ("demo_seller1", "Mama Chidi Farm Produce", ("Lagos", "Kosofe", "Mile 12 Market"),
     "Fresh tomatoes, peppers and vegetables, straight from the farm.", [
         ("Fresh tomatoes", "Vegetables", "2500", Unit.KG, 80, 20),
         ("Scotch bonnet (ata rodo)", "Peppers & Spices", "3000", Unit.KG, 40, 15),
         ("Red onions", "Vegetables", "1800", Unit.KG, 100, 10),
         ("Ugu leaves", "Vegetables", "500", Unit.PIECE, 60, 10),
     ]),
    ("demo_seller2", "Alhaji Musa Grains", ("FCT", "Abuja Municipal", "Wuse Market"),
     "Rice, beans and garri in cups, bags and half bags.", [
         ("Local rice", "Grains & Cereals", "1500", Unit.CUP, 300, 10),
         ("Honey beans (oloyin)", "Beans & Legumes", "1300", Unit.CUP, 250, 10),
         ("Yellow garri", "Grains & Cereals", "45000", Unit.BAG, 12, 30),
         ("Maize", "Grains & Cereals", "900", Unit.CUP, 200, 10),
     ]),
    ("demo_seller3", "Iya Bisi Tubers & Oils", ("Oyo", "Ibadan North", "Bodija Market"),
     "Yams, plantain and palm oil from Oyo farms.", [
         ("Yam tuber (medium)", "Tubers", "4500", Unit.PIECE, 50, 15),
         ("Unripe plantain", "Fruits", "700", Unit.PIECE, 120, 10),
         ("Palm oil", "Oils", "3500", Unit.KG, 40, 10),
         ("Sweet potatoes", "Tubers", "1200", Unit.KG, 60, 10),
     ]),
    ("demo_seller4", "Bonny Fresh Fish", ("Rivers", "Port Harcourt", "Mile 1 Market"),
     "Fresh and dried fish, prawns and chicken.", [
         ("Fresh catfish", "Fish & Seafood", "5000", Unit.KG, 30, 40),
         ("Dried fish (panla)", "Fish & Seafood", "6000", Unit.KG, 20, 15),
         ("Prawns", "Fish & Seafood", "9000", Unit.KG, 15, 30),
         ("Whole chicken", "Meat & Poultry", "8500", Unit.PIECE, 25, 45),
     ]),
]


class Command(BaseCommand):
    help = "Add states, LGAs, markets, categories and (with DEMO_PASSWORD) demo accounts."

    @transaction.atomic
    def handle(self, *args, **options):
        states = {name: State.objects.get_or_create(name=name)[0] for name in STATES}

        new_lgas = 0
        for state_name, names in LGAS.items():
            for name in names:
                new_lgas += LGA.objects.get_or_create(state=states[state_name], name=name)[1]

        markets = {}
        new_markets = 0
        for state_name, lga_name, market_name in MARKETS:
            lga, _ = LGA.objects.get_or_create(state=states[state_name], name=lga_name)
            market, created = Market.objects.get_or_create(lga=lga, name=market_name)
            markets[(state_name, lga_name, market_name)] = market
            new_markets += created

        categories = {name: Category.objects.get_or_create(name=name)[0] for name in CATEGORIES}

        self.stdout.write(
            f"seed_demo: {State.objects.count()} states, {new_lgas} new LGAs, "
            f"{new_markets} new markets, {Category.objects.count()} categories."
        )

        if PromoBanner.objects.exists():
            self.stdout.write("seed_demo: banners already exist, left as they are.")
        else:
            added = 0
            for order, (filename, title, subtitle) in enumerate(BANNERS, start=1):
                path = BANNER_DIR / filename
                if not path.exists():
                    continue
                banner = PromoBanner(title=title, subtitle=subtitle, sort_order=order)
                with path.open("rb") as f:
                    banner.image.save(filename, File(f), save=False)
                banner.save()
                added += 1
            self.stdout.write(f"seed_demo: added {added} promo banners.")

        password = os.environ.get("DEMO_PASSWORD", "")
        if not password:
            self.stdout.write("seed_demo: DEMO_PASSWORD not set, no demo accounts added.")
            return

        User = get_user_model()

        def make_user(username, role, first, last):
            if User.objects.filter(username=username).exists():
                return None
            user = User(username=username, email=f"{username}@example.com", role=role,
                        status=AccountStatus.ACTIVE, first_name=first, last_name=last)
            user.set_password(password)
            user.save()
            return user

        added = []
        if make_user("demo_customer", Role.CUSTOMER, "Demo", "Customer"):
            added.append("demo_customer")

        for username, store_name, market_key, description, products in SELLERS:
            user = make_user(username, Role.SELLER, store_name.split()[0], "Seller")
            if not user:
                continue
            added.append(username)
            StoreProfile.objects.get_or_create(seller=user, defaults={
                "store_name": store_name,
                "description": description,
                "address": f"{market_key[2]}, {market_key[1]}, {market_key[0]}",
                "opens_at": time(7, 0),
                "closes_at": time(19, 0),
                "is_open": True,
                "preparation_time_minutes": 30,
            })
            for name, category, price, unit, qty, prep in products:
                Product.objects.create(
                    seller=user, market=markets[market_key], category=categories[category],
                    name=name, description=f"{name} from {store_name}.", price=Decimal(price),
                    unit=unit, quantity_available=qty, preparation_time_minutes=prep,
                )

        if added:
            self.stdout.write(self.style.SUCCESS(f"seed_demo: added demo accounts {', '.join(added)}."))
        else:
            self.stdout.write("seed_demo: demo accounts already exist.")
