# Final Release Remediation Report

**Date:** 2026-12-01
**Base:** `main` at `3cfa35a` (accepted commits `7c14039` and `3cfa35a` preserved; nothing reverted or rewritten)
**Follows:** `docs/release/latest-two-commits-acceptance-audit.md`
**Not done:** no commit, push, deploy, legal publication, production DB access, Play Console upload or device testing.

---

## 1. Changed files (uncommitted, for review)

| File | Change | Why |
|---|---|---|
| `balkavach-backend/app/content/legal/privacy_policy.md` | §2: removed the false "no crash-reporting software" claim; added "Optional crash reports" subsection. §9: Firebase Crashlytics entry. §15: how to stop crash reports. §17: crash reporting optional. | Task 1 |
| `balkavach-backend/app/content/legal/terms.md:90` | Postal address → `Madhavsinh, Bhatel, Jamnagar, Gujarat – 361305, India` | Task 2 (owner confirmed in chat 2026-12-01 with a picture of the address document) |
| `balkavach-backend/app/api/legal_pages.py:54` | Same address on the always-public `/contact` page | Task 2 |
| `balkavach-backend/tests/test_legal_pages.py:270` | Expected `/contact` address updated to the confirmed address | Expected value follows the confirmed fact; assertion strength unchanged |
| `docs/release/final-release-remediation-report.md` | This report | Task 7 |

No Flutter, admin, migration, Firebase or configuration file was changed.

## 2. Task 1: Privacy Policy correction

Each statement in the new wording was checked against the code:

| Policy statement | Evidence |
|---|---|
| Off when installed | `app_preferences.dart:27` (`?? false`); manifest `firebase_crashlytics_collection_enabled=false` (`AndroidManifest.xml:66-67`, also in the merged release manifest) |
| Only a parent can turn it on; Child Mode can't open the setting | Switch only on `ParentSettingsScreen` (`parent_settings_screen.dart:110`, route `/parent/settings`); child sessions are confined to `/child/*` (`route_guard.dart:38`) |
| Applies to that phone only, including Child Mode | Device preference `diagnostics.crash_reporting_enabled`; not tied to the account |
| Turning it off stops reports and deletes unsent ones | `CrashReporter.updateConsent(false)` → `setCollectionEnabled(false)` + `deleteUnsentReports()` (`crash_reporter.dart`) |
| Not linked to account or child profile | `CrashBackend` has no user-ID method; only fixed custom keys `build_mode`, `push_available`, `crash_environment` |
| App's own error text filtered on the phone | `SanitizedError.from` sends only the type name, except for runtime-worded errors, which go through `redactDiagnostic` (`crash_redactor.dart`) |
| Native/Android crashes may include the system's own message | Firebase documents that Crashlytics sends "the plain-text class name and message value of the exception". Native crashes don't pass through our filter, so the policy says so instead of promising full exclusion |
| Device details, installation identifiers, 90-day retention | Firebase: firebase.google.com/support/privacy ("Crashlytics keeps crash stack traces … and associated identifiers … for 90 days") and firebase.google.com/docs/android/play-data-disclosure |

New hashes (line endings normalized by `legal-status`):

- `privacy_policy.md`: `0940574381b465bc6356f5a13c5fec68df8d5e08a751fc82d88c71fb13c10dba`
- `terms.md`: `defc10f8ddec6659add643664720e44cc97e6fd24f791c6cb30d454c3e462880`

Rendering checked with the page's own Markdown renderer: no leftover `*` (the renderer has no italics, so quotation marks are used).

**Note (non-blocking, app text):** the in-app "What is sent" text (`app_en.arb:2091`, plus hi/gu) says reports don't include "anything your child types; error text is filtered on the phone". That's slightly stronger than the policy for native crashes. Changing it needs an app rebuild, so it's left for legal to decide; it wasn't changed.

## 3. Task 2: Legal identity consistency

The owner sent the address document: "S/O: Madhavsinh, Bhatel, Jamnagar, Gujarat – 361305". The comma form is now used in all four places (policy ×2, terms, `/contact`). `grep Madhavsinh` finds no remaining old form in `app/` or `tests/`.

**Owner question:** the document starts with "S/O:" ("son of"), so "Madhavsinh" is a relation, not a street. The published address leaves out "S/O:", as `3cfa35a` did. If you want "S/O" shown, say so; it's a one-line change in each of the four places.

## 4. Task 3: Legal publication gate

**Update 2026-12-01 15:48 IST: owner approval recorded.** The owner gave the approval details: Jadeja Ajaysinh, App owner / operator; approved 2026-12-01; version 2026-12-01; effective 1 December 2026. They were written to `balkavach-backend/app/content/legal/approvals.json` for exactly the hashes below, and recorded in `legal-review-register.md` §4. Local checks:
- `legal-status`: both `approval: matches this text`, `published: YES`, exit 0.
- Local TestClient: `/privacy-policy` 200 and `/terms` 200, both showing "Version 2026-12-01 · Effective 1 December 2026"; the crash-report section and the confirmed address are served.
- `tests/test_legal_pages.py`: 32 passed.

**Production still returns 503 until this is committed, deployed and the API restarted. Not done here** (no commit/deploy authorised). Production endpoints were not called.

Earlier state, kept for the record: no `approvals.json`, both routes answered 503.

**Information needed from the owner (real details only), for each document:**

| Field | privacy_policy.md | terms.md |
|---|---|---|
| `sha256` (approves exactly this text) | `0940574381b465bc6356f5a13c5fec68df8d5e08a751fc82d88c71fb13c10dba` | `defc10f8ddec6659add643664720e44cc97e6fd24f791c6cb30d454c3e462880` |
| `approved_by` (name, role) | — owner to give | — owner to give |
| `approved_on` (YYYY-MM-DD) | — | — |
| `version` (YYYY-MM-DD; becomes the consent version) | — | — |
| `effective_date` (e.g. "1 December 2026") | — | — |

Any further edit to either file changes its hash and needs a new approval.

**After approval (not started, waiting for the owner):**
1. Create `app/content/legal/approvals.json` (schema in `app/content/legal/README.md`); `legal-status` must show `published: YES` for both.
2. Record it in `docs/release/legal-review-register.md` §4.
3. Commit, deploy through your usual process, restart the API.
4. Check `GET https://api.balkavach.tech/privacy-policy` and `/terms` return 200, and that the served text matches the source (version/effective-date line + body).
5. Raise `consent_versions.parent_guardian_terms` from `2026-10-draft` to the approved `version` in the admin panel. This writes to production, so it waits for your go-ahead.
6. Check on a device that an existing parent is asked to accept the new version.

## 5. Task 4: PostgreSQL failures (local disposable PostgreSQL; not production)

Full run on `3cfa35a`: **1,817 passed / 36 failed / 1 skipped** (classified in the acceptance audit §7.3). The seven untriaged cases, re-run with tracebacks:

| Test | Root cause (evidence) | Class | App fix? |
|---|---|---|---|
| `test_api_achievements::test_awarding_is_idempotent_when_called_repeatedly` | Grants stars as `admin_adjustment`; `lifetime_stars_earned` counts only `task_approved`/`quiz_passed` on purpose (`ledger_service.py:15-23`, unchanged since `a1d19f5`) | Test drift | No |
| `test_api_achievements::test_concurrent_awards_unlock_a_badge_once` | Same: fixture inserts `admin_adjustment` (`test_api_achievements.py:174`) | Test drift | No |
| `test_api_admin::test_category_management_and_visibility` | Expects 409 on rename to "Learning"; local `task_categories` has **0 rows** (no seed) | Test environment | No |
| `test_api_admin::test_preset_tasks_admin_crud_and_parent_library` | `GET /tasks/categories`…`[0]` → `IndexError` on the empty category table | Test environment | No |
| `test_api_progress_reports::test_weekly_report_totals_categories_and_scope` | `next(c … == "Learning")` → `StopIteration`; same empty table | Test environment | No |
| `test_api_learning::test_categories_are_listed_for_children` | `video_categories` has 0 rows | Test environment | No |
| `test_api_parent_mode::test_parent_mode_session_is_labelled_short_lived_and_linked_to_the_child` | Picks the "latest" session by `created_at`; on PostgreSQL `now()` is the transaction start, and the test runs inside one outer transaction (`conftest.py:44`), so all sessions tie and an arbitrary row (the login session, label `None`) is returned. The code does set `device_label=PARENT_MODE_LABEL` (`parent_mode_service.py:157`) | Test artifact | No |

### 5.1 Stale video safety check — **a real child-safety gap (P0-2b), still open**

- `youtube_visibility_clause` (`youtube_review_service.py:149-167`) says videos must be "within the re-verification window", but **the query doesn't check it**. The condition `Review.last_verified_at >= now - YOUTUBE_REVERIFY_HOURS` was removed in `960926c` (2026-11-22). It was already logged as **P0-2b** in `docs/p0-remediation-plan.md:90-102`, and it goes against the 2026-11-21 decision to keep the 72-hour rule.
- **Effect:** an approved video whose last YouTube check is arbitrarily old (the test uses 60 days) stays in the child feed and passes the playback check. If such a video was later made private, deleted, age-restricted or changed on YouTube, BALKAVACH keeps showing its stored title and thumbnail until `youtube-recheck` runs and withdraws it.
- **What limits it today:** (1) child playback is disabled in the app (`childYouTubeEmbedEnabledProvider=false`, confirmed in the new AAB), so a child can't play it; (2) a parent report quarantines a video at once (test passes); (3) `youtube-recheck` withdraws changed or unavailable videos *when it runs*. The VPS evidence in `7c14039` lists backup and deletion timers, but **no `youtube-recheck` scheduler**, so there's no evidence that rechecks run in production.
- **Is a fix needed?** **Yes, before child YouTube playback is ever turned on, and preferably before release.** The fix is to restore the removed condition. It changes what the Child Videos feed shows, so it needs your approval, and it needs a monitored recheck scheduler first; otherwise the feed empties 72 hours after the last recheck. Not changed here.
- Read-only check on the server (no data change): `python -m app.cli youtube-recheck-health` / `video-feed-diagnose`.

## 6. Task 5: Release AAB rebuild

| Item | Evidence |
|---|---|
| Source | HEAD `3cfa35ab1195b4e8814c73ca2f11c35030fd038c`; `git status balkavach-frontend` clean (only backend files modified, none of which are in the AAB) |
| Command | `flutter build appbundle --release -v` (no dart-defines; API defaults to `https://api.balkavach.tech`) |
| Result | Exit 0, `BUILD SUCCESSFUL in 3m 56s`, finished 2026-12-01 15:22 IST |
| File | `balkavach-frontend/build/app/outputs/bundle/release/app-release.aab` |
| **SHA-256** | `d70ea2e838322a785bad3425b07c808b4b4ccb889ac2c4279ea0d3a9a98a722c` |
| **Size** | 78,374,429 bytes (74.7 MB) |
| Package | `com.balkavach.balkavach_app` (in the bundle manifest) |
| Version / build number | `1.0.0` / `1` (merged release manifest) |
| Signing | Upload key `CN=dhatri, OU=patel, O=dhatrii, L=bhavnagar, ST=gujrat, C=in`; SHA-256 `64:01:73:C0:A2:79:02:4E:27:CD:77:10:8E:1D:00:E1:52:47:0B:50:B7:C9:08:22:77:A0:E9:75:63:67:87:D8`; valid to 2054; not the debug key |
| Crashlytics collection default | Merged release manifest: `firebase_crashlytics_collection_enabled=false` |
| Mapping file | `build/app/outputs/mapping/release/mapping.txt` (32,314,956 bytes) |
| Mapping file ID | `870e3ac44ad04b55a78701259c099dd8` (also in the bundle's `resources.pb`) |
| **Mapping upload** | Log line 6947: `> Task :app:uploadCrashlyticsMappingFileRelease` … `Mapping file uploaded: …\mapping.txt` (existing `balkavach-vk` project, as requested) |
| Child YouTube guard in AAB | `base/lib/arm64-v8a/libapp.so` contains `ChildYouTubeDisabledView`, key `child.youtube.disabled`, the disabled-view text and `youtube.leaveGate` |
| Not uploaded | Play Console: not touched |

Evidence files are in `balkavach-frontend/build/release-evidence/`: full verbose log (7,549 lines), `app-release.aab.sha256`, `head.txt`, mapping-ID XML, upload excerpt. **`build/` is git-ignored and `flutter clean` deletes it**, so copy this folder somewhere permanent.

Version code `1` is fine for a first upload. If any build with code 1 has already been uploaded to Play, bump `pubspec.yaml` `version:` before uploading.

## 7. Task 6: Physical device QA

**Device:** Redmi `22041219I` (serial `6xtkcyuclfei5l4d`), Android 14 (SDK 34), arm64-v8a. **App:** 1.0.0 (build 1). **Date:** 2026-12-01, 15:27–15:30 IST. **Tester:** Claude Code via adb (no person at the phone).

**Installing the exact AAB:**
- Device APKs were generated from `app-release.aab` (SHA-256 re-checked: `d70ea2e8…722c`, OK) with bundletool 1.18.3 from the local Gradle cache (`build-apks --connected-device`, signed with the upload key from `android/key.properties`; aapt2 from build-tools 36.0.0). Splits: base-master, arm64_v8a, xxhdpi, en.
- The phone had the debug QA build `9001` (different signing key, higher version code), so it was **uninstalled first. That cleared only that test build's data on this test phone.** Then `install-apks`.
- The first attempt failed inside ddmlib (most likely MIUI's USB-install confirmation); the second succeeded. Installed: `versionCode=1`, `versionName=1.0.0`, first install 15:28:13.
- Installed `base.apk` signer (`apksigner verify --print-certs`): `CN=dhatri, OU=patel, O=dhatrii, L=bhavnagar, ST=gujrat, C=in`, SHA-256 `640173c0a279024e27cd77108e1d00e152470b50b7c9082277a0e975636787d8`, the same as the AAB upload key.

| Test | Expected | Actual | Result / evidence |
|---|---|---|---|
| Cold launch of the release build | Starts, no crash | `am start -W` Status ok, 1,612 ms; language-selection screen; no `FATAL` / `AndroidRuntime` / `E flutter` in logcat | **PASS** — `qa/01-cold-launch.png` |
| Crashlytics off on fresh install | No collection until a parent opts in | Logcat: `Crashlytics automatic data collection DISABLED by firebase_crashlytics_collection_enabled manifest flag.`; `Mapping file ID is: 870e3ac44ad04b55a78701259c099dd8` (matches the uploaded mapping) | **PASS** |
| Background → foreground | State kept, same process | HOME, then reopen: same pid 18202, no errors | **PASS** — `qa/02-resume.png` |
| Force-stop → restart | Clean restart | New pid 18788, Status ok, 473 ms, onboarding progress kept, no crash/ANR | **PASS** — `qa/03-restart.png` |
| Permissions on fresh install | Nothing granted before use | `POST_NOTIFICATIONS` granted=false, `RECORD_AUDIO` granted=false | **PASS** (state only) |
| Permission prompts + denial handling | Prompt at point of use; denial handled | Needs a signed-in account and taps on system dialogs | NOT TESTED |
| Child video view | Disabled view, no player | Needs a child login | NOT TESTED (guard confirmed in the binary, §6) |
| YouTube link blocking (child) | Blocked message; nothing opens | Needs a child login | NOT TESTED |
| Child and parent navigation / parent gate | Child kept in `/child/*` | Needs parent + child logins | NOT TESTED |
| FCM notification on the release build | Received; no child names | Needs a signed-in parent and a triggering action | NOT TESTED (owner reports FCM works) |
| Crashlytics ON / OFF / revoke | On after opt-in; off + unsent deleted on revoke | Needs a parent login | NOT TESTED |
| TalkBack | Main flows usable | Needs a person using TalkBack gestures | NOT TESTED |
| Account deletion (test account) | Deleted; signed out everywhere | Needs a disposable account + the email code | NOT TESTED |

Screenshots: `balkavach-frontend/build/release-evidence/device-qa/` (git-ignored; copy them into the release record).

## 8. Tests executed in this phase

| Check | Result |
|---|---|
| `pytest tests/test_legal_pages.py` (after policy, terms, address edits) | 32 passed |
| `python -m app.cli legal-status` | Both: no draft markers; no approval; 503 |
| Policy rendering via `render_markdown` | Crash-report section renders; no stray Markdown |
| 7 untriaged PostgreSQL tests with `--tb=short` (local testenv) | 7 failed, causes in §5 |
| Seed-row count in local test DB | `task_categories` 0, `video_categories` 0, `preset_tasks` 0 |
| `flutter build appbundle --release -v` | Success; mapping uploaded |
| AAB checksum, signer, manifest, guard strings | §6 |

## 9. Remaining blockers

| # | Blocker | Owner | Status |
|---|---|---|---|
| 1 | Legal approval of the corrected policy and terms (hashes in §4) | Owner / legal | **DONE** — owner approval 2026-12-01, `approvals.json` written |
| 2 | Deploy, so production `/privacy-policy` and `/terms` return 200 (needed for the Play listing) | Owner | **BLOCKED** — needs commit + deploy + restart (not authorised in this session); 200 verified locally only |
| 3 | Consent version raised from `2026-10-draft` to `2026-12-01` and re-consent checked on a device | Owner | **OPEN** (after 2; admin panel write to production) |
| 4 | Device QA on AAB `d70ea2e8…` (§7): installed, signer verified, launch / resume / restart / Crashlytics-off pass; signed-in flows not tested | Owner / tester | **PARTIAL** — 5 pass, 8 NOT TESTED |
| 5 | Stale-verification window (P0-2b): restore the 72 h rule + a scheduled, monitored `youtube-recheck` | Owner | **OPEN** — implementation started 2026-12-01 (rule restored in `youtube_visibility_clause`, `start_playback` gated, diagnostics wording, tests reverted to the `d905466` fail-closed versions), but the session was interrupted and **those edits are no longer in the working tree** (all five files match HEAD). Not re-applied without the owner's go-ahead. The server-side recheck timer is still unverified (no VPS access; `7c14039` doesn't list it) |
| 6 | Play Data Safety form updated for Crashlytics, matching the policy | Owner | **OPEN** (outside the repo) |

Non-blocking: PostgreSQL test drift and missing seed data (B-17); in-app Crashlytics text wording (§2 note); "S/O" display question (§3); backup restore test and off-VPS copy (`7c14039`).

## 10. Release decision

**NO-GO.** Not ready for release yet.

Code-side work is done and verified: the policy is accurate, the address matches everywhere, and the signed AAB was built from HEAD with the Crashlytics mapping uploaded and the child guard confirmed inside. The required evidence is still missing: legal approval and live legal pages (blockers 1–3), device QA on this exact AAB (blocker 4), and a decision on P0-2b (blocker 5). This becomes **CONDITIONAL GO** once 1–4 are closed and P0-2b is either fixed or accepted by you in writing as a known risk while child playback stays off.
