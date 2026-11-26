"""The Oyuki Assistant: the in-app chat customers use to get help.

PLACEHOLDER BRAIN. For now it matches keywords against a few ready-made
answers. To finish it later, replace `get_reply()`:
  - with an AI model (send `message` + `history`, return its answer), or
  - with a live-chat service that routes the customer to an agent.
The app only depends on the shape of `BotReply`, so nothing in the app
has to change when the brain does.

When the assistant can't help, the customer taps "Talk to a person" and the
conversation becomes a support ticket (see ChatHandoffView).
"""
import re
from dataclasses import dataclass, field

# Quick replies shown under the greeting and after unknown questions.
DEFAULT_SUGGESTIONS = [
    "Track my order",
    "How do I pay?",
    "Delivery time",
    "Cancel an order",
    "Talk to a person",
]

GREETING = (
    "Hi! I'm the Oyuki Assistant. I can help with orders, payments and your account. "
    "What do you need help with?"
)

FALLBACK = (
    "Sorry, I'm still learning and don't have an answer for that yet. "
    "Tap \"Talk to a person\" and our support team will reply in the app."
)


@dataclass
class BotReply:
    text: str
    suggestions: list = field(default_factory=list)
    # True when the customer should be offered a human (support ticket).
    offer_handoff: bool = False


@dataclass
class _Rule:
    keywords: tuple
    answer: str
    suggestions: tuple = ()


RULES = [
    _Rule(("human", "person", "agent", "someone", "customer service", "talk to"),
          "Sure. Tap \"Talk to a person\" below and our support team will pick this up. "
          "You'll get a notification when they reply.",
          ()),
    _Rule(("track", "where is my order", "status", "on the way", "rider"),
          "Open Orders and tap your order. The timeline shows each step, and once a rider picks "
          "it up, the Live Tracking tab shows where they are. Notes and photos from the rider "
          "appear there too.",
          ("Delivery time", "Talk to a person")),
    _Rule(("not confirmed", "isn't confirmed", "confirm", "pending payment"),
          "Payments are checked by the Oyuki team, usually within a few hours. If it's been longer, "
          "make sure you uploaded the receipt and used the right reference, or talk to a person.",
          ("Talk to a person",)),
    _Rule(("pay", "payment", "transfer", "bank", "receipt", "card", "wallet"),
          "Orders are paid by bank transfer for now. Open the order, tap \"I'm ready to pay\", "
          "transfer the exact amount using the reference shown, then upload a photo of your "
          "receipt. We confirm it and the order status changes to Paid. Card and wallet payments "
          "are coming soon.",
          ("My payment isn't confirmed", "Talk to a person")),
    _Rule(("delivery time", "how long", "when will", "arrive", "late", "delay"),
          "Delivery time depends on the store's preparation time (shown on its page) and the "
          "distance. You'll be notified when the rider picks up your order and when it's delivered.",
          ("Track my order", "Talk to a person")),
    _Rule(("cancel",),
          "A store can decline an order before accepting it. If you need to cancel an order that "
          "was already accepted or paid for, talk to a person and we'll sort it out.",
          ("Talk to a person",)),
    _Rule(("refund", "money back"),
          "Refunds are handled by our support team. Tap \"Talk to a person\" and tell us the order "
          "number and what went wrong.",
          ("Talk to a person",)),
    _Rule(("closed", "can't order", "cannot order", "store is closed"),
          "When a store is closed you can browse but not order. Its page shows its opening hours. "
          "Try again when it opens, or choose the same item from another store.",
          ()),
    _Rule(("password", "log in", "login", "sign in", "code", "otp", "two-step", "2fa"),
          "To change your password, open Profile, then Change password. If you forgot it, tap "
          "\"Forgot password?\" on the login screen. Codes are sent by email and expire after "
          "10 minutes; check your spam folder if you can't find one.",
          ("Talk to a person",)),
    _Rule(("sell", "seller", "farmer", "store"),
          "To sell on Oyuki, sign up with \"Want to sell on Oyuki? Join here\". After verifying "
          "your email, add your items from the Menu tab and set up your Store Profile in Settings.",
          ()),
    _Rule(("fresh", "quality", "damaged", "missing", "wrong item", "bad"),
          "Sorry about that. Please talk to a person and include the order number and a photo, "
          "and we'll help put it right.",
          ("Talk to a person",)),
    _Rule(("hello", "hi", "hey", "good morning", "good afternoon", "good evening"),
          GREETING,
          tuple(DEFAULT_SUGGESTIONS)),
    _Rule(("thank", "thanks"),
          "You're welcome! Anything else I can help with?",
          ()),
]


def _matches(text: str, keyword: str) -> bool:
    # Whole words for short keywords ("hi" shouldn't match "this").
    if len(keyword) <= 3:
        return re.search(rf"\b{re.escape(keyword)}\b", text) is not None
    return keyword in text


def get_reply(message: str, history=None, user=None) -> BotReply:
    """Answers one customer message. `history` is the earlier messages as
    [{"from": "user"|"bot", "text": ...}], unused by this simple version."""
    text = (message or "").lower().strip()
    if not text:
        return BotReply(GREETING, list(DEFAULT_SUGGESTIONS))

    for rule in RULES:
        if any(_matches(text, k) for k in rule.keywords):
            wants_human = rule is RULES[0]
            return BotReply(rule.answer, list(rule.suggestions), offer_handoff=wants_human or
                            "Talk to a person" in rule.suggestions)

    return BotReply(FALLBACK, list(DEFAULT_SUGGESTIONS), offer_handoff=True)
