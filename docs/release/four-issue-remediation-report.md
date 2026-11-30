# BALKAVACH — Four-Issue Release Remediation Report

- **Date:** 2026-11-30 (17:35–18:15 IST).
- **Scope:** the four issues from `final-production-readiness-audit.md` (consent/ad disclosures,
  deletion UX when cleanup is pending, deletion-request timing leak, bounded deletion retries), plus the
  legal review package.
- **Not done (by instruction):** no commit, push, deploy, legal publication, APK/AAB build, production
  migration or production change by this session.
- **Status:** `READY FOR LEGAL REVIEW`: all four fixes are implemented and tested locally, and the
  legal package is prepared. Legal approval, the consent-version bump and production verification are
  still pending. **Not production-ready** (see §9).

## 1. Baseline and repository state

| Item | Value |
|---|---|
| Branch | `main` |
| Baseline HEAD at start | `e86c05f` ("deploy again") |
| Working tree at start | `docs/release/final-production-readiness-audit.md` (untracked) plus 4 uncommitted Panda files (`speech_services.dart`, `panda_interaction.dart`, `panda_perf.dart`, `panda_talk_test.dart`) |
| Panda work | Not touched by this session. It was committed by the owner in `9f4acd4` ("mostly done") at 17:42. |

**Concurrent commits during this session (important):** the owner's environment committed **and pushed
to `origin/main`** while this work was in progress: `9f4acd4`, `eb8e21b`, `c2a646d`, `2bd256b`,
`93233d5`, `e53d52e` (all "deploy" except the first). They captured intermediate versions of this
session's edits. In particular:

- `eb8e21b` contained an intermediate retry service without the `failed` result key, which broke an
  existing test. It was fixed in the next state (`93233d5`).
- `e53d52e` contained an intermediate deletion dialog with a disposed-controller bug and a dialog
  overflow, both found by the new tests and fixed in the working tree.
- `9f4acd4` **deleted `.github/workflows/ci.yml`**. That deletion was not made by this session. Please
  confirm it was intended.

The final state of this work is the **current working tree**: files modified or added after `e53d52e`
are listed in §3 and are uncommitted. Do not deploy any intermediate commit.

## 2. Issues and root causes

| # | Issue | Root cause |
|---|---|---|
| 1 | Consent screen claimed "100% ad-free… no commercial trackers"; the welcome footer and share texts said "ad-free" | Marketing copy written before YouTube embeds were added to child sessions; never reconciled with `videoFeedAdsNotice` |
| 2 | `503 deletion_incomplete` (account already deleted, sessions revoked) was shown as a failure; the user stayed on a dead session; the confirmation text described soft-delete/anonymisation | The dialog treated every exception alike and called `signOut()`, which calls `/auth/logout` (401) and could raise the "session ended" banner; the copy predated the hard-delete implementation |
| 3 | `POST /auth/account/delete-request` sent email synchronously only for existing accounts, and hashed the code only for them | Email delivery and `hash_password` both ran on the "account exists" path only |
| 4 | `deletion-retry` incremented `attempts` without a cap, had no terminal state, aborted the batch on an unexpected error, and logged raw error strings that could contain storage keys | Minimal first implementation |

## 3. Changes

### 3.1 Files changed (final state)

**Backend** (`balkavach-backend/`)

| File | Change |
|---|---|
| `app/api/v1/auth.py` | Issue 3: the delete-request email is sent by a FastAPI background task after the response (`_deliver_deletion_code`, which logs only the exception type); shared `PUBLIC_DELETE_REQUEST_MESSAGE` |
| `app/services/account_deletion_service.py` | Issue 3: the deletion code is generated **and hashed before the account lookup** on every path. Issue 4: status constants; `classify_storage_error` (gone/fatal/retry); `retry_delay_seconds` backoff; bounded attempts with the terminal `storage_failed` state; privacy-safe `last_error` (error types/codes and counts only); structured log events; `FOR UPDATE SKIP LOCKED` for the batch; per-job isolation (one job's exception is rolled back and the batch continues); `deletion_job_report`; `requeue_failed_job` |
| `app/core/config.py` | `DELETION_RETRY_MAX_ATTEMPTS` (10), `DELETION_RETRY_BASE_DELAY_SECONDS` (300), `DELETION_RETRY_MAX_DELAY_SECONDS` (21600) |
| `app/cli.py` | `deletion-retry`: storage pre-check (exit 2 without touching jobs), full counters, exit 0/1/2 rules; new `deletion-report` (read-only JSON) and `deletion-requeue <job_id>` |
| `deploy/systemd/balkavach-deletion-retry.service` + `.timer` | **New, example only**: every 15 minutes |
| `tests/test_deletion_retry_policy.py` | **New**: 19 tests (see §5) |
| `tests/test_public_delete_request_privacy.py` | **New**: 7 tests |

**App** (`balkavach-frontend/`)

| File | Change |
|---|---|
| `lib/l10n/app_en.arb`, `app_hi.arb`, `app_gu.arb` + generated `app_localizations*.dart` | Issue 1: `consentAdsTitle/Body`, `welcomeFooter`, `safetyPointNoAds`, en `rewardsShareText`/`rewardsShareBadgeText`. Issue 2: corrected `settingsDeleteConfirmBody`; new `settingsDeleteDone`, `settingsDeleteDoneCleanupPending`, `settingsDeleteUnconfirmed`, `settingsDeleteCheckStatus`, `settingsDeleteStillActive` |
| `lib/features/onboarding/presentation/consent_screen.dart` | Ads card icon: "blocked" symbol → neutral video symbol |
| `lib/features/authentication/data/auth_repository.dart` | `deleteAccount` returns `AccountDeletionOutcome {completed, cleanupPending}` and maps `deletion_incomplete`; new read-only `sessionRevoked(accessToken)`; stale soft-delete comment corrected |
| `lib/features/authentication/presentation/session_controller.dart` | `signOutAfterAccountDeletion()`: runs sign-out hooks and drops local credentials **without** `/auth/logout` and without the "session ended" notice |
| `lib/features/settings/presentation/parent_settings_screen.dart` | Deletion dialog rebuilt as `_DeleteAccountDialog` (owns its controller, scrollable content, double-tap guard); outcome handling as in §3.2; comment about the hidden `safetyPointNoAds` updated |
| `test/features/account_deletion_test.dart` | **New**: 10 tests |
| `test/localization/ad_disclosure_test.dart` | **New**: 11 tests |

**Docs:** `docs/account-deletion-operations.md` (new), `docs/release/legal-review-register.md` (new),
`docs/release/legal-data-inventory.md` (new), `docs/release/PRIVACY_POLICY_DRAFT.md` (accuracy
corrections; all draft markers kept), this report.

### 3.2 Behaviour now

**Issue 1.** Every user-facing "ad-free / no ads / no trackers" claim was removed in en, hi and gu
(search covered all ARB keys; the regression test scans every key for 12 forbidden phrases). The new
consent text says BALKAVACH adds no ads or ad services of its own (verified: no ad, analytics or crash
SDK in `pubspec.lock`), that YouTube's player may show ads, that YouTube/Google may process data under
their own terms, and points to the Privacy Policy. YouTube, Shorts, the iframe player and child video
sessions are unchanged.

**Issue 2.**

| Server answer | App behaviour |
|---|---|
| 204 | Dialog closes → local credentials and session dropped (no logout call) → "permanently deleted" message |
| 503 `deletion_incomplete` | Same, with "a few stored photos are still being removed; this finishes automatically" |
| 403 / 429 / 5xx / other error | Nothing was deleted: dialog stays open with the reason; still signed in |
| Network loss / timeout | Outcome unknown: the request is **not** re-sent; password field and Delete are disabled; **Check status** asks `GET /auth/me` (read-only) → 401 = deleted (signed out with "deleted" message), 200 = "still active, nothing was deleted" (Delete enabled again), still offline = stays unknown |
| Double tap | One request only |

The backend contract is unchanged: same endpoint, statuses and error codes. Password verification, rate
limits and session revocation are untouched. Storage retries are idempotent (an already-missing object
counts as deleted).

**Issue 3.** Every address now gets the same status, body and headers. The code is hashed on every path,
including unknown, inactive and cooldown addresses. Delivery happens after the response is sent, and a
delivery failure is logged as `account_deletion.code_email_failed error_type=…` without the address or
code. OTP expiry (15 min), 5-attempt limit, 60 s resend cooldown, hashed storage and IP/email rate
limits are unchanged.

*Remaining timing difference (documented, not eliminated):* for a real account the request also does
one locked row read plus an upsert and commit of the challenge row (a few milliseconds of DB work). This
is far smaller than the previous SMTP round trip and the password hash, but it is not
indistinguishable. Rate limits (per IP and per email) bound how many samples an attacker can take.

**Issue 4.** See `docs/account-deletion-operations.md`. The states are `pending_storage`,
`storage_retry_pending`, `storage_failed` (terminal) and `completed`. Defaults allow 10 attempts with
backoff of 0, 0, 5, 10, 20, 40, 80, 160 and 360 minutes (≈16.6 h in total). Non-retryable S3 errors
(credentials, permissions, bucket) and invalid keys become terminal at once. Terminal jobs are never
retried automatically; `deletion-requeue` restores one after the cause is fixed. Exit code 0 means all
handled; 1 means an attempt failed this run or any terminal job exists; 2 means a configuration or
database error, or invalid arguments. **No migration was needed:** `status` is `VARCHAR(32)` with no
CHECK constraint (migration 0030), and backoff is computed from `attempts` and `updated_at`.

## 4. Security and privacy implications

- Consent is no longer obtained on a false "ad-free / no trackers" statement. Legal must still approve
  the new wording (register §1).
- The post-deletion flow no longer leaves a revoked session on screen and no longer calls an endpoint
  that can only fail.
- The enumeration side channel through SMTP latency and hashing is removed; a small DB-work
  difference remains (§3.2).
- Deletion-job logs and `last_error` no longer contain storage keys or raw provider messages.
  `deletion-report` prints job ids, attempts and error types only.
- No new data is collected, no new provider is added, and no new consent purpose is introduced.

## 5. Tests

### 5.1 Executed

The backend database tests ran on a **private, disposable** PostgreSQL 18 cluster in this session's
scratchpad (`127.0.0.1:55532/balkavach_test`, separate from the shared test environment), loaded with
`tests/schema/reconstructed_baseline.sql` and migrated with Alembic to `0031` (all migrations applied
cleanly). The Redis stand-in was fakeredis. This is not production verification.

| Suite | Result |
|---|---|
| Backend: new `test_deletion_retry_policy.py` (19) + `test_public_delete_request_privacy.py` (7) | **26 passed** |
| Backend: 16 files covering deletion, retry, auth security, lockout, legal pages, password reset, sessions, API contract, authorization boundaries, phase-4a fixes, health, email delivery, account security, CLI | **146 passed, 4 failed, 1 skipped** |
| Same 16 files at baseline `e86c05f` (separate worktree, same database) | The same 4 tests fail → **all 4 pre-existing** (see §5.2) |
| Flutter: `test/features/account_deletion_test.dart` (10) + `test/localization/` (29, incl. new `ad_disclosure_test.dart` 11) | **39 passed** |
| Flutter: full suite `flutter test -j 2` (final Flutter code) | **3,016 passed, 2 skipped, 0 failed** |
| `flutter analyze lib` + new tests | No issues found |
| `dart format --set-exit-if-changed` on changed Dart files | 0 changed |
| `ruff check` on changed backend files | Same count as baseline for app files (54 → 54 after fixing my one new import-order nit); new test files clean. The repo has no ruff config, so these are pre-existing findings |

### 5.2 Pre-existing failures (not caused by this work)

| Test | Failure | Classification |
|---|---|---|
| `test_public_delete_and_consent.py::test_public_delete_account_page_accessible_with_csp_and_privacy_link` | Expects `https://balkavach.tech/privacy-policy`; the page now links `/privacy-policy` (changed in `e86c05f`) | Pre-existing: stale assertion |
| `test_public_delete_and_consent.py::test_consent_versioning_status_and_reconsent_flow` | `AttributeError: admin_roles` | Environment: the reconstructed schema has no admin tables |
| `test_cli_seed_daily_missions.py::test_an_invalid_catalogue_is_reported_and_nothing_is_written` | Fails identically at baseline | Pre-existing |
| `test_phase4a_fixes.py::test_m05_youtube_trusted_channel_public_allows_null_title` | Fails identically at baseline | Pre-existing |

### 5.3 Not executed

- The full backend suite (~1,700 tests). Only the 16 related files were run; earlier sessions recorded
  dozens of failures from missing seed data in the reconstructed schema.
- Type checking: no mypy/pyright is installed or configured in the backend.
- Any production check. The production migration revision is still unverified (audit §C-2).
- Physical-device testing of the deletion flow and the consent screen.

## 6. Remaining risks

- **Unreviewed code reached `origin/main`** through the automatic "deploy" commits (§1). If production
  deploys from `main`, intermediate states may already be live; deploy only the final state.
- The changed consent wording should not be treated as legally approved. Existing parents consented to
  the old wording; a consent-version bump is needed after approval.
- The remaining DB-work timing difference in delete-request (§3.2).
- The retry scheduler is not configured in production. Without it, `storage_retry_pending` jobs never
  progress after the in-request attempt.
- The other audit findings remain open: legal pages unpublished, App Links, backup policy, AAB,
  real-IP forwarding, Play declarations.

## 7. Legal approval dependencies

See `legal-review-register.md`: consent wording (§1.1), deletion wording (§1.3), 19 review items and
16 open questions (operator identity, address/grievance officer, YouTube Families/ads, retention,
processors and regions, DPDPA parental consent, reversible child passwords, backup policy, native-
language check). Legal pages stay unpublished; the publication guard in `legal_pages.py` is unchanged.

## 8. Production-owner actions

1. Review the uncommitted final state and commit it deliberately; confirm whether the
   `.github/workflows/ci.yml` deletion in `9f4acd4` was intended.
2. Before deploying: run `alembic current` on production (read-only) and confirm `0031`.
3. Install the deletion-retry timer (`deploy/systemd/balkavach-deletion-retry.*`) with failure
   alerting. Provide `systemctl list-timers` and journal evidence of a run with
   `failed=0 … terminal_total=0`.
4. After legal approval of the consent wording: bump the consent version in the admin panel.
5. Answer the register's open questions (Q-01 … Q-16).

## 9. Release recommendation

The four issues are fixed in code and verified by local tests. **This does not make the app
production-ready.** It may proceed to legal review now. Signed-AAB creation, closed testing, production
access and production release remain blocked by the other audit findings and by legal approval.
