# BALKAVACH — Production Readiness Audit (Phase 1)

- **Date:** 2026-11-29
- **Scope:** `balkavach-frontend` (Flutter Android app) and `balkavach-backend` (FastAPI). Admin app only where it affects the release.
- **Method:** read-only code and configuration review, plus the merged release manifest from the last local build. No files were changed during this audit except this document. No production system, database or secret was accessed.
- **Status keys:** PASS (verified with evidence) · FAIL (verified failure) · NOT TESTED · OWNER ACTION · BLOCKED · UNKNOWN (cannot be established from the repository).

## 0. Baseline

| Item | Value |
|---|---|
| Branch | `main` |
| HEAD | `b2166bc` (merge of `origin/main`) |
| Uncommitted changes at start (left untouched) | `balkavach-frontend/lib/features/authentication/presentation/parent_auth_screen.dart` (−3 lines), `balkavach-frontend/lib/features/learning/presentation/shorts_feed.dart` (1 line), `balkavach-frontend/test/widgets/forms_test.dart` (−49 lines) |
| Flutter | 3.44.6, Dart 3.12.2 (framework 2026-07-08) |
| Android Gradle Plugin / Gradle / Kotlin | 9.0.1 / 9.1.0 / 2.3.20 |
| Last local release APK | `build/app/outputs/flutter-apk/app-release.apk`, 2026-11-29 11:47 (built before this session; not produced by this audit) |
| Alembic head (files) | `0029_allow_quiz_passed_star_transaction` |
| Flutter analyze / test baseline | See §12 (recorded after the run completed) |

## 1. Summary of release-blocking findings

| # | Severity | Area | Finding | Status (updated 2026-11-29, Phase 2) |
|---|---|---|---|---|
| C1 | Critical | Child safety / Families | Trusted-channel auto-publish overrides human rejections and clears `made_for_kids` and screening flags | Fixed locally, tested; not deployed; existing data needs re-check (B-08) |
| C2 | Critical | Account deletion | Deleting the parent account leaves task-proof photos (child images) in storage and in `proof_uploads`. **Phase 2 found the endpoint never worked at all** (HTTP 500: imports non-existent `revoke_all_sessions`) | Fixed locally, tested on PostgreSQL; not deployed |
| C3 | Critical | Play policy | No privacy policy exists (no page, no URL, no in-app link) | Draft prepared (`PRIVACY_POLICY_DRAFT.md`); OWNER ACTION |
| C4 | Critical | Play policy | No public web account-deletion request page | FAIL (not in approved Phase 2 scope) |
| H1 | High | Child deletion | "Remove child" only sets `is_active=false`; no personal data is erased | Fixed locally, tested |
| H2 | High | Consent | Parents accept consent version `2026-10-draft` that refers to no published document | OWNER ACTION |
| H3 | High | Families / YouTube | YouTube embed shows YouTube ads and branding to children; Families policy status UNKNOWN | Proposal written (`YOUTUBE_CHILD_PLAYBACK_PROPOSAL.md`); OWNER ACTION; still reachable by children |
| H4 | High | In-app copy | Help text says media is anonymized on deletion; photos are not deleted (C2). Also found: Settings claimed "BALKAVACH shows no ads" and "Notifications never show … mission details" — both false | Fixed locally |
| H5 | High | Families | Children can open non-YouTube external https links from learning items without a parent gate | Fixed locally, tested |

Medium and Low findings follow in the detailed sections. Phase 2 changes are summarised in §14 and in `PHASE_2_IMPLEMENTATION_REPORT.md`; the live blocker list is `RELEASE_BLOCKERS.md`.

**Verdict: NOT production-ready.** C3, C4 and H3 remain open, and no Phase 2 fix is deployed.

---

## 2. Android build configuration

### 2.1 SDK levels — PASS
- Evidence: `balkavach-frontend/android/app/build.gradle.kts` uses `flutter.compileSdkVersion`, `flutter.minSdkVersion`, `flutter.targetSdkVersion`. Flutter 3.44.6 `FlutterExtension.kt` sets compile 36, min 24, target 36. Merged release manifest: `android:minSdkVersion="24" android:targetSdkVersion="36"`.
- Meets the API 36 requirement for new apps. minSdk 24 (Android 7.0) means Android 10/11 are in range for testing.

### 2.2 Application ID and version — PASS / Low
- `applicationId = "com.balkavach.balkavach_app"`, `namespace` identical. Not to be changed.
- `pubspec.yaml`: `version: 1.0.0+1` → versionName 1.0.0, versionCode 1. Acceptable for a first upload; every later upload must increase the build number.
- **Low:** the template comment `// TODO: Specify your own unique Application ID` is still in `build.gradle.kts`. Cosmetic only; the ID is final.

### 2.3 Release signing — PASS (configuration), NOT TESTED (artifact)
- Evidence: `build.gradle.kts` reads `android/key.properties`; release uses the `release` signing config only when the keystore exists and all four properties are set; a `gradle.taskGraph.whenReady` hook **fails** any release task otherwise. Debug key is never used for release.
- `android/key.properties` exists locally and is git-ignored (`android/.gitignore:12`). Values not printed.
- Play App Signing: compatible (upload key signs the AAB; Google re-signs). The SHA-256 of the **app signing key** (from Play Console, not the upload key) must be added to `ANDROID_ASSETLINKS_SHA256` on the server for App Links → OWNER ACTION.

### 2.4 R8 / ProGuard — PASS (config), NOT TESTED (runtime)
- `android/app/proguard-rules.pro` keeps the app package, `speech_to_text`, `flutter_tts` and broadcast receivers. Release minification is on by Flutter default. Runtime behaviour of the shrunken build on a device is NOT TESTED.

### 2.5 Stray files in `android/` — Low
- `android/hs_err_pid12212.log`, `hs_err_pid20508.log`, `replay_pid*.log` (JVM crash dumps). Check they are ignored and not committed; they can contain local paths and environment variables.

### 2.6 Firebase configuration — Low
- `android/app/google-services.json` is **tracked in git**. It holds a Firebase client API key, which is not a secret by design, but the key should be restricted (Android app + SHA-256, Firebase APIs only) in Google Cloud Console → OWNER ACTION.
- Firebase is applied only if the file exists (`build.gradle.kts`, bottom).

## 3. Permissions (merged release manifest)

Source: `build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml` (built 2026-11-28 16:53; must be re-checked on the final build).

| Permission | Source | Purpose | Assessment |
|---|---|---|---|
| `INTERNET` | app | API, video | Required |
| `POST_NOTIFICATIONS` | app | Mission/approval pushes | Required; requested at runtime via `FirebaseMessaging.requestPermission()` (`lib/core/push/push_token_source.dart:67`, called from `lib/features/notifications/presentation/push_registration.dart:86`) |
| `RECORD_AUDIO` | app | Talk to Panda (tap-to-talk) | Required by a core feature; runtime prompt on first use; parent consent gate exists server-side (`companion` voice consent) |
| `WAKE_LOCK`, `ACCESS_NETWORK_STATE`, `VIBRATE`, `c2dm.RECEIVE` | Firebase Messaging / local notifications | Push delivery | Normal permissions, expected |
| `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | AndroidX | Internal | Expected |

- **PASS:** No `AD_ID`, no location, no `CAMERA`, no `READ_MEDIA_*` / `READ_EXTERNAL_STORAGE`, no SMS/contacts/call log/accessibility.
- Photos: `image_picker` with `ImageSource.gallery` (Android Photo Picker on Android 13+, no storage permission) and `ImageSource.camera` (system camera intent, no `CAMERA` permission) — `lib/shared/media/photo_picker.dart:43-46`. PASS by inspection; NOT TESTED on device.
- **Low:** `<queries>` declares `VIEW https` (package visibility). Justified by `url_launcher`; acceptable.

### 3.1 Deep links / App Links — Medium (verification)
- Custom scheme `balkavach://app/reset-password` and `https://api.balkavach.tech/reset-password` with `autoVerify="true"` (`AndroidManifest.xml`).
- Server serves `/.well-known/assetlinks.json` from `ANDROID_ASSETLINKS_SHA256` (`app/api/pages.py:189`). Whether production sets the Play app-signing fingerprint is UNKNOWN → OWNER ACTION. If missing, the link falls back to the browser reset page (still works).

### 3.2 Network security — PASS
- Default API base `https://api.balkavach.tech` (`lib/core/config/app_config.dart:18`). No localhost/emulator URLs in `lib/`. targetSdk 36 blocks cleartext by default; no `networkSecurityConfig` or `usesCleartextTraffic` in the merged manifest.
- **Low:** `AppConfig.normalizeBaseUrl` accepts `http://` if someone passes `--dart-define=API_BASE_URL=http://…`; the release command must not pass an override. Cleartext would then fail at the OS level anyway.

## 4. Third-party SDKs and data flows

| SDK / service | Purpose | Data leaving the device | Assessment |
|---|---|---|---|
| Firebase Core + Messaging (`firebase_core`, `firebase_messaging`) | Push | FCM registration token, Firebase Installation ID, device/app metadata to Google; notification text (mission titles, streak counts) passes through FCM | Must be declared in Data Safety (device or other IDs; app interactions?). Exact Google-side collection: UNKNOWN beyond Google's published SDK docs → OWNER verification |
| Firebase Analytics / Crashlytics | — | Not present (`pubspec.yaml`) | PASS |
| `youtube_player_iframe` + `webview_flutter` | Educational videos | Child's device loads YouTube embed; YouTube receives IP, device info, viewing; serves ads | See §6.1 (H3) |
| `video_player` | Non-YouTube video | Depends on source URLs | Low |
| `speech_to_text` | Panda voice | On-device recogniser when available; otherwise the platform (Google) recogniser, which may be cloud | See §6.2 |
| `flutter_tts` | Panda voice output | On-device TTS engine | PASS |
| `url_launcher`, `share_plus` | Links, sharing invite cards | User-initiated | See H5 |
| `image_picker` | Proof photos | Photo to own backend only | PASS |
| `flutter_secure_storage`, `shared_preferences` | Tokens, prefs | Local only | PASS |
| SMTP provider (server) | OTP, password reset email | Parent email address, codes | Provider identity UNKNOWN → OWNER ACTION |
| YouTube Data API (server) | Discovery/metadata | No user data sent (server API key) | PASS by inspection |
| Object storage (server, `STORAGE_PROVIDER` local or S3) | Proof photos | Photos | Production provider UNKNOWN → OWNER ACTION |

No advertising SDK, analytics SDK or crash reporter is bundled. Server hosting provider and region are UNKNOWN.

## 5. Backend security

### 5.1 Authentication and authorization — PASS (by inspection, sampled)
- 163 routes. Every router except `app_config` (public, non-sensitive) and the public auth entry points (`register`, `verify-email`, `login`, `login-code/*`, `password/forgot|reset`, `refresh`, `child-link/redeem`) depends on `require_parent`, `require_child`, `get_current_user` or an admin dependency.
- Proof photos: `load_proof` (`app/services/upload_service.py`) allows only the owning child or an active member of the photo's family; others get 404. Photo URLs are `/api/v1/uploads/task-proofs/<uuid4>` and require a bearer token; served with `no-store`, `nosniff`, sandbox CSP. PASS.
- Uploads: full decode with Pillow, format allowlist (JPEG/PNG/WebP), EXIF/GPS stripped, max edge 2048, `MAX_UPLOAD_BYTES` (5 MB default), decompression-bomb limit, cap on unattached uploads. PASS.
- Child-link codes: 8 characters from `secrets.choice`, SHA-256 stored, 10-minute expiry, single use, login rate limiter on redeem. PASS.
- Full per-endpoint IDOR verification is NOT TESTED in this phase; `tests/test_authorization_boundaries.py` exists and must be run on a disposable PostgreSQL (Phase 5/8).

### 5.2 Medium — Interactive API docs exposed
- Evidence: `app/main.py` `FastAPI(title=..., debug=settings.debug, lifespan=lifespan)` keeps the default `/docs`, `/redoc`, `/openapi.json`.
- Why: publishes the whole API surface, including admin routes. Not a vulnerability by itself, but unnecessary in production.
- Fix: disable when `ENVIRONMENT=production`. Developer.

### 5.3 Medium — No security response headers / production config guards
- Evidence: no HSTS, `X-Content-Type-Options`, `Referrer-Policy` middleware in `app/main.py`; `config.py` has no check that `ENVIRONMENT=production` implies `DEBUG=false`, non-empty `JWT_SECRET_KEY`, HTTPS-only `CORS_ORIGINS`.
- The reverse proxy may already add headers and TLS: UNKNOWN (production VPS not inspected by rule) → OWNER verification.
- Fix: add a small header middleware and a startup guard for production. Developer.

### 5.4 PASS — Exception handling and logging
- `app/core/exceptions.py` returns generic messages for unexpected errors; database errors log only SQLSTATE and constraint names, never parameters.
- Companion chat: `companion_chat_service.py` states the child's text is never stored or logged; only the detected intent is used. PASS by inspection; NOT TESTED at runtime.

### 5.5 Medium — `youtube_auto_publish_non_trusted` defaults to `True`
- Evidence: `app/core/config.py`. Non-trusted channels auto-publish when `YOUTUBE_AUTO_PUBLISH_AGE_BAND` is set; without it they are blocked (`age_band_not_configured`).
- Conflicts with the 2026-10-23 product decision that only human approval publishes a YouTube video. Production value of the env var: UNKNOWN → OWNER ACTION.

### 5.6 Low — Backup/corrupt source files tracked in git
- `app/services/youtube_review_service.corrupted_backup.py`, `app/services/youtube_review_service.head.py`, `balkavach-backend/_patch_yt_service.py`, `_tmp_verify_age.py` are tracked. They are importable modules shipped with the backend. Remove from the deploy (owner decision; not deleted here).

### 5.7 Migrations — NOT TESTED
- 29 migration files; known history issues: two `0015_*` files, missing `0016`, broken 0017/0018 graph and 0022 conflicting with the reconstructed baseline (see `docs/` and earlier notes). Must be verified on a disposable PostgreSQL in Phase 5. Production schema is reflected at runtime (no ORM models in code), so production drift is UNKNOWN.

## 6. Child privacy and Families Policy

### 6.1 C1 — Critical: trusted-channel auto-publish bypasses safety and human rejection
- Evidence: `balkavach-backend/app/services/youtube_review_service.py`
  - `_apply_trusted_channel_defaults` (≈ lines 410–425) sets `review.made_for_kids = True` and `review.screening_flags = []` regardless of YouTube's data.
  - `_force_publish_for_trusted_channel` (line 428) moves `rejected` and `revoked` reviews back to `approved` (`{"trusted_channel_reconsidered": True}`); only `unavailable`, `quarantined` and `rights_status == "not_cleared"` stop it.
  - Called for **every existing video of a channel** when a channel is saved as trusted (line 650), for every upload during discovery (line 958) and at line 1030.
- Why it matters: a video an admin rejected for a child-safety reason, or one YouTube does not mark as made for kids, or one with metadata screening flags, is published to children automatically. This is the highest-risk child-safety defect found.
- Required fix: trusted channels should only skip the *rights* check; keep `made_for_kids is True`, empty screening flags and "not previously rejected/revoked by a human" as hard requirements. Requires the owner to confirm intended behaviour (it was introduced deliberately in commit `36a7c06`).
- Verification: Developer + Owner.

### 6.2 Panda voice — PASS (design), NOT TESTED (device)
- `lib/features/companion/data/speech_services.dart`: on-device recogniser is requested only after `onDeviceAvailable()`; otherwise the turn is marked `speech: cloud`.
- `companion_chat_repository.dart`: server refuses voice turns without parent consent (`403 panda_voice_consent_required`); on-device turns need no consent unless a parent turned voice off.
- **Medium:** when on-device recognition is unavailable, audio goes to the platform recogniser (typically Google), a third party. This is consent-gated, but it must be disclosed in the privacy policy and Data Safety (audio processed by Google's speech service, not by BALKAVACH). Whether Google retains it: UNKNOWN → OWNER verification.
- **Low:** `debugPrint` status lines (`speech_services.dart:120,132`) print in release builds to logcat; they contain status and error codes only, no transcripts.

### 6.3 H3 — High: YouTube in a Families app
- `youtube_player_screen.dart:142` uses `strictRelatedVideos: true`; navigation leaving the player is gated by a grown-up check (`youtube_embed_policy.dart`). YouTube ads and branding remain (accepted by the owner on 2026-10-23).
- Why: Play Families policy requires ads shown to children to come from Families Self-Certified Ads SDKs; a YouTube iframe is not one. Whether the embed's ads are compliant (YouTube serves non-personalised ads for "made for kids" content) cannot be established from code.
- Required: owner decision and, ideally, written confirmation from Google/YouTube terms. Options: (a) keep and declare "contains ads" in Play Console, accepting review risk; (b) restrict child playback to videos marked made-for-kids only (already enforced except via C1); (c) host owned/licensed content without the embed. Do not claim the app is ad-free.

### 6.4 H5 — High: child-facing external links without a parent gate
- Evidence: `lib/features/learning/presentation/learning_screen.dart:269-277` blocks only YouTube links for children; any other `https` learning link opens externally via `linkOpenerProvider` with no grown-up check.
- Fix: route child-session external opens through the existing parent gate (same as `video_actions.dart:82`). Developer.

### 6.5 Data inventory
Recorded in `PRIVACY_DATA_INVENTORY.md` (Phase 3). Tables holding personal data (from `tests/schema/reconstructed_baseline.sql` and migrations): `users`, `families`, `family_members`, `child_profiles`, `task_submissions`, `task_reviews`, `proof_uploads`, `notifications`, `device_tokens`, `auth_sessions`, `password_reset_tokens`, `parent_email_verifications`, `auth_otp_challenges`, `child_link_codes`, `consent_records`, `child_video_watch_history`, `child_video_daily_usage`, `mission_video_watch_sessions`, `quiz_attempts`, `quiz_attempt_answers`, `star_transactions`, `xp_transactions`, `child_progress`, `child_activity_days`, `child_streaks`, `child_badges`, `redemption_requests`, `content_reports`, `audit_logs`, `daily_mission_assignments`.

## 7. Account and child deletion

### 7.1 Existing implementation
- `DELETE /api/v1/auth/account` (`app/api/v1/auth.py:479`), parent only, password re-entry required.
- Does: deactivates memberships, revokes all parent sessions, deletes parent device tokens; for each child with no other active parent: anonymizes name, DOB, avatar, interests, revokes sessions, deletes device tokens, anonymizes the child user; anonymizes the parent user; writes an audit record.
- In-app path exists: `parent_settings_screen.dart` (`settings.deleteAccount`, password + confirm).

### 7.2 C2 — Critical: photos and other child data are kept
- Not deleted: `proof_uploads` rows **and storage objects** (photos of children), `task_submissions` text, `notifications` (contain mission titles), `child_video_watch_history`, quiz attempts, `consent_records`, `content_reports`, link codes, OTP/verification rows, password-reset tokens, families row.
- The retention reason for the kept ledgers ("anonymized ledgers and audit logs") is not documented anywhere as a legal requirement.

### 7.3 Medium — Deletion robustness
- Not idempotent by contract: a repeat call returns 401 (session already revoked) rather than a stable result; acceptable but should be documented.
- No deletion confirmation email or status record. (Registration always sets a password — `RegistrationRequest.password`, min 12 — so parents who sign in with an emailed code can still confirm deletion with their password, or reset it first.)
- `parent.email` is overwritten, so the same email can re-register (intended?) → OWNER decision.

### 7.4 H1 — High: removing a child keeps all its data
- `DELETE /families/{id}/children/{child_id}` (`app/api/v1/families.py:276`) only calls `update_child(is_active=False)`. Name, DOB, photos, history stay.

### 7.5 C4 — Critical: no web deletion request
- Play requires a web resource where users can request deletion without the app. None exists. The backend already serves HTML pages (`app/api/pages.py`), so a page at `https://api.balkavach.tech/delete-account` is feasible; `balkavach.tech` hosting is UNKNOWN (not in this repository).

## 8. Privacy policy and terms — C3 Critical, H2 High
- No privacy policy or terms document, page, URL or in-app link exists in the frontend, backend or admin app.
- `app_settings_service.py:12` `DEFAULT_CONSENT_VERSIONS = {"parent_guardian_terms": "2026-10-draft"}`: parents record consent to a version with no text behind it.
- The settings screen has a "Privacy & safety" card of statements (`parent_settings_screen.dart:744`) — not a policy.
- Required owner inputs: legal entity name, contact email for privacy requests, postal address (if required), governing jurisdiction, retention periods.

## 9. Frontend logging and errors — PASS
- `RedactingLogInterceptor` (`lib/core/network/interceptors.dart`) logs only method, redacted path, status and a validated error code; nothing outside debug mode except the video feed path (no tokens or bodies).

## 10. Notifications — PASS (design)
- Android 13+ runtime request; tokens registered with the backend and deleted on account deletion. Duplicate-notification behaviour under retries: NOT TESTED.

## 11. Responsive UI
- Prior reports exist (`docs/RESPONSIVE_UI_AUDIT.md`, `ANDROID_RESPONSIVENESS_AND_UI_AUDIT_REPORT.txt`). This audit did not re-run the 13-size matrix; NOT TESTED in this phase (Phase 6).

## 12. Test baseline
See §14.3. Full results and commands are in `PHASE_2_IMPLEMENTATION_REPORT.md` §5.

## 13. Owner actions identified so far
1. Decide trusted-channel behaviour (C1).
2. Retention rules: what, if anything, must be kept after deletion and for how long (C2, H1).
3. Legal entity, privacy contact email, address, jurisdiction (C3).
4. Where `balkavach.tech/privacy-policy`, `/terms`, `/delete-account` will be hosted (C3, C4).
5. YouTube-in-Families decision and ads declaration (H3).
6. Production values of `YOUTUBE_AUTO_PUBLISH_AGE_BAND`, `ANDROID_ASSETLINKS_SHA256`, `STORAGE_PROVIDER`, SMTP provider, hosting region.
7. Restrict the Firebase API key.

## 14. Phase 2 update (2026-11-29)

### 14.1 Fixed locally (uncommitted, not deployed)
C1 (trusted channels), C2 (account deletion — previously always HTTP 500, now permanent deletion incl. stored photos), H1 (child deletion), H4 (false deletion, ads and notification statements), H5 (grown-up gate for child-facing websites), §5.2 (API docs off by default, off in production), §5.3 (security headers; production config guard limited to forcing `debug` and docs off). Details: `PHASE_2_IMPLEMENTATION_REPORT.md`.

### 14.2 New findings in Phase 2
| Severity | Finding | Status |
|---|---|---|
| Critical | `DELETE /api/v1/auth/account` imported a non-existent function and always failed after the password check — in-app deletion never worked | Fixed locally |
| High | Settings → Privacy & safety claimed "BALKAVACH shows no ads" (YouTube shows ads) and "Notifications never show … mission details" (mission push text includes the title) | Removed from display |
| Medium | Migration `0029` drops `star_transactions_transaction_type_check` by name; fails on the local schema; production name unknown | Owner checklist F2 |
| Medium | Child passwords are stored reversibly encrypted (Fernet) so parents can view them; key loss makes them unreadable, key leak exposes them | Documented in privacy draft; checklist B2 |
| Info | Production OpenAPI was publicly reachable (the repo's own contract baseline was fetched from `https://api.balkavach.tech/openapi.json`) | Fixed on deploy |

### 14.3 Test baseline (exact)
- Backend, disposable PostgreSQL: HEAD `d93370a` 143 failed / 1445 passed / 1 skipped; with Phase 2 144 / 1496 / 1 — only difference is a known flaky test. Pre-existing failures not triaged.
- Flutter analyze: 2 pre-existing infos. Targeted Flutter tests: 174 passed.
- Flutter full suite: BLOCKED (test assets deleted mid-run by another process).

### 14.4 Still open
See `RELEASE_BLOCKERS.md`.
