# Oyuki Backend — Handoff Guide

## Base URL
Local dev: `http://127.0.0.1:8000/api/v1/`
Interactive docs: `http://127.0.0.1:8000/api/docs/`
Raw OpenAPI schema: `docs/openapi-schema.yaml`
Postman collection: `docs/Oyuki-API.postman_collection.json`

## Auth flow
1. `POST /accounts/register/` — creates a PENDING user, sends an OTP to their email (console backend in dev; real SMTP not yet configured).
2. `POST /accounts/verify-otp/` — activates the account, returns `access` + `refresh` tokens.
3. `POST /accounts/login/` — returns the same token pair for an already-active account.
4. Every protected request needs: `Authorization: Bearer <access_token>`.
5. Access tokens expire after 15 minutes; `POST /accounts/refresh/` with `{"refresh": "..."}` returns a new pair (refresh tokens rotate).
6. `POST /accounts/logout/` — blacklists the refresh token server-side. Call this on logout in the app, not just a local token wipe.

## Response envelope
Every response (success or error) is JSON-wrapped the same way, regardless of endpoint:
```json
{ "status": "success", "message": "...", "data": { } }
```
or on failure:
```json
{ "status": "error", "message": "...", "data": null }
```
Validation errors from DRF serializers appear inside `data` with field names as keys.

## Pagination
Any list endpoint accepts `?page=` and `?page_size=` (max 100). Paginated responses nest results as:
```json
{ "status": "success", "message": "...", "data": { "count": 1, "next": null, "previous": null, "results": [ ] } }
```

## Role → endpoint access matrix

| Endpoint group | CUSTOMER | SELLER | ADMIN | ACCOUNT_OFFICER | LOGISTICS_ADMIN | RIDER |
|---|---|---|---|---|---|---|
| Auth (register/login/OTP/reset) | Public | Public | — (created in Django admin) | — (admin) | — (admin) | Public |
| `/accounts/me/` (GET, PATCH), `/change-password/`, `/delete-account/`, `/addresses/*` | Own only | Own only | Own only | Own only | Own only | Own only |
| `/payments/bank-details/` | Yes | Yes | Yes | Yes | Yes | Yes |
| `/marketplace/products/`, `/categories/`, `/states/`, `/lgas/`, `/markets/` (read) | Public | Public | Public | Public | Public | Public |
| `/marketplace/stores/<seller_id>/`, `/stores/<seller_id>/reviews/`, `/banners/` (read) | Public | Public | Public | Public | Public | Public |
| `/marketplace/my-products/*`, `/marketplace/my-store/` | — | Own only | — | — | — | — |
| `/marketplace/wishlist/*` | Own only | — | — | — | — | — |
| `/cart/*` | Own only | Own only | — | — | — | — |
| `/orders/checkout/`, `/orders/my-orders/*` (incl. `/review/`) | Own only | — | — | — | — | — |
| `/orders/seller-orders/*` | — | Own only | — | — | — | — |
| `/orders/admin-orders/*`, `/assign-rider/` | — | — | Yes | — | Yes | — |
| `/orders/rider-orders/*` (incl. `/updates/`, `/location/`) | — | — | — | — | — | Own only |
| `/payments/initiate/`, `/my-payments/`, `/upload-proof/` | Own only | — | — | — | — | — |
| `/payments/admin-payments/*`, `/review/` | — | — | Yes | Yes | — | — |
| `/notifications/*`, `/devices/*` | Own only | Own only | Own only | Own only | Own only | Own only |
| `/accounts/phone/*`, `/accounts/two-factor/` | Own only | Own only | Own only | Own only | Own only | Own only |
| `/support/tickets/*` | Own only | Own only | Own only | Own only | Own only | Own only |
| `/support/staff/tickets/*` | — | — | Yes | Yes | Yes | — |
| `/accounts/admin-ping/` | — | — | Yes | — | — | — |

**MARKET_AGENT, MARKET_SUPERVISOR, and MARKETER** exist as valid roles (auth accepts them; accounts are created in Django admin, and `accounts/permissions.py` already has `IsMarketAgent`, `IsMarketSupervisor`, `IsMarketer` ready to use) but **no dedicated endpoints exist for them yet** — this was out of scope for the phases built so far. Flag this explicitly to whoever picks this up next.

## Account endpoints added in "Batch 1"
- Public sign-up only accepts `CUSTOMER`, `SELLER`, `RIDER`. Staff accounts are created in Django admin (`/admin/` → Users). Register also takes an optional `full_name`, and rejects an email already in use.
- `POST /accounts/resend-otp/` `{user_id}` — new sign-up code for a PENDING account (30-second wait between codes; returns 429 with `retry_after` if too soon).
- `GET/PATCH /accounts/me/` — profile now includes `full_name`; PATCH accepts `full_name`, `email`, `phone`.
- `POST /accounts/change-password/` `{old_password, new_password}`.
- `POST /accounts/delete-account/` `{password}` — anonymises and disables the user (orders keep their history), hides their products and revokes their tokens.
- `/accounts/addresses/` (GET, POST) and `/accounts/addresses/<id>/` (GET, PATCH, DELETE), plus `POST /accounts/addresses/<id>/set-default/`. The first address is the default; only one default per user.
- Orders now include `customer_phone` and `rider_phone`.
- `GET /payments/bank-details/` — reads `OYUKI_BANK_NAME`, `OYUKI_BANK_ACCOUNT_NAME`, `OYUKI_BANK_ACCOUNT_NUMBER` from `.env` (503 until they are set).

## Store, reviews and delivery endpoints added in "Batch 2"
- **Store profile.** `GET/PATCH /marketplace/my-store/` (seller). Fields: `store_name`, `description`, `logo`, `banner`, `phone`, `address`, `opens_at`, `closes_at` (`"HH:MM"`, set both or neither), `is_open` (the "Store status" switch), `preparation_time_minutes`. Send pictures as multipart. The store is created the first time the seller opens it.
- `GET /marketplace/stores/<seller_id>/` (public): name, description, logo, banner, hours, open state, prep time, `rating`, `review_count`, `product_count`. Phone and address are not shown publicly. A seller who never set up a store still gets a page (name = username, open).
- **Closed stores can't take orders.** Checkout returns 400 if any cart item is from a store with `is_open = false`.
- Products now include `preparation_time_minutes` (sellers can set it), `store_name`, `store_is_open`, `rating`, `review_count`. Categories include `image` (upload in Django admin).
- **Reviews.** `POST /orders/my-orders/<id>/review/` `{store_rating 1-5, rider_rating? 1-5, comment?, products?: [{product, rating, comment?}]}`, once per order and only after DELIVERED. Orders now include `review` and `can_review`. `GET /marketplace/stores/<seller_id>/reviews/` lists store reviews (paginated, shows "First L." only). The seller gets a notification.
- **Rider package updates.** `POST /orders/rider-orders/<id>/updates/` `{note, photo?}` (multipart for photos) while ASSIGNED or OUT_FOR_DELIVERY; `GET` lists them. The customer is notified, and orders include `delivery_updates`.
- **Live location.** `POST /orders/rider-orders/<id>/location/` `{latitude, longitude}` while OUT_FOR_DELIVERY (the app should send it every 15–30 seconds). Orders include `rider_location` `{latitude, longitude, updated_at}` only while OUT_FOR_DELIVERY, otherwise `null`. The customer app polls the order; there is no websocket yet.
- **Promo banners.** `GET /marketplace/banners/` (public, not paginated). Manage them in Django admin → Promo banners: title, subtitle, image, optional link (`CATEGORY` / `PRODUCT` / `STORE` + id), order, active flag, optional start/end dates.

## Support tickets and two-step login added in "Batch 3"
- **Support tickets** (`support` app). `GET/POST /support/tickets/` `{subject, category, order?, message, attachment?}` (multipart for a photo; `order` must be one the user is on). `GET /support/tickets/<id>/` returns the messages. `POST /support/tickets/<id>/messages/` `{body, attachment?}` (reopens a closed ticket). `POST /support/tickets/<id>/close/`.
  Categories: ORDER, PAYMENT, DELIVERY, ACCOUNT, STORE, OTHER. Statuses: OPEN (waiting for Oyuki), ANSWERED, CLOSED.
- **Staff answer** in Django admin → Support tickets (type in the empty message row and save), or through `/support/staff/tickets/` (list, `?status=`), `<id>/`, `<id>/messages/`, `<id>/status/`, for ADMIN, ACCOUNT_OFFICER, LOGISTICS_ADMIN or `is_staff`. The user is notified of every staff reply, and ADMIN users of every new ticket.
- **Oyuki Assistant (chat), placeholder.** `POST /support/chat/` `{message, history: [{from: "user"|"bot", text}]}` returns `{reply, suggestions, offer_handoff}`. The answers come from keyword rules in `support/chatbot.py`; replace `get_reply()` there with an AI model or a live-chat service later, and the app needs no change. `POST /support/chat/handoff/` `{history, order?}` turns the chat into a support ticket (transcript as the first message) so staff take over.
- **Two-step login.** `POST /accounts/two-factor/` `{method: NONE|EMAIL|SMS, password}`. SMS needs a verified phone: `POST /accounts/phone/send-code/`, then `POST /accounts/phone/verify/` `{code}`. Changing the phone number un-verifies it, and SMS falls back to EMAIL.
  With it on, `POST /accounts/login/` returns `{two_factor_required: true, challenge, method, sent_to}` and **no tokens**. Then `POST /accounts/login/verify-code/` `{challenge, code}` returns the usual tokens + user. `POST /accounts/login/resend-code/` `{challenge}` (30 s wait). The challenge is signed and lasts 10 minutes.
  `/accounts/me/` now includes `phone_verified` and `two_factor_method`.
- **SMS** goes through Termii (`common/sms.py`) when `.env` has `TERMII_API_KEY` (and `TERMII_SENDER_ID`, `TERMII_BASE_URL` from the Termii dashboard, `TERMII_CHANNEL` = `dnd` by default, which needs a DND-approved sender ID). Without a key, texts are printed in the server console.
- **SMS is "coming soon"**: until `TERMII_API_KEY` is set, choosing SMS and phone verification answer 400, and `/accounts/me/` has `sms_codes_available: false` so the app shows "Coming soon". Adding the key switches it on with no code change.
- **Email** goes through Django's SMTP backend once `.env` has `EMAIL_HOST_USER` and `EMAIL_HOST_PASSWORD` (Gmail by default: `smtp.gmail.com:587`, TLS; use a Google *app password*). Without them emails are printed in the console. Check the setup with `python manage.py send_test_email you@example.com`. If sending fails, sign-up still succeeds (the user taps Resend code) and the other code endpoints answer 503 with a readable message.

## Known gaps (be upfront about these)
- Gmail allows about 500 emails a day; move to a sending service (Brevo, Mailgun, Amazon SES) before launch.
- Real SMS not configured until a Termii key is added — texts print to the server console.
- Real push notifications not configured — `notifications/services.py`'s `send_push()` logs instead of calling Firebase; needs a Firebase project + service account key.
- No endpoints yet for MARKET_AGENT / MARKET_SUPERVISOR / MARKETER roles.
- Rider ratings are stored (`OrderReview.rider_rating`) but not shown anywhere yet.
- Live tracking is polling-based; no websockets/maps provider chosen yet.
- Delivery fee is hardcoded to 0 in checkout — no real delivery pricing logic yet.
- Local dev database is SQLite; production will run against the migrated original MySQL database (Phase 15, not yet done).

## Running the project
```bash
python manage.py migrate
python manage.py runserver
python manage.py test   # full suite
```
