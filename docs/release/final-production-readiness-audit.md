# BALKAVACH AI — Final Production Readiness, Backend Deployment & Play Store Audit

- **Audit Date:** 2026-12-01
- **Auditor:** Senior Release, Security, DevOps, Flutter & Backend Audit
- **Local Git Branch / HEAD:** `main` @ `e29da30` (pulled via `git pull --ff-only`; uncommitted Crashlytics, app tour, legal, consent, and backend changes preserved intact)
- **Final Release Decision:** **NO-GO**

---

## 1. Executive Summary

The newly deployed backend at `https://api.balkavach.tech` is **live and healthy** (`/health` 200, `/ready` 200), serves the newly deployed legal and deletion routes (`/contact` 200, `/account-deletion` 308 → `/delete-account` 200), disables API docs in production (`/docs` 404, `/openapi.json` 404), and enforces strict security headers and CORS. Both the Flutter Android app (`balkavach-frontend`) and the Flutter Web Admin panel (`balkavach-admin`) default to `https://api.balkavach.tech`.

However, **release status remains NO-GO** due to critical legal, Play Store, and verification blockers:
1. **Legal & Privacy Contradiction (Critical):** `balkavach-backend/app/content/legal/privacy_policy.md:44` still states the app contains *"no advertising, analytics or crash-reporting software"*, contradicting `firebase_crashlytics` (`^5.4.1`). `/privacy-policy` and `/terms` intentionally return `503` because `approvals.json` is missing and legal items `Q-17`–`Q-20` remain unapproved.
2. **Google Play Families & YouTube Ads (Critical):** Embedded YouTube playback in child sessions can display ads and is not a Families self-certified ads SDK (`B-05`).
3. **Production DB & Release Verification Gaps (High):** Production `alembic_version` is owner-observed at `0031` (= local head) but has not been verified by this audit (no read-only access); the Crashlytics mapping upload for the signed AAB has no retained success log; live FCM is not tested. *(Updated by §18: the 19 backend failures are fixed; fatal and non-fatal Crashlytics events are Firebase Console verified by the owner; the signed AAB is built.)*

---

## 2. Newly Deployed Backend Details

| Item | Observed Fact | Evidence |
|---|---|---|
| **Deployment URL** | `https://api.balkavach.tech` | `app_config.dart:18`, `balkavach-admin/lib/core/api.dart:9`, live HTTP probes |
| **Hosting & Proxy** | Ubuntu 24.04.5 LTS VPS (`189.72.152.112`), `nginx/1.24.0 (Ubuntu)`, systemd units (`/opt/balkavach/balkavach-backend`, `/etc/balkavach/backend.env`) | `servecmd.txt`, `deploy/systemd/*.service`, `Server` header |
| **Runtime & Dependencies** | Python 3.12, FastAPI `>=0.115,<1`, SQLAlchemy `>=2.0,<3`, Alembic `>=1.13,<2`, `psycopg[binary]`, `PyJWT`, `pwdlib[argon2]`, `redis`, `uvicorn[standard]` | `balkavach-backend/requirements.txt` |
| **Environment Config (names only)** | `DATABASE_URL`, `JWT_SECRET_KEY`, `CHILD_CREDENTIALS_ENCRYPTION_KEY`, `REDIS_URL`, `SMTP_*`, `CORS_ORIGINS`, `STORAGE_PROVIDER`, `S3_*`, `FCM_SERVICE_ACCOUNT_*`, `YOUTUBE_DATA_API_KEY`, `ENVIRONMENT`, `API_DOCS_ENABLED`, `CONSENT_ENFORCEMENT_ENABLED` | `balkavach-backend/app/core/config.py` (values never read/printed) |
| **Deployed Commit SHA** | **UNKNOWN** (no `/version` or commit endpoint in `app/main.py`) | `app/main.py` |
| **Frontend & Admin Alignment** | Both `balkavach-frontend` (`AppConfig.defaultApiBaseUrl`) and `balkavach-admin` (`kApiBaseUrl`) point to `https://api.balkavach.tech` | `app_config.dart:18`, `balkavach-admin/lib/core/api.dart:9` |

---

## 3. Deployment Health Evidence (Live Read-Only Probes)

| Endpoint | Status | Latency | Finding | Status |
|---|---|---|---|---|
| `GET /health` | `200` | 804.0 ms | `{"status":"ok"}` | **PASS** |
| `GET /ready` | `200` | 68.3 ms | `{"status":"ready"}` (PostgreSQL `SELECT 1` succeeded) | **PASS** |
| `GET /openapi.json` / `/docs` | `404` | 55.8 / 59.9 ms | Docs disabled in production | **PASS** |
| `GET /api/v1/app-config` | `200` | 465.2 ms | `parent_guardian_terms: "2026-10-draft"`, `maintenance.enabled: false` | **PASS** |
| `GET /privacy-policy`, `/terms` | `503` | 56.5 / 58.0 ms | Approval gate active (`approvals.json` absent) | **PASS** (gate) / **BLOCKED** (release) |
| `GET /contact` | `200` | 52.5 ms | Public contact page live (`Cache-Control: public, max-age=300`) | **PASS** |
| `GET /account-deletion` | `308` | 58.2 ms | Redirects to `/delete-account` | **PASS** |
| `GET /delete-account` | `200` | 56.2 ms | Public deletion form live with nonce CSP | **PASS** |
| `GET /api/v1/families`, `/admin/me`, `/settings/me` | `401` | 54–63 ms | `{"error":{"code":"http_error","message":"Authentication required"}}` | **PASS** |
| `POST /api/v1/auth/login` (`{}`) | `422` | — | Structured `validation_error` without stack trace | **PASS** |
| `OPTIONS /api/v1/app-config` (`Origin: https://evil.example`) | `400` | — | Rejected; no `Access-Control-Allow-Origin` returned | **PASS** |

---

## 4. Local vs. Deployed Commit Comparison

- **Local `HEAD`:** `e29da30` (`origin/main` pulled cleanly).
- **Working Tree:** Contains uncommitted Crashlytics (`lib/core/diagnostics/*`, `crash_reporting_card.dart`), app tour (`lib/features/guide/*`), legal/consent, and backend changes.
- **Deployed Code Inference:** Live `/contact` (`200`), `/account-deletion` (`308`), and `/delete-account` (`200`) prove the latest legal/deletion routes are deployed on `api.balkavach.tech`, whereas `/privacy-policy` and `/terms` remain `503` until `approvals.json` is added. Exact deployed commit SHA is **NOT TESTED** (no version endpoint).

---

## 5. Database & Migration Reconciliation

| Check | Status | Method / Evidence | Risk & Action |
|---|---|---|---|
| **Migration graph & head** | **PASS** | `alembic heads` → single head `0031_allow_account_delete_otp_purpose` (linear from `0001` through `0031`, merging `0015_*` at `0016`) | Low |
| **PostgreSQL connectivity** | **PASS** | Live `GET /ready` returned `200 {"status":"ready"}` | Low |
| **Production `alembic_version` & schema** | **NOT TESTED** | No read-only production `DATABASE_URL` available locally; `/delete-account` (`200`) and `/api/v1/app-config` (`200`) indicate compatible schema, but `0029`–`0031` table/constraint state on prod DB is unverified | **High** — verify `alembic current` read-only on VPS before any further release |
| **PostgreSQL RLS policies** | **PARTIAL** | `alembic/versions/*.py` contains **0** `ROW LEVEL SECURITY` / `CREATE POLICY` statements; tenant/family isolation is enforced in FastAPI dependencies & services | **Medium** — defense-in-depth RLS absent; rely on strict service-layer scoping |
| **Account deletion & consent schema** | **PASS (Code)** | `0030_account_deletion_jobs` and `0031_allow_account_delete_otp_purpose` present and tested in local unit tests | Verify `deletion-retry` systemd timer is active on VPS |

---

## 6. API Integration Matrix (Flutter ↔ Backend)

- **Client Configuration:** `apiDioProvider` (`api_client.dart`) uses `AppConfig.defaultApiBaseUrl` (`https://api.balkavach.tech`), 20s connect / 30s send / 45s receive timeouts, `LocaleInterceptor`, `AuthInterceptor` (with refresh), and `RedactingLogInterceptor`.
- **Route Parity:** `balkavach-backend/app/api/router.py` mounts `auth`, `admin`, `admin_manage`, `app_config`, `families`, `educational_content`, `learning_gate`, `tasks`, `reviews`, `progress`, `rewards`, `notifications`, `uploads`, `settings`, `companion`, `quizzes`, `videos`, `video_access`, `play_tickets`, and `daily_missions` under `/api/v1`, plus `pages_router` (`/privacy-policy`, `/terms`, `/contact`, `/delete-account`, `/account-deletion`).
- **Authenticated Live Flow E2E:** **PARTIAL** — Unauthenticated contracts and `/app-config` verified live; full authenticated signup/upload/companion/mission flows verified in mocked/unit Flutter tests (`3,142` passed) rather than live mutating production calls.

---

## 7. Authentication & Authorization Results

- **Unauthenticated Protection (Live):** `GET /api/v1/families`, `GET /api/v1/admin/me`, `GET /api/v1/settings/me` all return `401` (`PASS`).
- **Role & Family Boundaries:** Enforced in `app/core/dependencies.py` and `test_authorization_boundaries.py` (`PASS` in pytest). Child-mode route guards and `CrashReportingConsentController` non-parent refusal verified in Flutter tests (`PASS`).
- **Admin Role Gate (`balkavach-admin`):** `SessionController.signIn` (`session.dart:67-74`) rejects non-`admin`/`staff` roles client-side in addition to server `/api/v1/admin/me` enforcement (`PASS`).

---

## 8. Firebase & FCM Results

- **Config Consistency:** `google-services.json` and `lib/firebase_options.dart` both match project `balkavach-vk` (`944002524542`), package `com.balkavach.balkavach_app`, App ID `1:944002524542:android:c1873f042866f4b0e03f2f` (`PASS`).
- **Single Initialization:** `Firebase.initializeApp()` is called only in `lib/core/push/push_token_source.dart:105` (`PASS`).
- **FCM Regression:** Automated FCM tests (`push_registration_test.dart`, `local_notifications_test.dart`, `notification_center_test.dart`) pass (`PASS`). Live server-to-device push delivery after consent changes is **NOT TESTED** (procedure documented; do not push to real child accounts).

---

## 9. Crashlytics Verification

- **On-Device (`22041219I`, Android 14, Build `9001`, `BALKAVACH_CRASH_TEST=true`):**
  - Controlled non-fatal (`StateError`, `reason: test_non_fatal`) kept the app open, displayed *"Test non-fatal report recorded."*, persisted locally, and on restart enqueued `6B0E5B690052000179ECA633AA1F6BF7` to `DataTransport` and deleted the local report file (`PASS`).
  - Consent ON/OFF persistence across force-stop + restart and revocation (`Crashlytics automatic data collection DISABLED by API.`) verified via Logcat (`PASS`).
- **Firebase Console:** Fatal test crash (`build 9001`, `build_mode=debug`, `crash_environment=test`) confirmed by the owner (`PASS`). Non-fatal `StateError` (`build 9001`, `crash_environment=test`, `flutter_error_reason=thrown test_non_fatal`) confirmed by the owner's Firebase Console screenshot (`PASS — Firebase Console verified`). That a search for DataTransport report ID `6B0E5B690052000179ECA633AA1F6BF7` found nothing does not change this: the Console event itself is the evidence.
- **Production Safety & Privacy:** `AndroidManifest.xml` sets `firebase_crashlytics_collection_enabled="false"`; `AppPreferences` defaults `diagnostics.crash_reporting_enabled` to `false`; `firebase_analytics` and `setUserIdentifier` are absent; `SanitizedError` + `redactDiagnostic()` strip PII; test buttons are compile-time gated behind `BALKAVACH_CRASH_TEST=true` (`PASS`).

---

## 10. Privacy & Account Deletion Findings

- **Privacy Policy Contradiction (FAIL — Critical):** `balkavach-backend/app/content/legal/privacy_policy.md:44` claims *"no advertising, analytics or crash-reporting software"*. Proposed wording is prepared in [crashlytics-legal-disclosure-proposal.md](file:///c:/Users/PC/BALKAVACH-AI-----APP/docs/release/crashlytics-legal-disclosure-proposal.md) (**not published, not approved**).
- **Account Deletion (PASS locally / PARTIAL in prod):** Public `/delete-account` (`200`) and `/account-deletion` (`308`) are live; `test_public_delete_and_consent.py` and `test_consent_enforcement.py` pass locally. Production `balkavach-deletion-retry` systemd timer execution is **NOT TESTED**.

---

## 11. Security Findings

- **Live Security Headers & CORS:** `HSTS`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `CSP: default-src 'none'; frame-ancestors 'none'` (nonce-based on HTML pages), and strict CORS rejection verified (`PASS`).
- **Error Handling:** No internal stack traces or secrets exposed in `401`/`404`/`422` responses (`PASS`).
- **Database RLS:** No PostgreSQL RLS policies in migrations; relies on application-layer scoping (**Medium**).

---

## 12. Admin Panel Findings (`balkavach-admin`)

- **API & Auth:** Defaults to `https://api.balkavach.tech`, holds tokens in memory only, enforces `admin`/`staff` role + `/api/v1/admin/me` (`PASS`).
- **Tests & Build:** `flutter analyze` → `0` errors (`1` unused-element warning in `test/youtube_reviews_test.dart:298`); `flutter test` → **99 passed, 1 skipped** (`live_contract_test.dart`); `flutter build web --release` → **PASS** (`131.6s`).

---

## 13. Android & Google Play Readiness

- **App Config:** `com.balkavach.balkavach_app`, `version: 1.0.0+1`, `minSdk`/`targetSdk` from Flutter defaults, launcher icons and splash drawables present, `en`/`hi`/`gu` localizations complete (`PASS`).
- **Signing & R8:** `android/key.properties` exists; `app/build.gradle.kts` enforces release signing and applies `com.google.firebase.crashlytics` (`3.0.8`) for `uploadCrashlyticsMappingFileRelease` (`PASS` config).
- **Release AAB & Mapping Upload:** Signed AAB built 2026-12-01 11:55 and mapping identity verified; Firebase upload success **not evidenced** (no retained build log) — see §18.2. Not uploaded to Play.
- **Play Policy Blockers:** YouTube embed ads in child sessions (`B-05`), Play Data Safety updates (`Q-19`), and Families policy sign-off (`Q-17`) remain **BLOCKED**.

---

## 14. Automated Test Results

| Suite | Command | Result | Notes |
|---|---|---|---|
| **Frontend (`balkavach-frontend`)** | `flutter analyze` | Exit `1` (5 pre-existing `info` lints) | 0 errors/warnings; 0 issues in Crashlytics |
| **Frontend (`balkavach-frontend`)** | `flutter test -j 2` | **3,142 passed, 2 skipped, 0 failed** | Exit `0` |
| **Frontend (`balkavach-frontend`)** | `flutter build apk --debug` | **PASS** (`27.9s`) | Exit `0` |
| **Admin (`balkavach-admin`)** | `flutter analyze` | Exit `0` (`1` warning) | `test/youtube_reviews_test.dart:298` |
| **Admin (`balkavach-admin`)** | `flutter test` | **99 passed, 1 skipped, 0 failed** | `live_contract_test.dart` skipped |
| **Admin (`balkavach-admin`)** | `flutter build web --release` | **PASS** (`131.6s`) | Exit `0` |
| **Backend (`balkavach-backend`)** | `pytest -q` (full suite) | **1,360 passed, 19 failed, 451 skipped** | 451 Postgres tests skipped (no local PG); 19 pre-existing/working-tree failures across 6 files (`test_cli_seed_daily_missions.py`, `test_learn_watch_metering.py`, `test_mission_video_entitlements.py`, `test_notification_preferences.py`, `test_play_ticket_service.py`, `test_video_time_alerts.py`) |

---

## 15. Critical & High Blockers

| ID | Severity | Status | Evidence | Impact | Owner | Exact Remediation |
|---|---|---|---|---|---|---|
| **B-01 / R-20** | **Critical** | **BLOCKED** | `privacy_policy.md:44` vs `pubspec.yaml`; `/privacy-policy` & `/terms` return `503` | Contradictory disclosure; legal pages offline | Owner + Legal | Approve [crashlytics-legal-disclosure-proposal.md](file:///c:/Users/PC/BALKAVACH-AI-----APP/docs/release/crashlytics-legal-disclosure-proposal.md), resolve `Q-17`–`Q-20`, create `approvals.json`, publish |
| **B-05** | **Critical** | **BLOCKED** | YouTube embed in child sessions (`youtube_player_iframe`) | Play Families policy & Ads declaration risk | Owner + Legal | Obtain Play Families / YouTube API III.J confirmation |
| **B-10** | **High** | **NOT TESTED** | Prod DB `alembic_version` uninspected | Potential schema drift on `0029`–`0031` | Owner + DevOps | Run read-only `alembic current` on VPS |
| **B-13 / C-02** | **High** | **NOT TESTED** | Signed AAB not built; `6B0E5B690052000179ECA633AA1F6BF7` not checked in Console; live FCM post-consent not run | Unverified R8 symbolication & Console non-fatal | Developer + Owner | Confirm non-fatal in `balkavach-vk`, run live FCM test, build release AAB & check `uploadCrashlyticsMappingFileRelease` |
| **B-15** | **Medium** | **FAIL** | 19 backend pytest failures in local SQLite/fakeredis run | Regressions or stale test fixtures in backend | Developer | Triage the 6 failing test files against PostgreSQL |

---

## 16. Recommended Remediation Order & Final Release Decision

1. **Legal & Privacy (`B-01`, `B-02`, `Q-17`–`Q-20`, `B-05`):** Obtain legal approval on Crashlytics disclosure, retention period, DPDPA consent model, Play Data Safety, and YouTube Families compliance; populate `approvals.json` and verify `/privacy-policy` and `/terms` return `200`.
2. **Infrastructure & DB (`B-10`, `B-08`):** Confirm `alembic current` (`0031`) and `balkavach-deletion-retry` timer status on the VPS (`189.72.152.112`).
3. **Backend Test Triage (`B-15`):** Run the full backend pytest suite against PostgreSQL and resolve the 19 failing tests.
4. **Firebase Console & Release AAB (`C-02`, `B-13`):** Verify non-fatal `6B0E5B690052000179ECA633AA1F6BF7` in `balkavach-vk`, execute the live FCM test with a test parent account, and confirm `uploadCrashlyticsMappingFileRelease` in Firebase Console.

---

## 17. P0 Blocker Remediation Update (2026-12-01)

### A. Confirmed Fixes (Task 1 — Child-Session YouTube Advertising Guard)
- **Change:** Added `childYouTubeEmbedEnabledProvider = Provider<bool>((ref) => false)` and fail-closed `youtubeEmbedBuilderProvider` in [youtube_player_screen.dart](file:///c:/Users/PC/BALKAVACH-AI-----APP/balkavach-frontend/lib/features/learning/presentation/youtube_player_screen.dart). When `session == null || (session.isChild && !allowChild)`, `OfficialYouTubeEmbed` and `YoutubePlayerController` are **never constructed** across any child route (`/child/shorts`, `/child/watch`, `/child/videos/play`, `/child/learn/:itemId/play`), rendering localized `ChildYouTubeDisabledView` (`Key('child.youtube.disabled')`) in `en`/`hi`/`gu` ([app_en.arb](file:///c:/Users/PC/BALKAVACH-AI-----APP/balkavach-frontend/lib/l10n/app_en.arb), [app_hi.arb](file:///c:/Users/PC/BALKAVACH-AI-----APP/balkavach-frontend/lib/l10n/app_hi.arb), [app_gu.arb](file:///c:/Users/PC/BALKAVACH-AI-----APP/balkavach-frontend/lib/l10n/app_gu.arb)).
- **Regression tests:** Added [child_youtube_disabled_test.dart](file:///c:/Users/PC/BALKAVACH-AI-----APP/balkavach-frontend/test/features/child_youtube_disabled_test.dart) (`3` widget/router tests passing, proving direct screen and GoRouter navigation cannot bypass the guard).
- **Child-session compliance status:** **PARTIAL / MITIGATED** — YouTube embeds are now disabled by default in Child Mode; Play Console Ads declaration & legal confirmation (`B-05`) remain required before store submission.

### B. 19 Backend Test Failures Classified (Task 4) — *superseded by §18.4*

> Root causes below were re-investigated in §18.4. Two classifications were wrong: the 8 `test_notification_preferences.py` failures come from a new consent gate the fixture did not bypass, not from the environment; the 6 "stale allowance" failures were a frozen-clock vs real-clock date bug in the tests, plus one stale no-carry-over assertion.
1. **`tests/test_notification_preferences.py` (8 failures — Environment-dependent):** `RuntimeError: DATABASE_URL must be configured before loading database models` (`app/db/base.py:98`). Fix: run with isolated local PostgreSQL `TEST_DATABASE_URL` or mock session without triggering `app.db.base`.
2. **`tests/test_cli_seed_daily_missions.py::test_an_invalid_catalogue_is_reported_and_nothing_is_written` (1 failure — Test/CLI signature drift):** `TypeError: <lambda>() takes 0 positional arguments but 1 was given` (`app/cli.py:628` calls `_catalogue_missions(source)`). Fix: update monkeypatch in test to accept `source`.
3. **`tests/test_mission_video_entitlements.py` (4 failures — FakeQuery / entitlement test drift):** 3 `TypeError: Boolean value of this clause is not defined` in `FakeQuery.filter` (`test_mission_video_entitlements.py:127`) and 1 `expires_at` `None` assertion (`line 516`). Fix: run against PostgreSQL or update `FakeQuery`/entitlement test expectations.
4. **`tests/test_learn_watch_metering.py` (1), `tests/test_play_ticket_service.py` (4), `tests/test_video_time_alerts.py` (1) (6 failures — Stale allowance expectations):** Free daily video allowance behavior changed (`free_left=0` / `900s` default) while these 6 tests still assert old zero-allowance/15s-exhaustion rules. Fix: reconcile test fixtures with `video_entitlement_service.py` rules.

### C. Release Build & Mapping Verification (Task 6)
- **`flutter build appbundle --release`:** **PASS** (`393.0s`) — built `build\app\outputs\bundle\release\app-release.aab` (`74.7MB`), signed with `android/key.properties`.
- **R8 & Manifest:** `build/app/outputs/mapping/release/mapping.txt` generated (`True`); `build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml` confirmed `firebase_crashlytics_collection_enabled="false"`.
- **Updated Flutter Test Suite (`flutter test -j 2`):** **3,145 passed, 2 skipped, 0 failed** (exit `0`).

### D. Ordered Production Migration Plan (Read-Only Assessment, Task 3)
1. **Verify (read-only on VPS):** `ssh` to `189.72.152.112` → `alembic current` (confirm `0031_allow_account_delete_otp_purpose`) and inspect `pg_tables` / `account_deletion_jobs` / `auth_otp_challenges`.
2. **Backup:** Take a pre-change `pg_dump` snapshot if any migration is behind `0031`.
3. **Apply (only if behind and approved):** Run `alembic upgrade head` in a maintenance window, then verify `/ready` (`200`) and `/delete-account` (`200`).
4. **Rollback:** Restore pre-migration `pg_dump` or `alembic downgrade <prev_rev>` if schema issues arise.

*(Superseded by the fuller plan in §18.1.)*

---

## 18. Final Production Verification Phase (2026-12-01)

Scope: Tasks 1–6 of the final verification brief. No commits, pushes, deployments, production migrations, production SQL, Firebase changes, Play uploads or legal publication were made. Only local code/tests and this document changed.

### 18.0 Verification Status Matrix

Legend: **Implemented** = code exists · **Auto-verified** = automated tests pass locally · **Live-verified** = observed against `api.balkavach.tech` or the production DB · **Console-verified** = observed in Firebase Console (by the owner) · **Legal-blocked** = waiting on legal approval · **Not tested** = no evidence.

| Item | Implemented | Auto-verified | Live-verified | Console-verified | Legal-blocked | Not tested |
|---|---|---|---|---|---|---|
| Child YouTube embeds off (fail-closed), 4 child routes | ✅ | ✅ (6 tests) | — | — | Re-enabling is (B-05) | On-device check of a new build |
| Parent session still gets the embed (provider contract) | ✅ | ✅ | — | — | — | — |
| Crashlytics default-off (manifest + pref) | ✅ | ✅ | — | — | Disclosure (R-20, Q-17–Q-20) | — |
| Crashlytics fatal event (build 9001, test env) | ✅ | — | — | ✅ owner | — | — |
| Crashlytics non-fatal `StateError` (`thrown test_non_fatal`) | ✅ | — | — | ✅ owner screenshot | — | — |
| Signed release AAB + R8 mapping identity | ✅ | ✅ (hash/ID match, §18.2) | — | — | — | — |
| Crashlytics mapping **upload** for that AAB | ✅ (task wired) | — | — | — | — | ✅ no success log retained |
| Backend 19 failures | ✅ fixed | ✅ (SQLite run 0 failed) | — | — | — | — |
| Backend Postgres-gated suite (local isolated PG) | — | ⚠️ 1,793 pass / 36 fail, all 36 pre-existing at HEAD | — | — | — | — |
| Production Alembic revision `0031` | — | — | ⚠️ owner-observed only | — | — | ✅ not verified by this audit |
| Live FCM (registration, delivery, tap, refresh, consent) | ✅ | ✅ (unit/widget) | — | — | — | ✅ all live steps |
| Legal pages `/privacy-policy`, `/terms` | ✅ gate | ✅ | 503 (gate working) | — | ✅ | — |

### 18.1 Task 1 — Production Database Reconciliation

**Access:** None read-only. No production `DATABASE_URL` exists on this machine (only `.env.example`), and the VPS (`root@189.72.152.112`) needs an interactive password. Production `alembic_version` was therefore **not inspected by this audit**; the owner previously observed `0031`.

| Comparison | Result | Evidence |
|---|---|---|
| Local migration head | `0031_allow_account_delete_otp_purpose` (single head) | `alembic heads` |
| Migrations after 0031 in HEAD or working tree | **None** | `alembic/versions/` ends at 0031 |
| Owner-observed production revision | `0031` | Owner report (not re-verified) |
| Is prod behind the repo code? | **No, if the 0031 observation is accurate.** The deployed commit SHA is unknown (no version endpoint), but no commit in the repo needs a revision beyond 0031. | — |
| Runtime revision check | **None.** The app never compares `alembic_version` with its head; `/ready` only runs `SELECT 1`. A DB that falls behind would show as request-time 500/503, not as an unhealthy `/ready`. | `app/` grep, `app/main.py` |
| Local proof of the migration chain | Disposable PG (`127.0.0.1:55432/balkavach_test`) at `0031`, built from `tests/schema/reconstructed_baseline.sql` + 0001–0031 | `alembic_version` query |

**Schema the code expects but no migration creates.** The backend reflects tables at startup (automap), so these must already exist in production's original schema. They exist in neither the reconstructed baseline nor any migration:

| Table | Used by | If missing |
|---|---|---|
| `educational_content` | Learn listing, admin content CRUD (`educational_content.py`, `admin.py`, `admin_manage.py`) | Learn/admin endpoints fail |
| `video_collection_items` | Video collections | Collection endpoints fail |
| `video_watch_sessions` | Watch-session tracking | Metering paths fail |
| `video_play_tickets` | Play tickets (deferred) | Safe: guarded by `has_model()` + `VIDEO_PLAY_TICKETS_ENABLED=false` default |

**Objects to verify read-only (from 0029–0031):**
- `star_transactions` CHECK on `transaction_type` includes `'quiz_passed'` (0029).
- Table `account_deletion_jobs` with indexes `ix_account_deletion_jobs_status` and `ix_account_deletion_jobs_target` (0030).
- `auth_otp_challenges` purpose CHECK allows `('login','account_delete')` (0031).
- **RLS:** no migration creates `ROW LEVEL SECURITY` or `CREATE POLICY`. Expect zero policies; isolation is application-layer (§11).

**Ordered plan (owner/DevOps to execute; nothing here was run):**
1. **Read-only verification** (on the VPS, as a read-only DB role if one exists):
   ```sql
   SELECT version_num FROM alembic_version;
   SELECT to_regclass('public.account_deletion_jobs'), to_regclass('public.educational_content'),
          to_regclass('public.video_collection_items'), to_regclass('public.video_watch_sessions'),
          to_regclass('public.video_play_tickets');
   SELECT indexname FROM pg_indexes WHERE tablename = 'account_deletion_jobs';
   SELECT conname, pg_get_constraintdef(oid) FROM pg_constraint
    WHERE conrelid IN ('public.star_transactions'::regclass, 'public.auth_otp_challenges'::regclass) AND contype = 'c';
   SELECT schemaname, tablename, policyname FROM pg_policies;
   ```
   Also save a schema-only dump for the record: `pg_dump --schema-only --no-owner`.
2. **Decision gate:** if the revision is `0031` and all objects exist, **no migration is needed**: stop here and record the evidence. If it is behind, continue only with written approval.
3. **Backup** (only if migrating): full `pg_dump -Fc`, plus a Neon branch/snapshot if Neon is the host. Test-restore it into a scratch DB and note its size and checksum.
4. **Dry run:** restore the backup into a disposable DB and run `ALLOW_SCHEMA_MIGRATIONS=true alembic upgrade head` there first. Known hazards: 0022 fails if `redemption_requests.cancelled_at` already exists; 0029 failed locally on a constraint name.
5. **Apply** in a maintenance window: `alembic upgrade head` with the API stopped, then restart the API. It must restart, because automap reflects tables at boot.
6. **Verify:** re-run the step 1 queries; `GET /ready` returns 200; `GET /delete-account` returns 200; then a smoke test with a test parent account.
7. **Rollback:** prefer restoring the step 3 backup. `alembic downgrade` is the fallback, and it is lossy: 0030's downgrade drops `account_deletion_jobs`, and 0029/0031 downgrades fail if rows use the new values.

### 18.2 Task 2 — Release Crashlytics Mapping

| Check | Result | Evidence |
|---|---|---|
| `uploadCrashlyticsMappingFileRelease` exists | **PASS** | `gradlew :app:bundleRelease --dry-run --offline` lists `injectCrashlyticsMappingFileIdRelease → minifyReleaseWithR8 → uploadCrashlyticsMappingFileRelease → signReleaseBundle → bundleRelease` |
| Plugin applied for release | **PASS** | `android/app/build.gradle.kts:112-114` (inside the `google-services.json` guard); `settings.gradle.kts:24` pins `3.0.8` |
| Mapping matches the exact AAB | **PASS** | SHA-256 of `BUNDLE-METADATA/com.android.tools.build.obfuscation/proguard.map` in `app-release.aab` = `917e69d0…3ff1ff` = local `build/app/outputs/mapping/release/mapping.txt` |
| Mapping file ID baked into the AAB | **PASS** | `build/app/crashlytics/release/mappingFileId.txt` = `b5dba8f1fea2456095c20e55169bc593`, present in `base/resources.pb`. The debug placeholder (`000…0`) is absent. |
| AAB signed | **PASS** | `META-INF/BALKAVAC.SF` / `.RSA`; timestamps AAB 11:55:48, mapping 11:55:14 |
| Task executed successfully / Firebase accepted the upload | **NOT EVIDENCED** | The build console output was not kept. `build/app/crashlytics/release/.crashlytics-mappings-tmp/` is empty (modified 11:55:22, after R8), which is consistent with an upload-then-cleanup but is not proof. |
| Credentials / sensitive values exposed | **PASS** | `version_control_info` = `NO_SUPPORTED_VCS_FOUND` (no commit/repo data); `app-metadata.properties` has only AGP version; no keystore/password strings in `configuration.txt`; keystore values stay in `android/key.properties` (git-ignored) |

**Precise missing step:** keep the Gradle log of the release build that produces the AAB you will submit. Run `flutter build appbundle --release -v > release-build.log 2>&1` (or `gradlew :app:bundleRelease --console=plain --info`). Confirm the `:app:uploadCrashlyticsMappingFileRelease` task ran and logged a successful upload, then archive the log next to the AAB's SHA-256. If you rebuild, the mapping ID changes, so verify the AAB you actually submit. I did not re-run the task, because doing so uploads to Firebase.

**Related gap (Dart symbols):** the AAB was built without `--obfuscate --split-debug-info`, so Dart frames are readable, but native `libflutter`/`libapp` crashes need native symbols (`firebase crashlytics:symbols:upload`) to be symbolicated. Optional, and recorded for completeness.

### 18.3 Task 3 — Live FCM Verification

**Status: NOT TESTED (live).** The connected device (`22041219I`) has build `9001` (`versionName 1.0.0`, installed 2026-12-01 10:59, `POST_NOTIFICATIONS` granted). That is the debug crash-test build, not the release AAB, and it predates the child-YouTube change. No dedicated test-parent credentials are available, and creating one would mutate production. No server-side push can be triggered without the FCM service account on the VPS.

| Step | Status | Code-level evidence (not live) |
|---|---|---|
| Token registration with the deployed backend | NOT TESTED | `push_registration.dart` → `PUT /api/v1/notifications/devices` (`notifications.py:48`); `push_registration_test.dart` |
| Backend token persistence | NOT TESTED | `device_service`; `test_notification_preferences.py` (re-registration reactivates the token) — now passing |
| Notification delivery | NOT TESTED | `app/integrations/fcm.py:111-116` sends `notification` + `data` + Android `channel_id`, priority HIGH |
| Foreground handling | NOT TESTED | `push_token_source.dart:81` `FirebaseMessaging.onMessage` → local notification |
| Background handling | NOT TESTED | No `onBackgroundMessage`; relies on the system tray showing the `notification` payload (correct for this payload shape) |
| Tap navigation | NOT TESTED | `notification_open_source.dart:64,71` (`getInitialMessage`, `onMessageOpenedApp`) |
| Token refresh | NOT TESTED | `push_registration.dart:100` listens to `onTokenRefresh` |
| Crashlytics consent ON/OFF | NOT TESTED (live) | The consent controls only Crashlytics collection; `lib/core/diagnostics` records a `push_available` key but does not touch FCM registration |

**Procedure for the owner** (test parent only, never a real child account): install the release candidate, then sign in as the dedicated test parent. Confirm the device row appears in the backend (read-only query on `device_tokens`), then trigger a parent-directed event, e.g. a test child in the test family submitting a mission. Check the push arrives and its tap navigation with the app in foreground, in background and killed. Clear app data to force a new token, check the old token is deactivated and the new one registered, then repeat with Crashlytics consent ON and OFF.

### 18.4 Task 4 — Backend Test Failures (19 → 0)

All 19 reproduced on unmodified HEAD backend code before any edit (`pytest`, no test DB). For each failure the fix went into the side that was wrong; no assertion was deleted, no test skipped, no authorization check weakened.

| # | Test(s) | Root cause | Wrong side | Fix |
|---|---|---|---|---|
| 8 | `test_notification_preferences.py` (all 8) | Commit `2d92b5f` added a child-push consent gate (`push_service.py:337` → `consent_service.child_user_allowed`), which loads models via `consent_service.get_model`. The SQLite fixture did not patch it, so it reached the real DB loader (`DATABASE_URL must be configured`). | Test fixture | `world` fixture now calls the existing `tests.harness.bypass_consent_gates`, the helper built for push tests. The gate itself stays covered on PostgreSQL by `test_consent_enforcement.py::test_push_is_not_sent_to_children_without_consent`. |
| 1 | `test_cli_seed_daily_missions.py::test_an_invalid_catalogue_is_reported_and_nothing_is_written` | `a1d19f5` changed `_catalogue_missions()` to `_catalogue_missions(source)`; the stub still took no arguments. | Test stub | Stub accepts `source`; assertions unchanged. |
| 2 | `test_mission_video_entitlements.py` (allowance summary, chronological deduction) | The `FakeQuery` test double could not evaluate column-to-column filters (`consumed_seconds < granted_seconds`, added in `a1d19f5`), so it built a SQL clause and then asked for its boolean value. | Test double | `FakeQuery` compares two attributes of the same row, as SQL does. |
| 2 | `test_mission_video_entitlements.py` (midnight-expiry, crosses-midnight) | They asserted that mission time expires at local midnight. The code (since `a1d19f5`, kept in owner-approved `71e9c90`) sets `expires_at=None` and carries unused time forward (DEC-03), as `test_mission_approval_video_grant.py:144` and `test_video_recommendations_and_integrity.py:120` already assert. | Test expectation | Rewritten to assert carry-forward, keeping the local-date rollover and fresh free allowance checks. The stale "End-of-local-day expiration" docstring in `grant_mission_video_entitlement` was corrected (comment only). |
| 1 | `test_learn_watch_metering.py::test_zero_allowance_withholds_the_link_but_keeps_the_item` | **Date bomb.** `tests/video_world.py` freezes the clock at 2026-11-30 06:00 UTC (added `13d93ef`, 30 Nov 16:36), but `video_entitlement_service` read the real clock. From 1 Dec the service saw a new local day with a full free allowance. | Test fixture | The world fixture now freezes `datetime` in every service it patches (history, zones, entitlements, tickets). |
| 4 | `test_play_ticket_service.py` (no ticket without allowance, nothing charged before playback, parent approval extends, exhaustion) | Same date bomb: the test's `now_utc()` returned real time, while `make_child` seeded the usage row from the frozen clock, so there were two usage rows (`MultipleResultsFound`) and a fresh 900 s. | Test helper | `now_utc()` uses the world clock; unused `datetime` import removed. |
| 1 | `test_video_time_alerts.py::test_yesterdays_grant_has_expired` | It asserted no carry-over, contradicting DEC-03 and two other test files. | Test expectation | Rewritten as `test_unused_mission_time_from_an_earlier_day_carries_over` (30 s accepted, 5 s from the earlier grant, 895 s left, not exhausted). |

**Genuine product defects found: none, as measured against the code at the time.** Every failure came from test drift or a test clock bug. **Superseded by the owner decision of 2026-12-01 (§18.6, DEC-03 rejected):** carry-forward is now a rejected rule, so the code (`expires_at=None`, an allowance that ignores `expires_at`) is the wrong side. The two rewritten tests in `test_mission_video_entitlements.py`, `test_video_time_alerts.py::test_unused_mission_time_from_an_earlier_day_carries_over`, `test_mission_approval_video_grant.py:144` and `test_video_recommendations_and_integrity.py:120` all assert the rejected rule and must be flipped when daily expiry is restored.

**Results**
| Run | Before | After |
|---|---|---|
| `pytest tests` (no test DB, Postgres tests skip) | 1,360 passed / **19 failed** / 451 skipped | **1,379 passed / 0 failed** / 451 skipped |
| The 6 affected files | 110 passed / 19 failed | 129 passed / 0 failed |
| `testenv.py test` (isolated local PostgreSQL at 0031 + fakeredis) | — | **1,793 passed / 36 failed / 1 skipped** (12 m 34 s). The same 36 fail identically on an unmodified HEAD snapshot, so none come from this phase's changes. |

**The 36 Postgres-only failures (pre-existing, not part of the original 19, not fixed in this phase):**

| Count | Group | Cause | Wrong side |
|---|---|---|---|
| 9 | `test_api_admin` (2), `test_api_learning` (3), `test_video_timezone` (3), `test_flows_integration` playback heartbeat (1) | Tables `educational_content` / `video_watch_sessions` don't exist in the local test DB, because no migration creates them (see §18.1) | Test environment: the reconstructed baseline lacks production tables. Fix by adding test fixtures for them, or better, obtain the real `baseline.sql` |
| 12 | `test_parent_interest_management_pg` | `POST /videos/interests/request` was deliberately retired in `25e3708` (owner decision 2026-11-28: interests UI removed, no new notifications) | Test expectations (stale); should be rewritten to the retired contract, after the owner confirms |
| 1 | `test_parent_approval_postgres` (no migration 0013) | Now refused with `403 consent_required` before the expected `503`, because the consent gate runs first | Test expectation (gate order); confirm the intended order |
| 4 | `test_api_youtube` (watch history, age-band text, stale verification, discover-more) | Message reworded; watch-history, stale-hides and discover-more behaviour changed. Already listed as obsolete in the 2026-11-29 audit | Test expectations |
| 2 | `test_e2e_core_journey`, `test_flows_integration` (registration) | `NameError: login`; `'users' object has no attribute 'user'` | Test code bugs |
| 1 | `test_flows_integration` (approval awards once) | Expects fixed 10 stars, but the code pays the stars configured on the task (5) | Open product question (fixed vs task-configured reward) |
| 7 | achievements (2), admin category/preset (2), learning categories (1), progress report (1), parent-mode `device_label` (1) | Mixed: missing seed data (categories), and behaviour changes that need individual triage | Not triaged in this phase |

These don't change the release decision: none is an authorization or child-safety assertion that passes on HEAD and fails now. All need owner-prioritised follow-up (**B-17**).

### 18.5 Task 5 — Child Video Regression

| Check | Result | Evidence |
|---|---|---|
| No `YoutubePlayerController` in child mode | **PASS** | The controller is only built in `OfficialYouTubeEmbed.initState` (`youtube_player_screen.dart:226`), and `OfficialYouTubeEmbed` is only built by `youtubeEmbedBuilderProvider` (line 129), which returns `ChildYouTubeDisabledView` for child or unresolved sessions |
| No embed on the 4 routes | **PASS (auto)** | `child_youtube_disabled_test.dart`: direct screens + `GoRouter.go` for `/child/videos/play`, `/child/watch`, `/child/shorts`, `/child/learn/:itemId/play` |
| No direct-navigation bypass | **PASS** | All four routes redirect unless the navigation carries a typed `extra`; with one, the guard still applies. No other file constructs the embed or a web view |
| External YouTube links from child mode | **PASS** | `learning_screen.dart:274-286` blocks YouTube links for children; `video_actions.dart:47-53` refuses "leave app" links in child sessions |
| Parent experience | **PASS (auto)**, new tests | Parent session → `OfficialYouTubeEmbed`; child default → disabled view; only `childYouTubeEmbedEnabledProvider=true` re-enables. Note: parents have no video route (`route_guard.dart:37-52` holds parents in `/parent/*`), so no parent screen changed |
| Fallback localized & accessible | **PASS** | en/hi/gu strings are real translations (not English fallbacks); plain `Text` is readable by screen readers; scrolls at small sizes; decorative icon |
| Unrelated video/learning features | **PASS (auto)** | Full Flutter suite `flutter test -j 2`: **3,148 passed, 2 skipped, 0 failed** (3,145 + 3 new provider tests) |
| On-device check of a build containing the guard | **NOT TESTED** | The installed build `9001` predates the change |

**Product impact (for the owner, separate from legal):**
1. **No YouTube video can play anywhere in the app.** Every player route is under `/child`, and parents are routed away from `/child`. Feed, Shorts, Watch and curated YouTube items in Learn all show the fallback. Non-YouTube (hosted) Learn media still uses the native player.
2. **Earned video time can't be spent.** Missions still grant video seconds (225 s per mission, plus 900 s free per day) and the allowance UI still shows them.
3. **The fallback copy promises a path that doesn't exist.** It says "Ask a grown-up to watch this video with you", but a parent session has no player. The copy should change or a parent/co-watch path be added; that is a product decision, so the copy was left as it is.
4. **YouTube thumbnails and metadata are still listed** in the child feed (thumbnail images are fetched from YouTube's image servers).

**Legal questions (separate):**
- L-1: May the Families-policy declaration state "no ads" while YouTube embeds are off, and what written confirmation (Play Families / YouTube API ToS III.J) is needed before `childYouTubeEmbedEnabledProvider` may become `true`?
- L-2: Are YouTube thumbnail requests from child sessions a third-party data flow that the privacy policy or Data Safety form must disclose?
- L-3: If YouTube is re-enabled for parents only (a co-watch mode), does that satisfy the Families policy for a child-directed app?


### 18.6 Owner Decisions (recorded 2026-12-01)

| ID | Decision | Consequences / required work | Status |
|---|---|---|---|
| **DEC-03** | **Rejected** (implemented as B-18, §19): no unrestricted carry-forward. The previously approved daily expiry policy is kept: earned mission video time expires at the end of the family-local day, and the 900 s free allowance resets daily. | 1. `grant_mission_video_entitlement` must set `expires_at` to the end of the family-local day again (it sets `None` today, since `a1d19f5`). 2. `get_child_video_allowance_today` and consumption must count only unexpired entitlements (today they ignore `expires_at`). 3. Flip the 5 carry-forward tests listed in §18.4 back to expiry assertions. 4. **Production data:** rows granted with `expires_at=NULL` since `a1d19f5` stay spendable until handled. Options: treat NULL as expiring at the end of the `granted_at` local day (code-only, no data change), or backfill (a production data mutation that needs separate approval). Correct the docstring changed in §18.4. 5. Redeploy; no migration needed (the column already exists). | **Implemented locally (§19)** |
| **B-16** | **Approved for design:** a Parent Mode supervised-viewing product design, subject to legal review. **Child Mode YouTube embeds stay disabled** (`childYouTubeEmbedEnabledProvider=false`) until written legal approval. | Design only; no build yet. It must answer L-1–L-3 (§18.5) and address: a parent-session player route (none exists today); whether supervised viewing spends the child's earned video time; the fallback copy, which becomes accurate once the parent path exists; and the Play Families/Ads declaration. | **Recorded; design not started** |

### 18.7 Updated Blockers

| ID | Severity | Status | Next action |
|---|---|---|---|
| B-01 / R-20 | Critical | **BLOCKED (legal)** | Approve the Crashlytics disclosure, resolve Q-17–Q-20, publish the policy pages |
| B-05 | Critical | **MITIGATED in code, BLOCKED (legal)** for re-enable | Answer L-1–L-3; Play Ads/Families declaration |
| B-10 | High | **NOT TESTED** (owner-observed 0031) | Run the §18.1 step 1 queries read-only and record the output |
| B-13 | High | **PARTIAL** | AAB + mapping identity verified; keep the upload log (§18.2); live FCM (§18.3) |
| B-15 | Medium | **RESOLVED locally** (uncommitted); reopened in part by DEC-03 | Restore daily expiry (DEC-03 rejected) and flip the 5 carry-forward tests (§18.6) |
| B-16 | High (product) | **DECIDED; design not started** | Parent Mode supervised viewing, subject to legal review; Child Mode embeds stay off until written approval (§18.6) |
| B-18 | High | **IMPLEMENTED + auto-verified locally; core pushed in `c471962`; deployment unverified (no version endpoint)** | Deploy when approved; run `python -m app.cli video-expiry-report` read-only on production first (§19) |
| B-17 | Medium | **OPEN (pre-existing)** | Triage and fix the 36 Postgres-only failures (§18.4); obtain production `baseline.sql` |
| C-02 | — | **CLOSED** | Non-fatal Console verified by the owner |

**FINAL RELEASE DECISION: `NO-GO`.** Still open: legal approval of the privacy and Crashlytics disclosures (B-01), legal approval of Parent Mode supervised viewing and of any Child Mode re-enable (B-05, B-16), deploying the daily video-time expiry (B-18), read-only confirmation of the production schema (B-10), retained evidence of the mapping upload, and live FCM verification (B-13).


---

## 19. B-18 — Daily Video-Time Expiry Restored (2026-12-01)

Owner authorisation: implementation and isolated testing. I deployed nothing and read or changed no production data. Whether the owner has redeployed `c471962` is unknown (no version endpoint).

> **Commit note.** The owner's commit `c471962` ("okay", 13:06, pushed to `origin/main`) captured the B-18 core mid-session: the service and playback changes, the flipped tests and the first 23 new tests. That snapshot's backend suite passes; the only failures are 3 fixture tests that need the Flutter folder, which the backend-only check did not include. **Still uncommitted:** the read-only `video-expiry-report` command and its test, one docstring paragraph, and the `NOT NULL` diagnostic test change. Pushing is not deploying: production changes only when the API is redeployed from that commit.

### 19.1 Previous vs New Behaviour

| Aspect | Before (since `a1d19f5`, 25 Nov) | After (B-18) |
|---|---|---|
| New mission grant | `expires_at = NULL` (DEC-03 carry-forward) | `expires_at` = end of the family-local calendar day of the grant (UTC, stored) |
| Allowance (`get_child_video_allowance_today`) | All active, unspent grants counted, whatever their age | Only grants still inside their grant day; `now == expiry` is already expired |
| Consumption (`consume_video_allowance`) | Charged any active grant, oldest first | Charges only unexpired grants (locked `FOR UPDATE`); expired grants are never charged or revived |
| Playback sessions (`video_access_service`) | A NULL `expires_at` on a mission grant meant "never expires" | Mission grants use the daily rule (stored or derived); reward-redemption entitlements keep their own rule (NULL = no expiry) |
| Legacy rows (`expires_at NULL`) | Spendable indefinitely | Expire at the end of the local day of `granted_at`; derived on read, **never written** |
| Free 900 s/day, 225 s/mission, daily cap, idempotency, repeat-once-per-day | — | **Unchanged** |

### 19.2 Time-Zone Source and Expiry Calculation

- **Authoritative zone:** `family_settings.mission_settings["timezone"]` (IANA name), via `timezone_service.family_timezone_name`; UTC when unset or invalid. Only a parent can change it (`PATCH /settings/families/{id}`, `require_parent`). The app fills it once from the parent's phone if empty. The server never reads a child's device zone or the server's own zone.
- **Calculation:** `end_of_local_day_utc_naive(zone, granted_at)` takes the local calendar date of the grant instant and returns the zone's real next midnight converted to UTC, via `local_day_bounds_utc_naive`. A 23-hour spring-forward day and a 25-hour fall-back day are handled by `zoneinfo`.
- **Determinism:** new grants store this instant once, at grant time. A later zone change cannot move it (tested), and device clock or zone changes have no effect because all times are server time.
- **Late/offline reports:** the server charges on its own clock. A report after midnight cannot spend yesterday's grant, and offline time across midnight is not charged. Play tickets already charge only the seconds before family-local midnight and then expire. The app pauses playback when reports fail (`PlaybackVerdict.offline`, `TicketStop.offline`), so no unverified offline playback exists.

### 19.3 Legacy Grants (expires_at NULL)

- **Derived** as the end of the local day of `granted_at` (or `valid_from`), in the family's **current** zone. The zone in force at grant time was never stored, so this cannot be reconstructed exactly; whatever the zone, the derived expiry is at most one local day after the grant, so no grant is extended beyond one local day.
- A row with neither timestamp is **treated as expired** (fail closed).
- **No writes:** allowance, consumption and playback never store a derived expiry or flip `status` on legacy rows (tested).
- **Reporting the unknown-zone cases:** new read-only command `python -m app.cli video-expiry-report`. It runs in a database-enforced read-only transaction and prints counts only: legacy grants, how many use a configured zone vs the UTC fallback ("zone not established"), grants with no timestamp, and how many are still spendable now. **Recommended before deploying:** run it on the VPS and record the output.

### 19.4 Files Changed

| File | Change |
|---|---|
| `balkavach-backend/app/services/video_entitlement_service.py` | Daily-expiry helpers (`as_utc_naive`, `end_of_local_day_utc_naive`, `mission_grant_expiry`, `mission_grant_is_spendable`, `entitlement_expiry_for_playback`, `_spendable_mission_grants`, `legacy_expiry_report`); grant stores `expires_at=end`; allowance and consumption use only spendable grants; docstrings |
| `balkavach-backend/app/services/video_access_service.py` | Session resume, start and heartbeat use the effective expiry; derived expiry never persisted (`_mark_expired`) |
| `balkavach-backend/app/cli.py` | Read-only `video-expiry-report` command |
| `balkavach-backend/tests/test_video_daily_expiry.py` | **New**, 24 tests |
| `tests/test_mission_video_entitlements.py`, `test_mission_approval_video_grant.py`, `test_video_recommendations_and_integrity.py`, `test_video_time_alerts.py` | 6 carry-forward assertions flipped back to expiry (same scenarios, opposite rule) |
| `tests/test_parent_approval_postgres.py` | The `expires_at NOT NULL` failure-signature case is no longer possible; replaced by a positive test that approval succeeds and stores an expiry under that rule |

Flutter: **no code change needed.** The allowance comes from the server, the app has no carry-over wording, and offline playback is already fail-closed.

### 19.5 Tests and Results

New tests (`test_video_daily_expiry.py`, 24) cover:
- grants just before midnight, just after midnight, and expiry exactly at midnight;
- Kolkata, New York and UTC families, and a family with no zone set;
- the DST spring-forward (23 h) and fall-back (25 h, two 01:30s) days;
- a zone change after the grant, and an expired grant never being renewed;
- an offline report after midnight, no ticket from an expired grant, and a ticket across midnight charging 20 s only;
- legacy grants: today's still usable then expiring, an earlier day's not extended, missing timestamps failing closed, aware PostgreSQL timestamps;
- playback authorisation for mission vs redemption entitlements, and derived expiry never being written;
- parent→child and child→parent endpoint refusals (403), and the child endpoint after expiry;
- the read-only legacy report, including the CLI.

| Run | Result |
|---|---|
| Backend, no test DB (`pytest tests`) | **1,402 passed / 0 failed / 451 skipped** (before the 24th test, the report test, was added; it passes) |
| Backend, isolated local PostgreSQL (`testenv.py test`) | 1,815 passed / 37 failed. 36 = the pre-existing §18.4 baseline; 1 new = the stale `expires_at NOT NULL` diagnostic, now replaced (file re-run: 29 passed, only the baseline failure left) |
| Pushed commit `c471962` snapshot (backend only) | 1,398 passed; 3 failures are Flutter-fixture tests that need the frontend folder |
| Flutter video/allowance/learning/shorts suites (21 files) | **392 passed, 0 failed** |

### 19.6 Production Migration Requirements

- **No schema migration.** `video_access_entitlements.expires_at` already exists (0013).
- **No data migration and no backfill.** Legacy rows stay as they are; their expiry is derived at read time.
- **Deploy:** redeploy the API from a commit containing B-18 and restart it. Do this only with deployment approval, and run `video-expiry-report` before and after.
- **User-visible effect at deploy:** any unused mission time from earlier days disappears from children's balances immediately. Today's grants stay usable until local midnight. Consider telling parents.
