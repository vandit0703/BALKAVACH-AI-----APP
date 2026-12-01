# BALKAVACH — Data Collection and Processing Inventory (for legal review)

- **Prepared:** 2026-11-30 from the repository (backend `balkavach-backend`, app `balkavach-frontend`).
- **Status:** prepared for legal review. **Not legal advice, not approved, not a publication copy.**
- **Method:** every "verified" fact cites the code that implements it. A fact verified in code is *not*
  proof of production configuration. Rows marked **OWNER** need the operator to confirm production
  state; rows marked **LEGAL** need a legal decision. Nothing here was inferred from UI text or drafts.
- **Schema caveat:** the backend reflects the live database at runtime (no ORM models in code). Column
  lists come from API schemas, service code and migrations; the repository's
  `tests/schema/reconstructed_baseline.sql` is a test reconstruction, not the production schema.

## 1. What is collected and where it goes

| # | Data | Who it is about | Collected by / stored in | Sent to third parties? | Deleted when | Evidence |
|---|---|---|---|---|---|---|
| 1 | Parent full name, email, password (hashed), preferred language, email-verified time | Parent | Registration API → `users` | Email address to the SMTP provider for verification/sign-in/reset/deletion codes | Parent account deletion (row deleted, or irreversibly tombstoned when references remain) | `app/schemas/auth.py:8-10` (RegistrationRequest), `account_deletion_service.py` `_tombstone_user` |
| 2 | Phone number | Parent | **No API in current code accepts it.** A `phone_number` column is cleared on deletion | No | Cleared on deletion | `account_deletion_service.py` `_tombstone_user`; no field in `app/schemas` — **OWNER**: does production hold phone numbers from older versions? |
| 3 | Child display name, username, date of birth (optional), avatar URL/choice, preferred language | Child | Parent creates the profile → `child_profiles`, `users` | No | Child removal or sole-parent account deletion | `app/schemas/user.py:28-33` |
| 4 | Child sign-in password | Child | **Reversibly encrypted (Fernet)** so a parent can view it; endpoint `GET /families/{id}/children/{id}/credentials` | No | With the child | `app/core/child_credentials.py`; `app/api/v1/families.py:117,157-179` — **LEGAL**: disclose and justify reversible storage |
| 5 | Child interests | Child | Parent/child selections | No | With the child | migration `0022_production_readiness` |
| 6 | Missions, submissions, approvals, stars, XP, badges, streaks, rewards, redemptions, quiz attempts | Child (and parent decisions) | Mission/reward/quiz APIs | No | With the child / sole-parent deletion | `account_deletion_service.py` `_collect_and_delete_child` (lists every table) |
| 7 | Task-proof photos | Child (may show the child or home) | Upload API → object storage (`STORAGE_PROVIDER`: local disk or S3-compatible) | To the object-storage provider (**OWNER**: which provider/region) | With the child / sole-parent deletion; retried with bounded attempts if storage fails | `upload_service.py:32-55` decodes, applies EXIF orientation, **drops EXIF/GPS/ICC/XMP** and re-encodes |
| 8 | Family time zone | Family | Read from the parent's device, saved in family mission settings | No | With the family | `lib/shared/platform/device_time_zone.dart` (`flutter_timezone`), `settings_providers.dart` (`familyTimezoneSyncProvider`) |
| 9 | Video watch time, daily allowance, watch history, video tickets | Child | Video APIs | No (but see row 10) | With the child | tables listed in `_collect_and_delete_child` |
| 10 | YouTube playback | Child (device) | Official YouTube IFrame player (`youtube_player_iframe`) inside the app | **Yes — directly from the device to YouTube/Google:** video IDs, IP address, device/player data; **YouTube may show ads** | Not controlled by BALKAVACH | `pubspec.yaml` `youtube_player_iframe`; app notice `videoFeedAdsNotice`; no `youtube-nocookie` host configured — **LEGAL/OWNER**: Families/YouTube ads status |
| 11 | Talk to Panda — typed or recognised text | Child | Sent to the backend to choose a reply; **the child's text is not stored or logged** (only intent + safety category are logged) | No | Not stored | `companion_chat_service.py:8-16` |
| 12 | Talk to Panda — speech | Child | Android `SpeechRecognizer` on the device. `speech: on_device` = offline recogniser, audio stays on the phone; `speech: cloud` = system recogniser that may send audio to its provider (typically Google), **allowed only with a `panda_voice` parental consent record**. No audio reaches BALKAVACH servers | Possibly the device's recognition provider (cloud mode) | Consent withdrawable per child | `app/schemas/companion.py:25-34`; `panda_voice_consent_service.py:4,31,147` |
| 13 | Push device tokens and preferences | Parent / child devices | `device_tokens`, `user_settings` | **Firebase Cloud Messaging (Google)** receives the token and a **generic** localized title/body + notification id (approvals add stars/XP earned). **No names or mission titles in push payloads** | Deleted on account/child deletion | `push_service.py:1-9,42-66,327-351` |
| 14 | In-app notification centre | Parent | Stored server-side; text **includes the child's display name and mission title** (e.g. "Aarav submitted Brush teeth.") | No | Deleted with the recipient | `task_service.py:98` |
| 15 | Sessions, refresh tokens (hashed), OTP/sign-in/deletion codes (hashed), password-reset tokens (hashed) | Parent / child | `auth_sessions`, `auth_otp_challenges`, reset tables | Codes by email (SMTP) | Revoked/deleted on account deletion | `session_service.py`, `account_deletion_service.py` `_delete_user_owned_rows`; deletion codes: 6 digits, hashed, 15 min, 5 attempts, 60 s resend cooldown |
| 16 | Rate-limit counters (keyed by IP address or email) | Anyone calling auth endpoints | Redis, key = **SHA-256 digest** of the identifier, fixed windows with expiry | No | Expire by TTL | `app/core/rate_limit.py:96-103` — **OWNER**: confirm configured windows |
| 17 | Server / reverse-proxy logs (contain IP addresses, request paths) | Anyone | nginx/uvicorn on the VPS | Hosting provider | **OWNER**: retention not defined | observed `Server: nginx` header; config not in repo |
| 18 | Parental consent records (type, document version, time) | Parent / child | `consent_records` | No | Deleted with the parent/family | `app/api/v1/settings.py:211,264` |
| 19 | Deletion receipt | Deleted parent/child (UUIDs + counts only) | `audit_logs`, **only if that table exists in production** | No | **OWNER/LEGAL**: retention not defined | `account_deletion_service.py` `_record_receipt` |
| 20 | Support email | Parent | `mailto:hello@balkavach.tech` from the app; handled outside BALKAVACH systems | Email provider of the support mailbox | **OWNER**: retention not defined | `help_support_screen.dart:20` |
| 21 | Admin access to family records | Parent / child | Admin panel (`balkavach-admin`) with role permissions | No | — | `app/core/permissions.py` — **LEGAL**: internal access policy |

## 2. Third parties and processors

| Provider | Integration verified in code | What it receives | Region / contract |
|---|---|---|---|
| YouTube / Google | `youtube_player_iframe` (device → YouTube) | Video IDs, IP, device/player data; may serve ads | **OWNER/LEGAL** — no contract in repo; Families status unknown |
| Firebase Cloud Messaging / Google | `firebase_messaging`; server FCM provider | Device token, generic text, notification id | **OWNER** — project `balkavach-vk` |
| Firebase Crashlytics / Google (added 2026-12-01, **off by default**) | `firebase_crashlytics` behind `lib/core/diagnostics/firebase_crash_backend.dart`; sends only after a parent turns on "Send crash reports" in Parent Settings | Per crash / non-fatal / ANR (Android 11+): sanitized exception type (+ runtime-written one-line message only), stack trace, timestamp, app version, OS version, device model, RAM/disk, orientation, rooted flag, Crashlytics installation UUID and Firebase Installation ID; IP seen in transit. **No** user/child/family IDs, names, emails, tokens, payloads, URLs or custom user identifier | **OWNER/LEGAL** — same project `balkavach-vk`; retention and Data Safety classification open (register R-20, Q-17…Q-20) |
| Device speech recogniser (typically Google) | `speech_to_text` (Android `SpeechRecognizer`) | Audio, only in cloud mode with parental consent | **LEGAL** — provider is the device's, not chosen by BALKAVACH |
| SMTP provider | `app/integrations/email.py` (generic SMTP) | Parent email addresses, codes, links | **OWNER**: which provider, region |
| Object storage | `app/integrations/storage.py` (local or S3-compatible) | Metadata-stripped proof photos | **OWNER**: which provider, region |
| Hosting, database, Redis | Ubuntu/nginx VPS observed; PostgreSQL; Redis | All server data | **OWNER**: providers and regions |

Verified absences: no advertising SDK and no analytics SDK in `balkavach-frontend/pubspec.lock`
(Firebase: `firebase_core`, `firebase_messaging` and, since 2026-12-01, `firebase_crashlytics`; **no**
`firebase_analytics`). **Correction 2026-12-01:** the app now contains a crash-reporting SDK (Firebase
Crashlytics). Automatic collection is disabled in the Android manifest
(`firebase_crashlytics_collection_enabled=false`) and is enabled only by a parent's opt-in, stored on the
device (`diagnostics.crash_reporting_enabled` in SharedPreferences). A test
(`test/core/crash_reporter_test.dart`, "source guards") fails if `setUserIdentifier` or
`firebase_analytics` appears in the app. Engineering details: `docs/firebase-crashlytics-setup.md`.

## 3. Device storage and backup

- Session tokens: `flutter_secure_storage` (Android Keystore-backed) — `session_storage.dart:17-41`.
- SharedPreferences (plain): language, consent versions, child IDs, avatar keys, local submission
  records, milestone flags — `app_preferences.dart:12-21,103`.
- **Android Auto Backup is on by default**: the release manifest declares no `allowBackup`,
  `fullBackupContent` or `dataExtractionRules`, so the SharedPreferences above can be included in
  Google backups and device transfer. **OWNER** decision pending (see final-production-readiness-audit §6).

## 4. Open questions for the owner / legal team

Collected in `docs/release/legal-review-register.md` §3 (IDs Q-01 … Q-16).
