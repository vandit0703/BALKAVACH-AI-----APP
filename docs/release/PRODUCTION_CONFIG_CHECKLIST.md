# Production Configuration Verification — Owner Checklist

Production was **not** accessed while preparing this list. The owner (or whoever operates the VPS) checks each item on the server and records the answer. Never paste secret values into this file or into chat; record only "set / not set" or non-secret values.

Server environment file referenced by the systemd units: `/etc/balkavach/backend.env` (`balkavach-backend/deploy/systemd/`).

## A. API exposure and security (changed in Phase 2)

| # | Check | Expected | How to check (read-only) | Result |
|---|---|---|---|---|
| A1 | `API_DOCS_ENABLED` | unset or `false` | env file | ☐ |
| A2 | `ENVIRONMENT` | `production` (forces `DEBUG` off and docs off even if A1 is wrong) | env file | ☐ |
| A3 | `DEBUG` | unset or `false` | env file | ☐ |
| A4 | After deploy: `GET https://api.balkavach.tech/docs`, `/redoc`, `/openapi.json` | 404 | browser / curl | ☐ |
| A5 | After deploy: response headers on `/health` | `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer` present **once** (if the reverse proxy also adds them, remove the duplicates there) | `curl -sI https://api.balkavach.tech/health` | ☐ |
| A6 | `HSTS_ENABLED` | unset or `true`; TLS terminates for every request to api.balkavach.tech | env file + proxy config | ☐ |
| A7 | `CORS_ORIGINS` | only the admin web app origin(s), `https://` only, no `*`, no `localhost`, no paths. The mobile app does not need CORS. After deploy, the API logs `CORS configuration: …` warnings at startup for unsafe entries | env file + startup log | ☐ |
| A8 | Reverse proxy redirects HTTP → HTTPS and does not forward `/docs` from elsewhere | yes | proxy config | ☐ |

## B. Secrets present (values never shown)

| # | Variable | Expected | Result |
|---|---|---|---|
| B1 | `JWT_SECRET_KEY` | set, long random, not shared with any other environment | ☐ |
| B2 | `CHILD_CREDENTIALS_ENCRYPTION_KEY` | set (Fernet key); **backed up securely** — losing it makes every child's stored password unreadable | ☐ |
| B3 | `DATABASE_URL` | set; database user is not a superuser | ☐ |
| B4 | `REDIS_URL` | set (rate limits and lockouts depend on it) | ☐ |
| B5 | `SMTP_HOST`, `SMTP_FROM_EMAIL`, credentials | set (registration and sign-in codes return 503 without them) | ☐ |
| B6 | `FCM_SERVICE_ACCOUNT_FILE` or `_JSON`, `NOTIFICATION_PROVIDER` | set; file readable only by the service user | ☐ |
| B7 | `YOUTUBE_DATA_API_KEY` | set; key restricted to YouTube Data API in Google Cloud | ☐ |

## C. Data handling (needed for the privacy policy and Data Safety)

| # | Question | Answer |
|---|---|---|
| C1 | `STORAGE_PROVIDER` — `local` (server disk, `UPLOAD_DIR`) or `s3`? If S3: provider, bucket region, is **bucket versioning** on (deleted photos would survive as old versions)? Is the bucket private? | |
| C2 | Hosting provider and region of the VPS and of PostgreSQL | |
| C3 | Database backups: who makes them, how often, how long kept, encrypted? (deleted data persists until backups expire) | |
| C4 | Reverse-proxy / uvicorn access-log retention (logs contain IP addresses and request paths) | |
| C5 | SMTP provider name and region | |
| C6 | Firebase project ID used by the app (from `google-services.json`) and whether Analytics/Crashlytics are **disabled** in that project | |

## D. YouTube publishing policy

| # | Check | Expected | Result |
|---|---|---|---|
| D1 | `YOUTUBE_AUTO_PUBLISH_NON_TRUSTED` | `false` (owner decision 2026-10-23: only a person, or a trusted channel under the Phase 2 rules, publishes) | ☐ |
| D2 | `YOUTUBE_AUTO_PUBLISH_AGE_BAND` | unset unless D1 is deliberately true | ☐ |
| D3 | After deploying the trusted-channel fix: list videos that were auto-published by a trusted channel while the old code ran (`youtube_content_reviews.publication_source = 'automatic'` with a `trusted_channel` audit entry) and re-check them; the old code overwrote `made_for_kids` to `true` and cleared `screening_flags`, so those columns **cannot be trusted** for such rows. Run `python -m app.cli youtube-recheck` (refreshes YouTube status) and have a person review any video previously rejected/revoked that is now approved | none remain unexplained | ☐ |

## E. Android / App Links

| # | Check | Expected | Result |
|---|---|---|---|
| E1 | `ANDROID_ASSETLINKS_SHA256` | the **Play app-signing** key SHA-256 from Play Console (App integrity), plus the upload key if testing sideloaded builds | ☐ |
| E2 | `PASSWORD_RESET_URL` | `https://api.balkavach.tech/reset-password` | ☐ |
| E3 | Firebase API key in `google-services.json` restricted (Android app + SHA-256, Firebase APIs only) | yes | ☐ |

## F. Database migrations (do not run until reviewed)

| # | Check | Notes |
|---|---|---|
| F1 | Current production Alembic revision | `SELECT version_num FROM alembic_version;` (read-only) |
| F2 | Migration `0029_allow_quiz_passed_star_transaction` drops constraint `star_transactions_transaction_type_check` **by name**; on the local reconstructed schema that name does not exist and the migration fails. Confirm the production constraint name first: `SELECT conname FROM pg_constraint WHERE conrelid = 'star_transactions'::regclass AND contype = 'c';` | read-only |
| F3 | Foreign keys on `proof_uploads.child_id`, `proof_uploads.family_id` exist in production (deletion's upload-race protection relies on them) | `\d proof_uploads` |
| F4 | Phase 2 needs **no** new migration | — |
