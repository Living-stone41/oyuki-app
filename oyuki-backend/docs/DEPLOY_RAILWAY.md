# Putting the Oyuki backend on Railway

The repo has both apps in one folder (`oyuki-backend/` and `oyuki-frontend/`).
Railway only runs the backend.

`railway.json` tells Railway how to start the server. On every deploy it:
1. applies migrations,
2. collects the admin site's styles,
3. creates the admin account (from the variables below, only the first time),
4. starts gunicorn.

## 1. Before you start

1. On your laptop, in `oyuki-backend`, install the new packages and run the tests:
   ```bash
   pip install -r requirements.txt
   python manage.py test
   ```
2. Push everything to GitHub (`git add .`, `git commit`, `git push origin master`).

## 2. Create the project

1. Go to railway.com → **New Project** → **Deploy from GitHub repo** → choose the Oyuki repo.
2. Open the new service → **Settings** → **Root Directory**: `oyuki-backend`.
3. **Settings** → **Networking** → **Generate Domain**. You get an address like
   `oyuki-backend-production.up.railway.app`. The backend allows this address by itself.

## 3. Add the database

1. In the project, **+ Create** → **Database** → **PostgreSQL**.
2. Open the backend service → **Variables** → **New Variable**:
   `DATABASE_URL` = `${{Postgres.DATABASE_URL}}`
   (Railway fills in the real address.)

## 4. Keep uploaded pictures (volume)

Without this, every redeploy deletes product photos, logos and receipts.

1. Right-click the backend service → **Attach volume**. Mount path: `/data`.
2. Add the variable `MEDIA_ROOT` = `/data/media`.

## 5. Variables

Add these on the backend service (**Variables** → **Raw Editor** lets you paste them all):

```
SECRET_KEY=paste-a-new-long-random-key
DEBUG=False
DATABASE_URL=${{Postgres.DATABASE_URL}}
MEDIA_ROOT=/data/media

DJANGO_SUPERUSER_USERNAME=your-admin-username
DJANGO_SUPERUSER_EMAIL=you@example.com
DJANGO_SUPERUSER_PASSWORD=a-strong-password

RESEND_API_KEY=re_...
DEFAULT_FROM_EMAIL=Oyuki <no-reply@your-verified-domain.com>

OYUKI_BANK_NAME=...
OYUKI_BANK_ACCOUNT_NAME=...
OYUKI_BANK_ACCOUNT_NUMBER=...
```

To make a new `SECRET_KEY`, run on your laptop:
```bash
python -c "from django.core.management.utils import get_random_secret_key; print(get_random_secret_key())"
```

After the first successful deploy you can delete `DJANGO_SUPERUSER_PASSWORD`. The admin account stays.

## 6. Email with Resend

Railway's Hobby plan blocks normal email sending (SMTP), so the backend uses Resend's web API.

1. In Resend, **Domains** → add the domain emails come from (e.g. `oyuki.com`) and add the
   DNS records it shows at your domain provider. Wait until it says **Verified**.
   Without a verified domain, Resend only delivers to your own Resend email address.
2. **API Keys** → **Create API Key** (Sending access is enough). Copy it into `RESEND_API_KEY`.
3. Set `DEFAULT_FROM_EMAIL` to an address on that domain, e.g. `Oyuki <no-reply@oyuki.com>`.

Your laptop can keep using Gmail (`EMAIL_HOST_USER` / `EMAIL_HOST_PASSWORD` in `.env`).
If `RESEND_API_KEY` is set, it's used instead. (Brevo also works: `BREVO_API_KEY`.)

## 7. Check it works

- `https://<your-domain>/admin/` opens the Django admin. Log in with the DJANGO_SUPERUSER details.
- `https://<your-domain>/api/docs/` shows the API documentation.
- The **Deployments** → **Logs** tab shows errors, if any.
- Register a test account in the app. The code should arrive by email.

The database starts empty. Add the states, LGAs, markets and categories in the admin
(or load your demo data, see below).

## 8. Point the app at Railway

```bash
cd oyuki-frontend
flutter run --dart-define=API_HOST=https://<your-domain>
```
Or change the default in `lib/core/config.dart` so every build uses it.

## Optional: copy your local demo data

On your laptop:
```bash
python manage.py dumpdata --exclude contenttypes --exclude auth.permission --exclude admin.logentry --exclude sessions --exclude token_blacklist -o demo.json
```
Then load it on Railway. The simplest way: temporarily set your laptop's `.env` `DATABASE_URL` to the
Postgres **public** URL (Railway → Postgres → **Connect** → *Public network*), run
`python manage.py migrate` and `python manage.py loaddata demo.json`, then remove that line again.
Uploaded pictures are not copied this way.

## Later

- Pictures served by Django are fine for a small launch. With more traffic, move them to
  Cloudinary or S3 (`SERVE_MEDIA=False` once that's set up).
- Use your own domain: **Settings** → **Networking** → **Custom Domain**, then add it to
  `ALLOWED_HOSTS` and `CSRF_TRUSTED_ORIGINS` (`https://...`).
