# BALKAVACH — Phase 2 Implementation & Compliance Audit Report

- **Date:** 2026-11-30
- **Branch / HEAD:** `main` @ `ef84076e2858aac9f3d5c865e26f97b0a39a8d2b` (plus local Phase 1 & Phase 2 changes; **nothing committed, pushed, or deployed**)
- **Scope:** Child safety, YouTube & third-party policy audit, Panda voice/speech & consent audit, child privacy & external interactions audit, third-party provider inventory.
- **Next Gate:** **STOP** — awaiting owner review and explicit approval before starting Phase 3.

---

## 1. Preserved Product Functionality Matrix

All existing product features remain intact and unmodified in behavior:

| Feature | Status | Verification Evidence |
|---|---|---|
| Child video feed & Shorts | **Preserved** | `youtube_player_screen.dart` untouched; no parent-only playback added |
| Existing YouTube iframe player & controls | **Preserved** | `OfficialYouTubeEmbed` (`youtube_player_iframe`) unchanged |
| Watch-time tracking & video-minute rewards | **Preserved** | No changes to watch-history or entitlement logic |
| Trusted-channel automatic publishing (eligible videos) | **Preserved & hardened** | `tests/test_trusted_channel_safety.py` (29/29 passed) |
| Missions, photo proof, stars, XP, badges, streaks, rewards | **Preserved** | Untouched in Phase 2 |
| Panda voice, speech recognition, & parental consent | **Preserved** | Backend `19/19` passed; Flutter `104/104` passed |
| English, Gujarati, Hindi & responsive layouts | **Preserved** | Untouched in Phase 2 |

---

## 2. YouTube Compliance & Advertising Findings

### Actual Implementation (`youtube_player_screen.dart`, `youtube_embed_policy.dart`)
- Uses `youtube_player_iframe` (`YoutubePlayerController`) with `YoutubePlayerParams(showControls: ..., showFullscreenButton: ..., strictRelatedVideos: true, playsInline: true)`.
- `strictRelatedVideos: true` restricts related videos (`rel=0`). Autoplay uses `loadVideoById` / `cueVideoById` with no playlist or auto-advance loop.
- `decidePlayerNavigation` intercepts main-frame navigations: external `https://` links (title, logo, related video, end screen, ad click) route to `onLeaveRequested` -> `askGrownUpThenOpen`, which **blocks navigation in child sessions** (`isChildSession(ref)`). Non-https/malformed URLs are blocked. Foreign video IDs reset to `config.videoId`.
- **Advertising:** The embed uses default `youtube.com` host and shows YouTube's own pre-roll/mid-roll/overlay ads. BALKAVACH has **no ad SDKs** in `pubspec.yaml`/`pubspec.lock` and no `AD_ID` permission, but it cannot disable or self-certify YouTube's own ads.

### Official Policy Check (Accessed 2026-11-30)
1. **Google Play Families Policies** ([`https://support.google.com/googleplay/android-developer/answer/9893335`](https://support.google.com/googleplay/android-developer/answer/9893335)) & **Families Self-Certified Ads SDK Policy** ([`https://support.google.com/googleplay/android-developer/answer/11186716`](https://support.google.com/googleplay/android-developer/answer/11186716), [`answer/12955712`](https://support.google.com/googleplay/android-developer/answer/12955712)):
   - Apps targeting children must serve ads exclusively from **Families Self-Certified Ads SDKs**.
   - **UNCONFIRMED:** Public Google documentation does not explicitly state whether an embedded YouTube IFrame player's own ads in a child-directed app are exempt or require a Families-certified SDK / ad-free alternative. **Do not declare the app compliant without written Google Play confirmation or legal review.**
2. **YouTube API Services Developer Policies — Section III.J (Child-Directed API Clients)** ([`https://developers.google.com/youtube/terms/developer-policies`](https://developers.google.com/youtube/terms/developer-policies)):
   - Developers whose API client/app targets children must **self-designate** using Google's compliance tools, disable personalized ads, prohibit write-based actions (comments, uploads, playlists), and avoid user tracking/profiling of minors.
   - **OWNER ACTION / UNCONFIRMED:** Whether the owner's Google Cloud / YouTube API project has been self-designated as a Child-Directed API Client cannot be verified from the repository.

---

## 3. Trusted-Channel Moderation Safety Results

Verified across all paths (`trust_channel`, `discover_trusted_channel_uploads`, `_refresh_trusted_candidate`, `decide`, `revoke`, `youtube_visibility_clause`):
- Added `test_refresh_trusted_candidate_never_overrides_human_decision` in `balkavach-backend/tests/test_trusted_channel_safety.py`.
- Confirmed that explicit human `rejected` or `revoked` decisions cannot be undone by channel trust, upload discovery, manual refresh, or scheduled re-verification.

---

## 4. Panda Voice & Speech Processing Findings

Audited `balkavach-frontend/lib/features/companion/data/speech_services.dart`, `balkavach-backend/app/services/panda_voice_consent_service.py`, and `balkavach-backend/app/api/v1/companion.py`:
- **On-device preference & no silent fallback:** `PlatformSpeechInput.onDeviceAvailable()` checks native Android `SpeechRecognizer.isOnDeviceRecognitionAvailable`. If unavailable or errored, it returns `false` (treated as cloud). `listen(..., onDevice: onDevice)` passes `onDevice` directly to `SpeechListenOptions` and never silently falls back to cloud.
- **Parental consent:** `panda_voice_consent_service.voice_turn_allowed(session, child_id, speech)`:
  - `on_device`: allowed unless a parent explicitly refused/revoked (`is_refused`).
  - `cloud`: requires an active `panda_voice` `ConsentRecord` matching `PANDA_VOICE_CONSENT_VERSION` (`"panda-voice-2026-11-20"`).
  - Checked in `companion.py` **before** `turn_cache.get(key)` so consent revocation applies immediately.
- **Audio & logging:** No raw audio is stored or sent to the BALKAVACH backend. Only recognized text is sent to `POST /api/v1/companion/chat`, and `companion.py:199` logs only `intent` and `safety` (never the child's recognized text).
- **Open item:** `PANDA_VOICE_CONSENT_VERSION` (`"panda-voice-2026-11-20"`) is a product draft needing owner/legal approval in Phase 3; Android cloud speech provider retention depends on the device's system `RecognitionService` (typically Google).

---

## 5. Child Privacy & External Interactions Audit

| Area | Finding | Classification |
|---|---|---|
| **Non-YouTube external links (`LearningDetailScreen`)** | `learning_screen.dart:270-278` blocks YouTube URLs for child sessions, **but opens any other `https://` URL directly via `linkOpenerProvider` without a grown-up gate.** | **Confirmed compliance issue (`B-11`)** — requires owner approval to add grown-up gate (changes existing `learning_test.dart` behavior). |
| **YouTube link-outs** | Blocked in child sessions in both `LearningDetailScreen` and `OfficialYouTubeEmbed` (`askGrownUpThenOpen`). | **PASS** |
| **Task proof photos & EXIF** | `upload_service.py` (`clean_image`) decodes via PIL, strips EXIF/GPS/ICC/XMP (`image.info = {}`), caps dimensions, and serves only via authenticated `GET /api/v1/uploads/task-proofs/{id}` with `nosniff`, `private, no-store`, and `CSP: default-src 'none'; sandbox`. | **PASS** |
| **Push notifications** | `task_service.py` / `notification_service.py` send child display name and mission title in push payloads via FCM; `device_tokens` are deleted on account/child deletion. Must be declared in Data Safety & Privacy Policy. | **Verified (declaration item)** |
| **Child credentials** | `child_credentials.py` reversibly encrypts child passwords with Fernet (`CHILD_CREDENTIALS_ENCRYPTION_KEY`) so parents can view/reset them. Must be disclosed in Privacy Policy. | **Verified (disclosure item)** |
| **Analytics / Ad SDKs** | `pubspec.yaml` contains no ad SDKs, no `AD_ID` permission, and no third-party analytics/crash SDKs. | **PASS** |

---

## 6. Third-Party Provider Inventory

| Provider | Data Received | Purpose | Child Data? | Region / Retention | Policy / Status |
|---|---|---|---|---|---|
| **YouTube (Google)** | Video IDs, player telemetry/IP via IFrame; search/video metadata API calls | Educational video playback & curation | Yes (playback in child sessions) | **OWNER ACTION** | [YouTube Developer Policies](https://developers.google.com/youtube/terms/developer-policies) — **III.J self-designation & ads `UNCONFIRMED`** |
| **Firebase Cloud Messaging (Google)** | FCM device tokens, notification title/body (incl. child display name & mission title) | Push notifications | Yes (indirectly in payload) | **OWNER ACTION** | [Firebase Privacy](https://firebase.google.com/support/privacy) — **OWNER ACTION** on project config |
| **Device Speech Recognition (Android `RecognitionService`, typically Google)** | Spoken audio (when cloud recognition is used with parent consent) | Panda voice-to-text | Yes (with consent) | **OWNER ACTION** (device/Google retention) | Depends on device `RecognitionService` |
| **Email / SMTP Provider** | Parent email, OTPs, password-reset links | Registration verification, login codes, password reset | No | **OWNER ACTION** | **OWNER ACTION** (provider name, region, retention) |
| **Object Storage (S3-compatible / local)** | Cleaned task-proof photos (`proofs/<family_id>/<uuid>.<ext>`) | Mission proof storage | Yes (child photos) | **OWNER ACTION** | **OWNER ACTION** (provider, region, bucket versioning) |
| **Backend Hosting & Reverse Proxy** | HTTP requests, IP addresses (rate limiting), logs | API & web page hosting | Yes (API traffic) | **OWNER ACTION** | **OWNER ACTION** (provider, region, log retention) |
| **PostgreSQL & Redis Hosting** | Account, family, child, mission, consent, and rate-limit data | Primary DB & rate-limit cache | Yes | **OWNER ACTION** | **OWNER ACTION** (provider, region, backup retention) |
| **Analytics / Crash Reporting** | None in `pubspec.yaml` | — | No | N/A | **OWNER ACTION** to confirm none enabled externally |

---

## 7. Exact Files Changed in Phase 2

- `balkavach-backend/tests/test_trusted_channel_safety.py` — added `test_refresh_trusted_candidate_never_overrides_human_decision` (2 tests: `rejected`, `revoked`).
- `docs/release/RELEASE_BLOCKERS.md` — updated with Phase 1 + Phase 2 status, explicitly keeping the 4 Phase 1 items open (`B-07`, `B-08`, `B-09`, `B-10`).
- `docs/release/PHASE_2_IMPLEMENTATION_REPORT.md` — this report.

---

## 8. Tests & Verification Evidence

| Suite | Command | Result |
|---|---|---|
| Trusted-channel safety + security headers + reset page | `scripts/testenv.py test -- tests/test_trusted_channel_safety.py tests/test_password_reset_page.py tests/test_security_headers.py -q` | **43 passed, 0 failed** |
| Backend Panda voice consent | `scripts/testenv.py test -- tests/test_panda_voice_consent.py -q` | **19 passed, 0 failed** |
| Flutter Panda & Learning | `flutter test --no-pub test/features/panda_voice_consent_test.dart test/features/panda_talk_test.dart test/features/learning_test.dart` | **104 passed, 0 failed** |

---

## 9. Required Owner / Legal Decisions

1. **YouTube Ads & Families Policy (`B-05`):** Obtain written Google Play / legal confirmation on YouTube embed ads in child sessions, and confirm YouTube API Client Section III.J self-designation.
2. **Non-YouTube external links (`B-11`):** Approve adding a grown-up gate in `LearningDetailScreen` for child sessions.
3. **Phase 3 `OWNER ACTION` inputs:** Confirm legal operator identity, postal/contact method, SMTP/storage/hosting/DB providers, regions, and retention periods.
