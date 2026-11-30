# BALKAVACH — Final Production Release Readiness Audit

- **Audit type:** read-only. No code, config, database, deployment or Play Console state was changed.
- **Audit window:** 2026-11-30 11:50–12:01 UTC (17:20–17:31 IST).
- **Repository snapshot:** branch `main`, HEAD `e86c05fbdb2659e5adae1dfcde464e2e0e11e207` ("deploy again", 2026-11-30 17:11 IST).
- **Working tree:** 4 uncommitted files, all Panda speech work by a concurrent session:
  `balkavach-frontend/lib/features/companion/data/speech_services.dart`, `.../domain/panda_interaction.dart`,
  `.../domain/panda_perf.dart`, `balkavach-frontend/test/features/panda_talk_test.dart`. The state was identical at the
  start and end of the audit, so the snapshot is consistent. Only check 6 (release logging) touches these files.
- **Versions:** Flutter app `1.0.0+1` (`pubspec.yaml:19`); Flutter SDK 3.44.6; latest Alembic revision in the repo
  `0031_allow_account_delete_otp_purpose`.
- **Existing artifacts:** release **APK** only (built 2026-11-30 17:00 IST). **No AAB exists** anywhere in the repo.
- **Access I did not have:** production shell, production database, nginx/uvicorn configuration, Play Console,
  physical Android devices, a disposable PostgreSQL test database (the shared local one belongs to a concurrent session
  and was not started).

---

## A. Executive summary

**Overall status: NO-GO**

| Count | Category |
|---|---|
| 0 | Verified complete |
| 3 | Partially complete (#2, #3, #6) |
| 2 | Blocked by owner action (#1, #8) |
| 1 | Cannot verify with available access (#5) |
| 1 | Not implemented (#7) |
| 1 | Failed (#4) |

**Top five release blockers**

1. **No published Privacy Policy or Terms.** `/privacy-policy` and `/terms` answer **503 "being prepared"**. No approved
   text exists in the repo. The drafts contain 23 and 11 `OWNER ACTION` / `LEGAL REVIEW` markers. Play requires a
   working privacy-policy URL.
2. **The parental consent screen makes a false claim.** It tells parents "100% ad-free environment. No commercial
   trackers…" (`consentAdsBody`, shown in `consent_screen.dart:54`). Child sessions play YouTube through the official
   embed, which can show YouTube ads and sends telemetry to Google. The app's own code already says so
   (`parent_settings_screen.dart:760-762`). Consent collected on a false statement is a legal and Families-policy risk.
3. **No signed AAB, and the only release APK is stale.** The APK predates HEAD by 11 minutes. It contains the old legal
   links `https://balkavach.tech/privacy-policy` and `/terms`, and that host does not answer. The fix landed in
   `e86c05f` after the build.
4. **Android App Links do not work.** `/.well-known/assetlinks.json` answers **404 "Android App Links not configured"**.
   `ANDROID_ASSETLINKS_SHA256` is unset in production, and the Play App Signing fingerprint has not been supplied.
5. **Production operations are unverified:** the production migration revision (0031?), the deletion-retry scheduler
   (no unit exists for the VPS that actually runs production), and real-client-IP forwarding for rate limits.

---

## B. Eight-point audit matrix

| # | Requirement | Status | Evidence | Remaining action | Owner |
|---|---|---|---|---|---|
| 1 | Privacy Policy and Terms | **BLOCKED (owner/legal)** | Live GETs return 503 placeholders. `app/content/legal/` holds only `README.md`. Drafts carry 23/11 markers, with no effective date, postal address, retention periods or processor regions. Flutter links are correct in source (`app_config.dart:26-27`) but wrong in the existing APK. | Get legally approved text with every marker resolved → add `privacy_policy.md` and `terms.md` → deploy → bump the consent version. | Owner + legal |
| 2 | App and web deletion | **PARTIAL** | Code is present: in-app `DELETE /auth/account` with password, web OTP flow, durable `account_deletion_jobs`, rate limits, enumeration-neutral responses. `/delete-account` is live (200, nonce CSP). All 8 DB tests in `test_account_deletion.py` and the DB tests in `test_public_delete_and_consent.py` were **skipped** (no test DB). The production revision is unknown. | Run the PG test suite; operator runs `alembic current`; run the two-account E2E and the failure-recovery test (§D.6). Fix the UX gaps listed in §C-2. | Dev + server admin |
| 3 | Deletion retry scheduling | **PARTIAL (CLI only)** | `python -m app.cli deletion-retry` exists. It exits 0/1/2 and is safe to repeat (row lock). A schedule exists **only** in `deploy/render-cron-jobs.example.yaml` (Render, every 15 min). Production runs nginx on Ubuntu (response `Server` header), and `deploy/systemd/` has **no** deletion-retry unit. No retry cap or dead-letter. No evidence of any run. | Add and enable a systemd service+timer (or cron) on the VPS, with failure alerting, and provide `systemctl list-timers` plus journal evidence of a successful run. | Server admin |
| 4 | Android App Links | **FAILED** (fingerprint BLOCKED) | Manifest: `autoVerify` https filter on `api.balkavach.tech` `/reset-password`, package `com.balkavach.balkavach_app` (also in the APK and `google-services.json`). The public assetlinks route answers 404 JSON. The Flutter route `/reset-password?token=` exists. The web fallback `/reset-password` answers 200. | Supply the Play App Signing SHA-256 (Play Console → App integrity), plus the upload-cert SHA-256 for sideloaded tests. Set `ANDROID_ASSETLINKS_SHA256`, restart, and re-verify. | Play owner + server admin |
| 5 | Real client IP forwarding | **CANNOT VERIFY** | Limiter keys use `request.client.host` (`auth.py:273-274`). The app has no forwarded-header handling of its own and relies on uvicorn `--proxy-headers` / `FORWARDED_ALLOW_IPS` (default trusts 127.0.0.1 only). The nginx and uvicorn launch config is not in the repo. Redis failure fails closed (503) — **verified in code**. | Operator supplies the nginx `proxy_set_header` lines and the uvicorn launch flags (§D.2). | Server admin |
| 6 | Backup and release logging | **PARTIAL** | The merged release manifest has **no** `allowBackup`, `fullBackupContent` or `dataExtractionRules`, so Android Auto Backup and device transfer are **on by default** for shared_prefs (child IDs, submission records, avatar keys, consent versions). Tokens live in `flutter_secure_storage`. Release logging: the video feed is gated by `kDebugMode`, but Panda `[trace]/[perf]` logs are unconditional (state only, no transcripts or tokens). No analytics or crash SDKs. | Owner approves a backup policy; then add explicit backup rules. Decide whether Panda traces stay in release. | Owner + dev |
| 7 | Signed AAB | **NOT IMPLEMENTED** | No `.aab`. The APK is v2-signed with the upload key, versionCode 1, minSdk 24, targetSdk 36. It does not match HEAD and has stale legal links. Signing wiring is correct: release builds fail without `key.properties`, which is git-ignored and present with its keystore. | Commit or settle the Panda changes, then build `flutter build appbundle --release` from a clean tagged commit. Record the SHA-256 and verify with `bundletool`/`jarsigner`. | Developer (needs authorization) |
| 8 | Closed testing and Play declarations | **BLOCKED (no access)** | No Play Console access in this audit. The repo holds no evidence of tester opt-ins, the 14-day period, Data Safety answers, content rating or the listing. | Account owner exports evidence (§D.5). Resolve the YouTube ads and Families question before the Target audience and Ads declarations. | Play owner + legal |

---

## C. Evidence register

All times are UTC on 2026-11-30. Public checks used single unauthenticated GET requests only.

### C-1. Legal pages
- `GET https://api.balkavach.tech/privacy-policy` → **503**, `text/html`, 1159 B. Body: "This page is being prepared…".
  Headers: `cache-control: no-store`, nonce CSP `default-src 'none'`, `X-Frame-Options: DENY`, `nosniff`,
  `referrer-policy: no-referrer`, HSTS. These match `legal_pages.py:152-162` for the unpublished case. (11:53)
- `GET /terms` → **503**, 1163 B, same placeholder. (11:53)
- `balkavach-backend/app/api/legal_pages.py:31,129-139`: a page is served only if the file exists and contains no
  `OWNER ACTION|LEGAL REVIEW|NOT FOR PUBLICATION|DRAFT`. `git ls-files app/content/legal` → `README.md` only.
- `docs/release/PRIVACY_POLICY_DRAFT.md`: 23 marker lines. Open items include the operator legal identity (l.6), postal
  address (l.8), effective date (l.13), YouTube Families status (l.27), every processor region and retention (l.38-45),
  receipt, log and backup retention (l.56-57, 67-70), and the DPDPA review (l.74).
- `docs/release/TERMS_AND_CONDITIONS_DRAFT.md`: 11 marker lines. The operator, address, effective date and IP owner are
  all open.
- **Draft vs code inconsistency:** draft l.28 says pushes may include the child's name and mission title. The server's
  `push_service.py:5-7, 327-341` sends only generic localized text (plus a star/XP sentence on approval). The draft must
  match the real behavior. Local and in-app notification text was not audited.
- Flutter source: Settings → Privacy (`parent_settings_screen.dart:805`) and Terms (`:816`) use `$apiBaseUrl/privacy-policy`
  and `/terms`. The default base is `https://api.balkavach.tech` (`app_config.dart:18`). The in-app deletion dialog has
  **no** privacy link. The web `/delete-account` page has one (test name in `test_public_delete_and_consent.py:23`).
- Tests: `test_legal_pages.py` passed (part of a run of 30 passed / 8 skipped).
- Limitation: legal adequacy is **not** assessed. No marker-free text exists to review.

### C-2. Account deletion
- In-app: `auth.py:479-502`. Needs the password (403 otherwise). Rate-limited per account (`password_change_limiter`).
  Calls `delete_parent_account`.
- Web: `auth.py:515-544` (request: per-IP + per-email limits, always returns the same 202 message; returns 503 only when
  SMTP is unconfigured, which does not depend on the email) and `:547-578` (confirm: needs `confirm=true`, per-IP +
  per-email OTP limits). Service: `account_deletion_service.py:633-735` (6-digit OTP, hashed, 15 min, 5 attempts,
  60 s resend cooldown, dummy hash compare on unknown accounts).
- Durability: DB deletion and the `AccountDeletionJob` row commit in one transaction (`:511-527`, `:589-605`). Storage is
  purged afterwards. On failure the job moves to `storage_retry_pending` with the remaining keys
  (`purge_job_storage`, `:356-417`). The job is never marked completed while keys remain.
- Sessions: `_delete_user_owned_rows` deletes `AuthSession`, `DeviceToken`, OTP challenges and reset tokens for the
  parent and for each deleted child user (`:118-139`, `:272`).
- Shared family: a family is preserved when another active parent exists (`:479-494`). Otherwise children are deleted
  in UUID order, then tasks, rewards and the family (`:277-332`). The parent row is deleted, or tombstoned when FK
  references remain (`:81-115`).
- Migrations: `0029 → 0030_account_deletion_jobs → 0031_allow_account_delete_otp_purpose` (down_revision chain
  verified). **Production revision: UNKNOWN.** Prior local evidence (2026-11-29) shows 0029 failed on the reconstructed
  schema because of a constraint name. That is a real risk for a production upgrade.
- Frontend/backend contract: `auth_repository.dart:170-175` sends `DELETE /api/v1/auth/account` with `{password}`, which
  matches.
- Tests: all 8 tests in `tests/test_account_deletion.py` and the DB tests in `tests/test_public_delete_and_consent.py`
  **SKIPPED**: "Set TEST_DATABASE_URL to a dedicated disposable test database". Not executed in this audit.
- Gaps found (not fixed):
  - a) When storage purge fails, the API returns **503 `deletion_incomplete` after the data is already deleted and
    sessions revoked**. The Flutter dialog (`parent_settings_screen.dart:879-884`) shows this as an error and does not
    sign out. The user is left on a dead session and may think deletion failed.
  - b) The doc comment `auth_repository.dart:168-169` still says "soft-deletes… preserving ledgers". The backend hard
    deletes. The comment is stale.
  - c) The web request sends the email synchronously only for existing accounts (`auth.py:541-543`). The response-time
    difference is a **timing side channel for account enumeration**.
  - d) The deletion receipt is written after the parent's `audit_logs` rows are purged. If the parent row was physically
    deleted and `audit_logs.actor_user_id` has an FK, the receipt is silently dropped (`:335-353`, logged as a warning
    only). Whether `audit_logs` exists in production is unknown.
  - e) Possible mismatch: if any parent account has no usable password (OTP-only sign-in), the in-app password check
    cannot succeed. Owner to confirm whether passwordless parents exist. The web OTP path still works for them.

### C-3. Deletion retry
- `app/cli.py:737-750, 843-846`: `deletion-retry --limit 1-500` (default 50). Exits **0** if no failures, **1** if any job
  failed, **2** on a DB error.
- `process_pending_deletion_jobs` (`account_deletion_service.py:420-441`) selects `pending_storage` and
  `storage_retry_pending` without `SKIP LOCKED`. `purge_job_storage` locks each job `FOR UPDATE`, so two runs serialize
  rather than duplicate (storage delete is idempotent).
- **No retry limit**: `attempts` is incremented but never capped. No terminal "failed" state and no alert other than the
  exit code. A non-`StorageDeletionError` exception escapes the loop and aborts the batch.
- Scheduling: `deploy/render-cron-jobs.example.yaml` (marked "EXAMPLE ONLY", `*/15 * * * *`). `deploy/systemd/` has units
  only for youtube-recheck and youtube-recheck-health. `docs/scheduler-deployment.md:70` lists no deletion job.
  Production is an Ubuntu/nginx VPS, not Render.
- Status by level: CLI implemented ✔ · Cron instructions exist (Render only) ✔ · Scheduler configured ✖ (no evidence) ·
  Deployed ✖ · Successful run ✖.

### C-4. App Links
- `GET /.well-known/assetlinks.json` → **404**, `application/json`,
  `{"error":{"code":"http_error","message":"Android App Links not configured"}}` (11:53).
- Route `app/api/pages.py:302-321`; `config.py:51-52` (`android_package_name` default matches,
  `android_assetlinks_sha256` empty by default).
- `AndroidManifest.xml:39-47` (https, `api.balkavach.tech`, `/reset-password`, `autoVerify`) and `:32-37` (custom scheme).
  The merged APK manifest confirms both hosts and `autoVerify`.
- Flutter: `app_router.dart:134-138` routes `/reset-password` with `token` to `ResetPasswordScreen`. `route_guard.dart:18`
  allows it while signed out.
- `GET /reset-password` → 200 (web fallback page).
- Production `PASSWORD_RESET_URL` value: unknown. Whether reset emails point at the https App Link or the custom scheme
  is unverified.
- Upload-key certificate SHA-256 (from the APK, public data): `64:01:73…:87:D8`. This is **not** the Play App Signing key.
  With Play App Signing, users receive Play-signed builds, so assetlinks must contain the **Play** fingerprint.

### C-5. Client IP and rate limiting
- `auth.py:273-274` `_client_ip = request.client.host`. No app-level `X-Forwarded-For` parsing. The only forwarded header
  used is `x-forwarded-proto` (`security_headers.py:24`).
- Installed uvicorn 0.54: `proxy_headers=True`, `forwarded_allow_ips` defaults to `127.0.0.1` (env `FORWARDED_ALLOW_IPS`).
  It picks the right-most untrusted XFF entry.
  - **Safe** if nginx proxies from loopback with `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for` (or
    `$remote_addr`).
  - If nginx does not set XFF, **every user shares one bucket (127.0.0.1)**.
  - If uvicorn runs with `--forwarded-allow-ips='*'` and is reachable directly, XFF is **spoofable**.
- `app/core/rate_limit.py:40-139`: Redis Lua INCR/EXPIRE fixed window. Keys are hashed. A connection or timeout error
  makes `enforce` return **503 (fail closed)**; a missing `REDIS_URL` also raises → 503.
- Sensitive limits are present: login, OTP verify (IP + email), deletion request and confirm (IP + email), in-app delete
  (per account), password change, parent PIN, parent mode (IP + session).
- Not done: any rate-limit probing of production (prohibited).

### C-6. Backup and logging
- `aapt dump xmltree` on the release APK: no `allowBackup`, `fullBackupContent` or `dataExtractionRules` attributes and no
  `res/xml` backup rules. Android defaults → **backup enabled** (cloud + device-to-device).
- `session_storage.dart:17-41`: session JSON (tokens) in `FlutterSecureStorage` (Keystore-backed; the key is not backed
  up, so restored ciphertext will not decrypt — expect a forced re-login after restore, which needs device testing).
- `app_preferences.dart:12-21,103`: plaintext SharedPreferences hold child IDs, avatar keys, submission records (JSON),
  milestone flags and consent versions. These **are** included in Auto Backup.
- Logging: `video_feed_repository.dart:314-319,691` and `video_diag.dart:51` are gated by `kDebugMode` ✔.
  Unconditional `debugPrint` in release:
  - `speech_services.dart` (16 sites), `panda_interaction.dart` (5), `panda_perf.dart`, `panda_talk_sheet.dart:264`: STT
    status, locale and consent booleans. No transcript text (`hasWords` boolean only).
  - `mission_detail_screen.dart:117` logs the assignment ID plus the error object.
- These Panda files are uncommitted and still being edited, so the logging result can change.
- Dependencies (`pubspec.yaml`): firebase_core + firebase_messaging only. No Analytics or Crashlytics SDK, no Dio
  `LogInterceptor`.

### C-7. Artifact
- `balkavach-frontend/build/app/outputs/flutter-apk/app-release.apk`: 79,511,612 B, built 2026-11-30 17:00 IST.
  SHA-256 `0b2136062db1f79b1fe9396933ce06efd4ba6fe797ffeba363449e8ce464e210`.
- `apksigner verify` → Verifies, v2 only, 1 signer, RSA 2048 (upload keystore).
- `aapt dump badging` → package `com.balkavach.balkavach_app`, versionCode 1, versionName 1.0.0, minSdk 24, targetSdk 36,
  compileSdk 36.
  Permissions: INTERNET, POST_NOTIFICATIONS, RECORD_AUDIO, WAKE_LOCK, ACCESS_NETWORK_STATE, VIBRATE, C2DM RECEIVE,
  DYNAMIC_RECEIVER_NOT_EXPORTED.
- Embedded URLs (grep of `libapp.so`): `https://api.balkavach.tech`, `/delete-account`,
  **`https://balkavach.tech/privacy-policy`**, **`https://balkavach.tech/terms`**. That host failed to connect (HTTP 000)
  at 12:00. `git log -S` shows the links changed in `13d93ef`/`e86c05f` (16:36/17:11), so **the APK predates HEAD**.
- `android/app/build.gradle.kts:14-89`: release signing comes from `key.properties`. The task graph refuses unsigned or
  debug-signed release builds. R8 rules are in `proguard-rules.pro`.
  `key.properties` and `*.jks` are git-ignored; `key.properties` is present and its keystore file exists (contents not read).
- `google-services.json` is tracked in git (normal for Firebase; project `balkavach-vk`). Confirm Android API-key
  restrictions in Google Cloud.

### C-8. Production health
- `/health` → 200 `{"status":"ok"}`. `/ready` → 200 `{"status":"ready"}`. `/docs` and `/openapi.json` → 404.
- `/ready` checks **only the DB** (`main.py:62-68`): not Redis (without Redis every auth call returns 503), not storage,
  not the migration head.
- `validate_production_config` (`config.py:123-139`) runs only when `ENVIRONMENT` is `production`/`prod`. The docs 404 is
  also consistent with `API_DOCS_ENABLED=false`, so production mode is **not proven**.

### C-9. Tests executed in this audit
- `pytest tests/test_account_deletion.py tests/test_legal_pages.py tests/test_auth_security.py tests/test_attempt_lockout.py`
  with no DB URL → **30 passed, 8 skipped**.
- `pytest tests/test_public_delete_and_consent.py tests/test_phase4a_fixes.py tests/test_health.py` → **4 passed, 11 skipped**.
- Flutter suite: **not run** (a concurrent session is editing the Panda files and the test file; an earlier session
  recorded 2928 passed / 0 failed at `ef84076` on the morning of 2026-11-30; this audit did not re-run it). The full backend PG suite was not
  run; the earlier known baseline is 54 failed / 1633 passed at revision 0028.

---

## D. Owner action list

### D.1 Developer actions
| Action | Why | Closing evidence | Depends on | Where |
|---|---|---|---|---|
| Replace `consentAdsBody` and the "ad-free" share texts (`app_localizations_*`; share messages around `app_localizations_en.dart:1918,1923`) with accurate wording in en/hi/gu | Consent and marketing must match YouTube ad behavior | Diff + screenshot of the consent screen | Product/legal wording | Local |
| Treat `deletion_incomplete` (503) as "deleted, cleanup pending" in the deletion dialog and sign out | The user otherwise sees a failure after a real deletion | Widget test + device check | — | Local |
| Make the deletion-request response timing independent of account existence (send in background or always do equivalent work) | Enumeration side channel | Test asserting similar timing/path | — | Local |
| Add a retry cap / terminal state and a count of stuck jobs to `deletion-retry` | No upper bound, failed jobs invisible | Unit test; CLI output | — | Local |
| Add Android backup rules (`dataExtractionRules` + `fullBackupContent`) per the approved policy | Backup currently on by default | Merged-manifest dump | D.3 backup decision | Local |
| Decide whether Panda `[trace]` logs stay in release | Release log hygiene | Grep of release code paths | Panda work settled | Local |
| Run the backend PG suite on a disposable `*test*` DB and the Flutter suite once the Panda work is committed | Deletion tests skipped here | Test logs | Concurrent session finished | Local |
| Build the AAB from a clean, tagged commit (**only after explicit authorization**; writes `build/`, `.dart_tool/`) | No AAB exists | `.aab` path, SHA-256, `jarsigner -verify`, `bundletool dump manifest` | Legal links live; Panda committed | Local |

### D.2 Backend / server administrator (read-only commands first)
| Action | Closing evidence |
|---|---|
| `cd <backend dir> && alembic current` (read-only) | Output shows `0031_allow_account_delete_otp_purpose (head)`. If lower, plan the upgrade carefully: 0029 previously failed on a reconstructed schema. Back up first. |
| `sudo nginx -T 2>/dev/null \| grep -nE "proxy_pass\|proxy_set_header\|real_ip"` | XFF set from `$remote_addr` / `$proxy_add_x_forwarded_for`; upstream on loopback |
| `systemctl cat <api service>` (or the process list) to show the uvicorn/gunicorn flags; `printenv FORWARDED_ALLOW_IPS` presence only | `--proxy-headers` with the trusted IP limited to the proxy, never `*` on a public bind |
| `ss -ltnp \| grep <api port>` | API bound to 127.0.0.1 only |
| Check that `ENVIRONMENT=production`, `REDIS_URL`, `STORAGE_PROVIDER` (not local) and `PASSWORD_RESET_URL` are set (presence, not values) | Confirms startup validation and reset-link form |
| Install and enable a `balkavach-deletion-retry.service` + `.timer` (e.g. every 15 min, `OnFailure=` alert) | `systemctl list-timers`, `journalctl -u balkavach-deletion-retry` showing `processed=… failed=0` |
| Set `ANDROID_ASSETLINKS_SHA256` (Play signing + upload fingerprints) and restart | `curl -i https://api.balkavach.tech/.well-known/assetlinks.json` → 200 JSON with package `com.balkavach.balkavach_app` |
| Harden SSH (local notes show interactive root password login to the VPS; see `docs/security-ssh-remediation.md`) | `sshd -T \| grep -E "permitrootlogin\|passwordauthentication"` |
| Extend `/ready` to cover Redis (optional but recommended) | 503 when Redis is down |

### D.3 Product owner decisions
- Backup policy: recommended to exclude all SharedPreferences except non-sensitive UI preferences, and to exclude
  secure-storage files.
- Whether YouTube playback stays in child sessions before Families compliance is established (proposal in
  `docs/release/YOUTUBE_CHILD_PLAYBACK_PROPOSAL.md`).
- Whether passwordless parents exist (affects in-app deletion).
- Retention periods: deletion receipts, logs, backups, Redis TTLs.
- Confirm the operator legal identity, postal or grievance contact, and processors and regions (hosting, DB, Redis,
  SMTP, object storage, FCM, YouTube).

### D.4 Legal review
- Approve the final Privacy Policy and Terms: DPDPA 2023 (verifiable parental consent, grievance officer, data principal
  rights), Google Play Families Policy, the YouTube embed and ads disclosure, cloud speech recognition, and the
  notification content statement.
- Approve the corrected consent-screen wording.

### D.5 Play Console account owner (evidence requests; do not submit anything until the items above close)
| Field | Status | Evidence to provide |
|---|---|---|
| Developer account type (personal/organization; personal accounts created after Nov 2023 need 12 testers × 14 days) | UNVERIFIED | Account details page |
| Closed-testing track, release, uploaded AAB | NOT STARTED (no AAB exists) | Track screenshot with versionCode |
| ≥12 opted-in testers, 14 consecutive days, real usage | UNVERIFIED | Testers tab opt-in count + dates; Play vitals or feedback log |
| Production access application | UNVERIFIED | Dashboard status |
| Store listing (name, short/full description, icon, screenshots, feature graphic, support email `hello@balkavach.tech`, website, privacy URL) | UNVERIFIED | Listing export; privacy URL must return 200 with the approved text |
| Data Safety (account, parent/child profile, email/phone, proof photos, speech via system recognizer, FCM token, YouTube telemetry, deletion URL `/delete-account`) | UNVERIFIED | Draft form screenshot; owner confirms each flow |
| Content rating questionnaire | UNVERIFIED | Certificate |
| Target audience and Families | BLOCKED by the YouTube ads question | Owner/legal/Google decision |
| Ads declaration | BLOCKED: BALKAVACH sells no ads, but embedded YouTube may show ads in child sessions | Legal/Google confirmation |
| App access (reviewer credentials and instructions for parent + child mode, OTP handling) | UNVERIFIED | Instructions text (no secrets in the repo) |
| App signing: Play App Signing enrolled; fingerprints | BLOCKED | App integrity page SHA-256 values |

### D.6 Physical-device and E2E tests (disposable accounts only)
- **Account A (in-app):** register a parent with 1 child, upload 2 proof photos, link the child device, then delete from
  Settings.
  - Expect: 204. Parent device signed out. Child device rejected on next call (401).
  - DB: no `users` row (or a tombstone with `deleted-<id>@deleted.invalid`), no family, child, tasks, submissions,
    proof uploads, sessions or device tokens.
  - `account_deletion_jobs` row `completed` with `photos_deleted=2`. Both storage objects gone.
- **Account B (web):** at `/delete-account`, request a code, enter a wrong code (400), then the correct code with the
  confirm box ticked.
  - Expect: 204 and the same DB and storage outcome. Replaying the code → 400. Unknown email → identical 202 message.
- **Shared family:** two parents, delete one. The family, children and data remain for the other parent.
- **Failure recovery (staging only):** make the storage credentials invalid, delete account C.
  - Expect: 503 `deletion_incomplete`, DB rows already gone, job `storage_retry_pending` with keys.
  - Restore the credentials, run `deletion-retry` → exit 0, job `completed`, objects gone.
- **Device matrix:** fresh install of the signed build on Android 10–16. Check the mic permission flow and the Panda
  release mic (logcat `Panda[trace]`), push opt-in, the App Link from a reset email (auto-opens the app after assetlinks
  is fixed), backup/restore behavior (`adb shell bmgr backupnow` → restore → expect re-login, no crash).

---

## E. Final release recommendation

| Decision | Ready? | Reason |
|---|---|---|
| **Signed AAB creation** | **Not yet** (close to ready) | Signing wiring is sound and the keystore exists. First: settle the uncommitted Panda work, fix the consent-screen ad claim, and confirm the legal links resolve (they will only work once the pages are published). Then build from a clean commit with explicit authorization. |
| **Closed testing** | **No** | Needs the AAB, a working privacy-policy URL (Play rejects a 503), accurate consent wording, and a Data Safety draft. An internal test track (no privacy page needed for internal-only testers) could start earlier at the owner's discretion. |
| **Production access application** | **No** | Needs ≥12 testers opted in for 14 consecutive days (if the account is personal), completed declarations, and the Families/ads decision. |
| **Production release** | **No** | Additionally needs: legal approval, verified production migration 0031, the deletion-retry scheduler running, real-IP forwarding confirmed, App Links verified with the Play fingerprint, the backup policy applied, and E2E deletion tests passed. |

*Every statement above is limited to what was observed at the stated times. A file in the repo does not prove
deployment, and passing non-DB tests do not prove the production workflows.*
