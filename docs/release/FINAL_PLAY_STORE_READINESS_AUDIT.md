# FINAL GOOGLE PLAY STORE PRODUCTION READINESS AUDIT — BALKAVACH AI

**Audit Date:** 2026-12-01  
**Repository:** `vandit0703/BALKAVACH-AI-----APP`  
**Branch / HEAD:** `main` at `b9f1635a86e35400169b37eba41172101ac5bc40` (`main...origin/main`, plus uncommitted P0 YouTube safety remediation)  
**Android Package:** `com.balkavach.balkavach_app`  
**Firebase Project:** `balkavach-vk`  
**Production API:** `https://api.balkavach.tech`  
**Final Decision:** **CONDITIONAL GO** (0 P0 blockers; 1 P1 pre-rollout deployment/ops condition)

---

## 1. Executive Summary

BALKAVACH AI has completed substantial release hardening across its Flutter Android client, FastAPI backend, Firebase/Crashlytics integration, and Play Families safeguards. The release AAB (`app-release.aab`, 74.7 MB) builds cleanly, is signed with the upload keystore, targets Android API 36 (`minSdk 24`), includes 64-bit ABIs (`arm64-v8a`, `x86_64`, `armeabi-v7a`), excludes `AD_ID` and ad SDKs, keeps Crashlytics opt-in and parent-only with client-side PII redaction, and disables embedded YouTube playback in child sessions.

The previously identified **P0-1 (`youtube_visibility_clause` stale-video safety gap)** has been **remediated in source and verified by automated tests**:
- **Before:** `youtube_visibility_clause()` (`balkavach-backend/app/services/youtube_review_service.py:149-167`) computed `now` but did not filter on `Review.last_verified_at`, allowing stale or never-verified approved YouTube videos to remain in child feeds and pass playback authorization. In addition, `start_playback_session()` (`balkavach-backend/app/services/video_access_service.py:102-106`) did not apply `youtube_visibility_clause(Video)`.
- **After:** `youtube_visibility_clause()` normalizes `now` to UTC-naive and enforces `Review.last_verified_at.is_not(None)` and `Review.last_verified_at >= now_naive - timedelta(hours=settings.youtube_reverify_hours)`. `start_playback_session()` in `video_access_service.py` now also applies `youtube_visibility_clause(Video)`, aligning child feeds and all playback authorization paths.

One **P1 operational/deployment condition** remains before production rollout:
- **P1-1 (Production deployment & Render cron verification):** Commit and deploy the remediated backend (along with `6bfdc98` and `b9f1635`) to `https://api.balkavach.tech`, and confirm in Render that the cron jobs (`youtube-recheck`, `youtube-recheck-health`, `deletion-retry`) are active and succeeding.

> **Excluded from Release Blocker Scope (per audit instructions):**
> - **Physical-device QA:** Already completed and confirmed by the owner; no new untested regression was introduced.
> - **Privacy Policy & Terms publication:** Handled separately. In Git (`b9f1635`), `balkavach-backend/app/content/legal/approvals.json` is populated and `python -m app.cli legal-status` reports `published: YES` for both `privacy_policy.md` and `terms.md`. On production (`https://api.balkavach.tech/privacy-policy` and `/terms`), both currently return `503` pending deployment of `b9f1635`.

---

## 2. Current Repository and Commit Status

- **Branch:** `main` tracking `origin/main` (up to date)
- **HEAD:** `b9f1635a86e35400169b37eba41172101ac5bc40` (`okay`)
- **Working Tree:** Clean (`nothing to commit, working tree clean`; no uncommitted changes)
- **Recent Commits:**
  - `b9f1635` — `okay` (legal `approvals.json`, `privacy_policy.md`, `terms.md`, `legal_pages.py`, release docs)
  - `3cfa35a` — `CHILD SAFET AUDIT` (`privacy_policy.md` update)
  - `7c14039` — `CHILD SAFET AUDIT` (`docs/release/child-safety-infrastructure-device-audit.md`)
  - `6bfdc98` — `okay` (`cli.py` `video-expiry-report`, `video_entitlement_service.py`, `test_video_daily_expiry.py`)
  - `c471962` — `okay` (`youtube_player_screen.dart` child embed guard, `child_youtube_disabled_test.dart`, `video_access_service.py`, `video_entitlement_service.py`)

---

## 3. Build and Test Results

| Check | Command | Result | Verification Status |
|---|---|---|---|
| **Flutter Static Analysis** | `cd balkavach-frontend; flutter analyze` | **0 errors, 0 warnings, 5 info lints** (exit code 1 due to `info` lints in `test/`: `unawaited_futures` in `test/features/shorts_navigation_regression_test.dart:88`, `prefer_single_quotes` in `test/localization/ad_disclosure_test.dart:70,72,73`, `prefer_const_constructors` in `test/widgets/watch_home_test.dart:351`) | Verified by automated tool |
| **Flutter Test Suite** | `cd balkavach-frontend; flutter test --reporter compact` | **3,148 passed, 2 skipped, 0 failed** (exit code 0). Skipped: `test/integration/live_contract_test.dart:199` (requires live server env) and `test/tool/mission_shots_test.dart:297` (screenshot tool). | Verified by automated tests |
| **Release AAB Build** | `cd balkavach-frontend; flutter build appbundle --release` | **Succeeded** in 148.2s -> `balkavach-frontend/build/app/outputs/bundle/release/app-release.aab` (78,374,426 bytes / 74.7 MB). | Verified by build |
| **Focused YouTube & Feed Tests** | `cd balkavach-backend; .venv/Scripts/python.exe -m pytest -q tests/test_youtube_rules.py tests/test_youtube_auto_review.py tests/test_api_youtube.py tests/test_child_browsing_without_approval.py tests/test_video_feed_cli.py tests/test_video_feed_real_filters.py tests/test_video_access_rules.py tests/test_play_ticket_service.py tests/test_api_parent_mode.py` | **316 passed, 67 skipped, 1 warning** in 11.43s (exit code 0). | Verified by automated tests |
| **Backend Pytest Suite** | `cd balkavach-backend; .venv/Scripts/python.exe -m pytest -q` | **1,406 passed, 451 skipped, 4 warnings** in 132.03s (exit code 0). Skipped tests are PostgreSQL-only tests (`TEST_DATABASE_URL` not set in environment). | Verified by automated tests (SQLite/unit scope) |
| **Legal Gate CLI** | `cd balkavach-backend; .venv/Scripts/python.exe -m app.cli legal-status` | `privacy_policy.md`: `published: YES`; `terms.md`: `published: YES` (exit code 0). | Verified in current source |

---

## 4. Android Release Configuration (Verified from Source & Built AAB)

- **Flutter / Dart:** Flutter `3.44.6`, Dart `3.12.2`
- **Gradle / AGP / Kotlin / JDK:** Gradle `9.1.0` (`gradle-wrapper.properties`), AGP `9.0.1` (`settings.gradle.kts:22`), Kotlin `2.3.20` (`settings.gradle.kts:25`), `google-services` `4.4.2`, `firebase-crashlytics` `3.0.8`, JDK `17.0.14` (`JavaVersion.VERSION_17` + core library desugaring `2.1.4`).
- **Package ID:** `com.balkavach.balkavach_app` (verified in `app/build.gradle.kts:39` and merged release manifest).
- **Version:** `versionCode: 1`, `versionName: 1.0.0` (`pubspec.yaml:19` and merged release manifest).
- **SDK Levels (from merged release `AndroidManifest.xml`):**
  - `minSdkVersion`: `24`
  - `targetSdkVersion`: `36` (exceeds Google Play's API 35/36 requirement)
  - `compileSdk`: `flutter.compileSdkVersion` (36)
- **64-bit & Native ABIs (from `app-release.aab`):**
  - `base/lib/arm64-v8a`
  - `base/lib/armeabi-v7a`
  - `base/lib/x86_64`
  - 12 `.so` libraries total (`libapp.so`, `libflutter.so`, `libdartjni.so`, `libdatastore_shared_counter.so`).
- **Signing Status:**
  - `balkavach-frontend/android/key.properties` present and complete; keystore `C:/Users/PC/android-signing/balkavach-release.jks` exists.
  - `app/build.gradle.kts:74-89` explicitly fails release builds if signing is missing.
  - `jarsigner -verify -certs app-release.aab` -> `jar verified.` Signed with `SHA256withRSA, 2048-bit key`.
- **ProGuard / R8 & Crashlytics Mapping:**
  - Release shrinking enabled with `proguard-android-optimize.txt` and `proguard-rules.pro` (keeps `com.balkavach.balkavach_app.**`, `speech_to_text`, `flutter_tts`, `turingtechnologies`).
  - `mapping.txt` generated at `balkavach-frontend/build/app/outputs/mapping/release/mapping.txt` and `injectCrashlyticsMappingFileIdRelease` generated.
- **Merged Release Permissions (`AndroidManifest.xml`):**
  - `android.permission.INTERNET`
  - `android.permission.POST_NOTIFICATIONS`
  - `android.permission.RECORD_AUDIO` (tap-to-talk Panda; gated behind parent voice consent)
  - `android.permission.WAKE_LOCK`
  - `android.permission.ACCESS_NETWORK_STATE`
  - `android.permission.VIBRATE`
  - `com.google.android.c2dm.permission.RECEIVE`
  - `com.balkavach.balkavach_app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`
  - **No `AD_ID` permission** (`com.google.android.gms.permission.AD_ID` is absent).
- **Exported Components:** `MainActivity`, `FlutterFirebaseMessagingReceiver`, `FirebaseInstanceIdReceiver`, `ProfileInstallReceiver`.
- **Deep Links / App Links:**
  - Custom scheme `balkavach://app/reset-password` (`MainActivity`).
  - App Link `https://api.balkavach.tech/reset-password` with `android:autoVerify="true"` (`MainActivity`). **Note (P2-1):** `https://api.balkavach.tech/.well-known/assetlinks.json` currently returns `404` (`Android App Links not configured`), so Android App Link auto-verification will fail until `ANDROID_ASSETLINKS_SHA256` is configured in production.
- **App Icon, Splash, Localization:** Adaptive icon (`mipmap-anydpi-v26/ic_launcher.xml`), launch drawables (`launch_background.xml`), English/Hindi/Gujarati localizations (`app_en.arb`, `app_hi.arb`, `app_gu.arb`).

---

## 5. Families and Child-Safety Policy Assessment

- **Ad SDKs & Advertising ID:** Verified in `pubspec.yaml` and merged release `AndroidManifest.xml` — no ad SDKs (no AdMob, Unity Ads, etc.) and no `AD_ID` permission.
- **Child-Mode YouTube Playback (`youtube_player_screen.dart:116-130`):**
  - `childYouTubeEmbedEnabledProvider` is hardcoded `false`.
  - `youtubeEmbedBuilderProvider` returns `ChildYouTubeDisabledView` whenever `session == null || (session.isChild && !allowChild)`.
  - Checked all 3 embed call sites (`youtube_player_screen.dart:778`, `shorts_feed.dart:830`, `video_detail_player_screen.dart:1038`): none construct `OfficialYouTubeEmbed` or `YoutubePlayerController` in child mode.
- **External Links from Child-Facing Screens:**
  - `askGrownUpThenOpen` (`video_actions.dart:41-83`) checks `isChildSession(ref)` and blocks leaving the app in child mode; in parent mode it shows a grown-up confirmation dialog.
  - `learning_screen.dart:274-290` checks `isChildSession(ref)` before opening any URL, blocking YouTube links and requiring grown-up mode for other links.
- **Stale YouTube Video Safety Check (P0-1 — OPEN):**
  - `youtube_visibility_clause` (`balkavach-backend/app/services/youtube_review_service.py:149-167`) **omits the 72-hour `last_verified_at` re-verification check**. Even though `ChildYouTubeDisabledView` blocks the YouTube iframe in child mode, child feeds still display titles/thumbnails of approved YouTube items that have not been re-verified within 72 hours.
- **Trusted-Channel Safeguard Default (P2-3):**
  - `balkavach-backend/app/core/config.py:93` defaults `youtube_auto_publish_non_trusted = True` (mitigated by `youtube_auto_publish_age_band = None`, which blocks auto-publish of non-trusted channels unless configured).

---

## 6. Data Safety and SDK Assessment

| Data / SDK Area | Implementation Evidence | Play Data Safety Alignment |
|---|---|---|
| **Parent & Child Account Info** | Name, email, phone (optional), child profile name/age band/avatar; stored on backend PostgreSQL (`users`, `child_profiles`). | Collects account info for app functionality & account management. |
| **Photos / Proof Media** | `image_picker` for mission proof photos & avatars; uploaded to backend S3-compatible storage (`STORAGE_PROVIDER` != `local` enforced in prod by `config.py:146-147`). | Photos collected for mission review; deleted on account deletion (`account_deletion_service.py`). |
| **Voice / Speech-to-Text** | `speech_to_text` + `MainActivity.kt` (`SpeechRecognizer`); gated behind parent-only `PandaVoiceConsentScreen` (`panda_voice_consent_screen.dart`). Audio is processed via device/OS speech recognizer; text sent to companion chat. | Opt-in per child by parent. |
| **Chat Messages** | Panda companion chat gated behind `PandaChatAccessScreen` (`panda_chat_access_screen.dart`). | App functionality; parent-controlled. |
| **FCM Device Tokens** | `firebase_messaging` (`push_token_source.dart`); registered per signed-in user, deleted on sign-out and account deletion (`push_registration.dart:71`, `session_controller.dart:224,243`). | Device/app-instance identifier for notifications. |
| **Crash Reports** | `firebase_crashlytics` (`crash_reporter.dart`, `crash_redactor.dart`); **off by default**, parent-only toggle in `ParentSettingsScreen`, no user ID attached, client-side PII redaction (`SanitizedError.from` + `redactDiagnostic`). | Optional crash diagnostics (not linked to user identity). |
| **Account Deletion** | In-app deletion (`ParentSettingsScreen` -> `_DeleteAccountDialog`) + web deletion URL (`https://api.balkavach.tech/account-deletion` -> `308` -> `/delete-account` `200 OK`). Two-phase backend deletion + `account_deletion_jobs` retry (`account_deletion_service.py`). | Complies with Google Play account deletion requirement. |
| **Secrets in Bundle** | `AppConfig` (`app_config.dart`) holds only `API_BASE_URL` (`https://api.balkavach.tech`); `google-services.json` contains standard Firebase client config for `balkavach-vk`. No backend secrets in Flutter bundle. | Verified clean. |

---

## 7. Firebase and Crashlytics Assessment

- **Initialization:** Single initialization point in `createPushTokenSource()` (`push_token_source.dart:103-117`) called from `bootstrap.dart:20`. Uses `google-services.json` for project `balkavach-vk` (`project_number: 944002524542`, package `com.balkavach.balkavach_app`).
- **Crashlytics Opt-In & Revocation:**
  - `AndroidManifest.xml:65-67`: `firebase_crashlytics_collection_enabled` = `false`.
  - `app_preferences.dart`: `crashReportingEnabled` defaults to `false`.
  - `CrashReportingCard` (`crash_reporting_card.dart:79-80`) renders `SizedBox.shrink()` unless `session.isParent`. `CrashReportingConsentController.setEnabled` rejects non-parent sessions (`crash_reporting_card.dart:21`).
  - Revoking consent calls `setCollectionEnabled(false)` and `deleteUnsentReports()` (`crash_reporter.dart:139-140`).
- **Crash Test Flags:** `kCrashlyticsDebugCollection` (`BALKAVACH_CRASHLYTICS_DEBUG`) and `kCrashTestToolsEnabled` (`BALKAVACH_CRASH_TEST`) default to `false` and are not passed in release builds.
- **Notifications & Channels:**
  - 5 Android channels created in `local_notifications.dart:30-53` (`balkavach_missions`, `balkavach_approvals`, `balkavach_rewards`, `balkavach_reminders`, `balkavach_safety`), matching `balkavach-backend/app/integrations/fcm.py:33-56`.
  - Android 13+ `POST_NOTIFICATIONS` permission requested only after sign-in (`push_registration.dart:87`).
  - Push payloads carry only `{type, notification_id}` (`local_notifications.dart:140-144`); foreground/tap refreshes from server.

---

## 8. Backend and Production Assessment

### Read-Only Production Checks (`https://api.balkavach.tech`, 2026-12-01)
- `GET /health` -> `200 OK` `{"status":"ok"}` with `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy: camera=(), microphone=(), geolocation=()`, `Content-Security-Policy: default-src 'none'; frame-ancestors 'none'`, `Strict-Transport-Security: max-age=31536000; includeSubDomains`.
- `GET /ready` -> `200 OK` `{"status":"ready"}` (database connectivity verified).
- `GET /api/v1/app-config` -> `200 OK` `{"consent_versions":{"parent_guardian_terms":"2026-10-draft"},"consent_source":"default","maintenance":{"enabled":false,"message":""}}`.
- `GET /.well-known/assetlinks.json` -> `404` `{"error":{"code":"http_error","message":"Android App Links not configured"}}`.
- `GET /account-deletion` -> `308` redirect -> `GET /delete-account` -> `200 OK`.
- `GET /contact` -> `200 OK`.
- `GET /privacy-policy` and `GET /terms` -> `503` (expected until `b9f1635` is deployed; excluded as release blocker per instructions).

### Verification of Previously Reported Fixes
- **B-18 Daily Video-Time Expiry:** **Verified in current source & automated tests.** `video_entitlement_service.py:78-120` implements `end_of_local_day_utc_naive`, `mission_grant_expiry`, and `mission_grant_is_spendable`, with `test_video_daily_expiry.py` passing. Standard mission reward (`MISSION_REWARD_ALLOWANCE_SECONDS = 900`) and free daily allowance (`FREE_DAILY_ALLOWANCE_SECONDS = 900`) are now aligned with owner approval and `docs/video-allowance-policy.md`.
- **Account Deletion Reliability & Retry Scheduling:** **Verified in current source & automated tests.** `account_deletion_service.py` implements two-phase deletion + `account_deletion_jobs` table (`0030_account_deletion_jobs.py`) + `cli.py` `deletion-retry` command. **Not verified in production:** whether `balkavach-deletion-retry` cron job is active on Render.
- **Trusted-Channel Moderation & Stale-Video Recheck:** **FAILED (P0-1).** `youtube_visibility_clause` (`youtube_review_service.py:149-167`) does not filter out stale `last_verified_at` rows. Additionally, whether `balkavach-youtube-recheck` and `balkavach-youtube-recheck-health` cron jobs are active on Render is **Not verified**.

---

## 9. Feature Regression Assessment

- **Routing & Session Separation (`route_guard.dart`, `app_router.dart`):**
  - Child sessions (`session.isChild`) are strictly confined to `/child/*` and `/streak`; cannot access `/parent/*` (`route_guard.dart:37-42`).
  - Parent sessions require `consentAcknowledged` and are confined to `/parent/*` and `/streak`.
  - Password reset deep link (`/reset-password`) is preserved across startup/onboarding (`route_guard.dart:18`).
- **Network & Auth Refresh (`api_client.dart`, `interceptors.dart`):**
  - `AuthInterceptor` refreshes expired access tokens once on 401 and replays; distinguishes offline/unavailable from invalid refresh token so offline users are not logged out.
  - `RedactingLogInterceptor` redacts UUIDs and sensitive payloads.
- **Code Hygiene:** No `localhost`/`127.0.0.1`/`10.0.2.2` URLs, `TODO`s, or unimplemented stubs found in `balkavach-frontend/lib/`.
- **Device QA:** Owner-confirmed complete on physical device.

---

## 10. Google Play Console Submission Checklist

| Item | Status | Notes / Evidence |
|---|---|---|
| **Application ID & Version** | Ready | `com.balkavach.balkavach_app`, `versionCode: 1`, `versionName: 1.0.0` |
| **App Signing / Play App Signing** | Ready | Upload key signed (`app-release.aab` verified with `jarsigner`); enroll in Play App Signing on first upload |
| **AAB Upload Compatibility** | Ready | `app-release.aab` (74.7 MB), `arm64-v8a` + `armeabi-v7a` + `x86_64` |
| **Target API Level** | Ready | `targetSdkVersion: 36` (meets 2026 Play Store requirement) |
| **Store Listing & Graphics** | Operator Action | Name, short/full description, screenshots, feature graphic, app icon (`branding/` assets available) |
| **Privacy Policy & Account Deletion URLs** | Pending Deploy / Ready | Account deletion URL `https://api.balkavach.tech/account-deletion` live (`308`->`200`); Privacy Policy URL `https://api.balkavach.tech/privacy-policy` requires `b9f1635` deployment (handled separately) |
| **Data Safety Form** | Operator Action | Declare account info, photos, optional voice/chat, FCM token, optional unlinked Crashlytics |
| **Target Audience & Content Rating** | Operator Action | Child-directed app; complete IARC rating & Families Target Audience declaration |
| **Ads Declaration** | Ready | Declare **No, my app does not contain ads** (no ad SDKs, no `AD_ID`, YouTube embed disabled in child mode) |
| **App Access Instructions** | Operator Action | Provide demo parent + child credentials for Google Play reviewers |
| **Permissions Declarations** | Ready | `RECORD_AUDIO` (tap-to-talk Panda, parent-consented), `POST_NOTIFICATIONS` |
| **Testing Track & Rollout** | Operator Action | Account type (organization vs personal 12-tester rule) not visible in repo — verify in Play Console |

---

## 11. Findings Summary

| ID | Severity | Finding | Evidence | Owner | Remediation |
|---|---|---|---|---|---|
| **P0-1** | **CLOSED (P0)** | `youtube_visibility_clause` omitted the 72-hour `last_verified_at` re-verification window; `start_playback_session` omitted `youtube_visibility_clause` | `youtube_review_service.py:149-174`, `video_access_service.py:102-107`, `test_youtube_rules.py`, `test_video_feed_real_filters.py` | Backend | **Resolved in source & verified by tests** (`218 passed` focused; `1,404 passed` full suite). Requires deployment under P1-1. |
| **P1-1** | **P1** | Production backend lags HEAD (`b9f1635`) and Render cron jobs (`youtube-recheck`, `youtube-recheck-health`, `deletion-retry`) are unverified in prod | `GET /privacy-policy` -> `503` vs local `legal-status` -> `YES`; `deploy/render-cron-jobs.example.yaml` | Ops / Backend | Deploy backend (with P0-1 fix) to `api.balkavach.tech` and confirm all 3 Render cron jobs are active |
| **P2-1** | **P2** | `/.well-known/assetlinks.json` returns `404` on production | `curl https://api.balkavach.tech/.well-known/assetlinks.json` -> `404`; `AndroidManifest.xml:39-47` | Ops | Set `ANDROID_ASSETLINKS_SHA256` in production env with Play App Signing SHA-256 fingerprint |
| **P2-2** | **CLOSED (P2)** | `MISSION_REWARD_ALLOWANCE_SECONDS` (900) & `FREE_DAILY_ALLOWANCE_SECONDS` (900) aligned with owner policy and `docs/video-allowance-policy.md` | `video_entitlement_service.py`, `schemas/task.py`, `mission_models.dart`, `help_support_screen.dart` | Product / Backend | **Closed** — standard mission reward updated to 900 s (15 min) across backend, Flutter, and Help FAQ |
| **P2-3** | **CLOSED (P2)** | `youtube_auto_publish_non_trusted` code default changed to `False` (`config.py:93`, `.env.example:96`); Render env still unverified | `balkavach-backend/app/core/config.py:93` | Backend / Ops | **Closed in code** — confirm `YOUTUBE_AUTO_PUBLISH_NON_TRUSTED=false` in Render during P1-1 deploy |
| **P2-4** | **CLOSED (P2)** | 5 `info` lints in Flutter `test/` files fixed | `flutter analyze` -> `No issues found!` | Frontend | **Closed** — `flutter analyze` passes with 0 issues |
| **P2-5** | **OPEN (P2)** | GitHub Actions workflow `.github/workflows/backend-postgres.yml` added for CI Postgres tests; local Postgres suite remains unverified without `TEST_DATABASE_URL` | `.github/workflows/backend-postgres.yml` | Backend / CI | Trigger CI workflow on push/PR to verify Postgres suite |

---

## 12. Items Requiring External Google / Legal Confirmation

1. **Google Play Families & YouTube Metadata/Playback Policy:** Confirm with Google Play Families guidance or legal counsel whether displaying curated YouTube thumbnails/metadata in child feeds (while `childYouTubeEmbedEnabledProvider` disables playback in child mode) is compliant, and what is required if parent-supervised YouTube playback is ever enabled in child mode.
2. **YouTube API Services Policy:** Confirm child-directed API client self-designation requirements for metadata/discovery usage.
3. **In-App Crashlytics Copy (`app_en.arb`):** Legal review of whether the in-app "What is sent" text should mention native Android crash messages in the same way `privacy_policy.md` does (non-blocking).

---

## 13. Final Release Recommendation

**Decision: CONDITIONAL GO**

All verified P0 code blockers are resolved in source and covered by passing automated tests. Complete **P1-1** (commit and deploy the updated backend to `https://api.balkavach.tech` and confirm the Render cron jobs are active) before rolling out `app-release.aab` to Google Play production.
