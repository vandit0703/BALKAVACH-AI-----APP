# Phase 2 Implementation Report

- **Date:** 2026-11-29
- **Branch / HEAD:** `main` @ `d93370a` (the owner committed the three files that were uncommitted at Phase 1 start as `d93370a`; nothing of theirs was changed)
- **State:** all changes are local and **uncommitted**. Nothing was committed, pushed, deployed or published. Production was not accessed. Tests ran only against the disposable local PostgreSQL cluster (`scripts/testenv.py`, 127.0.0.1:55432/balkavach_test) and temporary storage directories.

## 1. Scope delivered

| Item | Approved scope | Result |
|---|---|---|
| D | Trusted-channel safety | Done, tested |
| B | Production API security | Done, tested |
| A | Child-facing external links | Done, tested |
| C | Correct deletion information | Done; two further false claims removed |
| Decisions 2 + 3 | Account and child deletion | Done, tested on PostgreSQL (incl. concurrency) |
| Decision 4 | Policy pages on api.balkavach.tech | **Not built** — drafts only, per "do not publish yet" |
| Decision 5 | YouTube in child sessions | **Proposal only** (`YOUTUBE_CHILD_PLAYBACK_PROPOSAL.md`); no code change |
| E | Test baselines + owner checklist | Done (Flutter full suite BLOCKED by environment, see §5.3) |

## 2. Changes

### D — Trusted channels auto-publish eligible videos; safety blocks hold

> Revised twice after the first Phase 2 version: the regression audit found that blocking on *any* screening flag stopped clean videos without a language tag from auto-publishing (fixed), and Phase 3 added the three "unknown playability" flags to the blocking set. This section describes the code as it is now.

`balkavach-backend/app/services/youtube_review_service.py`
- New `trusted_channel_publish_blocker(review)` and `TRUSTED_CHANNEL_BLOCKING_FLAGS`. A trusted channel **never** auto-publishes when the review is `unavailable` or `quarantined`; is `rejected` or `revoked` (human decision); has `rights_status == "not_cleared"`; has `made_for_kids is not True` (false or unknown); or carries any of `age_restricted`, `not_made_for_kids`, `made_for_kids_unknown`, `live_content`, `not_public`, `not_embeddable`, `not_processed`, `privacy_status_unknown`, `embeddable_unknown`, `upload_status_unknown`, `region_blocked`, `not_returned`.
- **Not** a block on their own (trusted channels publish anyway, as before): missing descriptive metadata `language_unknown`, `no_thumbnail`, `duration_unknown`, `live_status_unknown`, `missing_title`, and keyword heuristics `keyword:*` (the previous trusted-channel bypass is kept). The flags stay recorded on the review.
- `_force_publish_for_trusted_channel` consults the blocker. A blocked `discovered` video moves to `pending_review` (held for a person); human decisions are returned unchanged; an approved video with a blocking flag is left alone. An eligible **approved** video gets the channel's settings applied and is (re)published — re-trusting a channel restores approved-but-unpublished videos, as the original code did.
- `_apply_trusted_channel_defaults` no longer writes `made_for_kids = True` or `screening_flags = []`; it still sets `rights_status = "cleared"`. Keeping the recorded flags also stops the scheduled recheck from treating them as "new" and quarantining trusted videos (`recheck` quarantines on flags not already stored).
- The child-feed visibility rule (`youtube_visibility_clause`: approved, rights cleared, made for kids) does not look at `screening_flags`, so trusted videos published with metadata/keyword flags appear in the feed.
- Paths reviewed: `trust_channel` (reprocesses every existing video of the channel), `discover_trusted` new uploads, `_refresh_trusted_candidate` (existing pending/quarantined), and the line-1030 entry. All go through the same function. Non-trusted auto-approval (`auto_approval_blocker`) and manual `approve` already required fresh `madeForKids == true` and no flags — unchanged.
- **Data impact:** videos force-published by the old code may carry overwritten `made_for_kids`/`screening_flags`. See `PRODUCTION_CONFIG_CHECKLIST.md` D3.

### B — API hardening
- `app/core/config.py`: `api_docs_enabled` (default **false**), `hsts_enabled` (default true).
- `app/main.py`: `/docs`, `/redoc`, `/openapi.json` are served only when `API_DOCS_ENABLED=true` **and** `ENVIRONMENT != production`; `debug` is forced off in production. `app.openapi()` still builds for the contract tests.
- New `app/core/security_headers.py`: pure-ASGI middleware adding `Strict-Transport-Security: max-age=31536000`, `X-Content-Type-Options`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Permissions-Policy`, `Cross-Origin-Opener-Policy`, and `Content-Security-Policy: default-src 'none'; frame-ancestors 'none'` on non-HTML responses. Headers a route already sets are never overwritten (password-reset page nonce CSP and proof-photo sandbox CSP verified).
- CORS: `cors_origin_problems()` flags `*`, non-HTTPS, localhost and path-bearing origins; logged as warnings at startup (not fatal, to avoid a deploy outage on an unknown production value). Production values → owner checklist A7.
- Error responses: verified unchanged — generic `internal_error` body, no tracebacks; database errors log only SQLSTATE/constraint names.
- Mobile clients unaffected: no API path, body or auth change in B.

### A — Grown-up gate for child-facing websites
- New `balkavach-frontend/lib/shared/platform/external_link_gate.dart`: `openExternalLink(context, ref, uri)` and `isSafeExternalUri`.
  - Unsafe links (anything but `https://host` without user-info: `http:`, `javascript:`, `intent:`, `file:`, `data:`, `market:`, `mailto:`, `https://a@b`) never open, for anyone.
  - Parent session: opens directly (unchanged parent navigation).
  - Child session, YouTube: never opens (existing rule).
  - Child session, other website: dialog → "Not now" (nothing opens) or "Grown-up sign in" → the existing parent-mode sign-in. The link is held (`PendingExternalLink`, expires after 10 minutes) and opens **once, only after** a successful sign-in; backing out or a failed sign-in opens nothing.
- `learning_screen.dart` uses it; `parent_mode_screen.dart` opens the held link after sign-in and clears it on back.
- Other external openers reviewed: YouTube player leave-gate (`video_actions.dart`, children already blocked) and Invite (parent-only route) — unchanged.

### C — Accurate deletion information (en, hi, gu)
- Help & Support FAQ answer rewritten in all three languages (no "anonymized media" claim; says deletion only counts as finished once photos are removed from storage).
- `settingsDeleteConfirmBody`, `removeChild*` strings rewritten to describe permanent deletion.
- Settings → Privacy & safety: removed "BALKAVACH shows no ads" and "Notifications never show your child's name or mission details" from the displayed list (both false today; strings left in ARB files, not shown).

### Deletion (decisions 2 and 3)
- New `app/services/account_deletion_service.py`; `DELETE /auth/account` rewritten; `DELETE /families/{f}/children/{c}` is now a password-confirmed permanent deletion (pause remains `PATCH is_active`). Full design, FK map, transaction/failure model and retention table: `ACCOUNT_DELETION_SPEC.md`.
- Found during the work: the previous `DELETE /auth/account` **always returned HTTP 500** after the password check (imported a non-existent `revoke_all_sessions`), so in-app account deletion has never worked in any deployed build of this code.
- App: password field in the child-deletion dialog; `FamilyRepository.deleteChild(familyId, childId, password)`.
- **Compatibility:** the new server requires a password for child deletion; old app builds (no body) get 403 and cannot delete. The old server ignores the new app's body and only deactivates. Deploy server and app together (B-07).

## 3. Files changed

Backend (modified): `app/api/v1/auth.py`, `app/api/v1/families.py`, `app/core/config.py`, `app/main.py`, `app/services/youtube_review_service.py`, `tests/test_api_auth_sessions.py` (one test now pauses via PATCH instead of DELETE — same intent).
Backend (new): `app/core/security_headers.py`, `app/services/account_deletion_service.py`, `tests/test_account_deletion.py`, `tests/test_security_headers.py`, `tests/test_trusted_channel_safety.py`.

Frontend (modified): `lib/features/authentication/data/auth_repository.dart` (doc comment), `lib/features/authentication/presentation/parent_mode_screen.dart`, `lib/features/child_profile/data/family_repository.dart`, `lib/features/child_profile/presentation/child_profile_screen.dart`, `lib/features/learning/presentation/learning_screen.dart`, `lib/features/settings/presentation/help_support_screen.dart`, `lib/features/settings/presentation/parent_settings_screen.dart`, `lib/l10n/app_{en,hi,gu}.arb` + generated `app_localizations*.dart`, `test/features/batch_repositories_test.dart`, `test/features/learning_test.dart`, `test/features/settings_timezone_test.dart`, `test/widgets/batch_screens_test.dart`.
Frontend (new): `lib/shared/platform/external_link_gate.dart`, `test/features/external_link_gate_test.dart`.

Docs (new, `docs/release/`): `PRODUCTION_READINESS_AUDIT.md` (updated), `PHASE_2_IMPLEMENTATION_REPORT.md`, `RELEASE_BLOCKERS.md`, `ACCOUNT_DELETION_SPEC.md`, `PRIVACY_POLICY_DRAFT.md`, `TERMS_AND_CONDITIONS_DRAFT.md`, `YOUTUBE_CHILD_PLAYBACK_PROPOSAL.md`, `PRODUCTION_CONFIG_CHECKLIST.md`.

No migration was added. No file was renamed or deleted.

Formatting: new/edited Dart files that were `dart format`-clean at HEAD were formatted. `learning_screen.dart`, `family_repository.dart` and `help_support_screen.dart` were **already unformatted at HEAD** and were left that way to avoid unrelated diff noise (`dart format --set-exit-if-changed .` would fail on them before and after this phase).

## 4. Tests added

| File | Tests | What they prove |
|---|---|---|
| `tests/test_trusted_channel_safety.py` | 64 | Rule table for every blocking and non-blocking flag; channel save publishes despite metadata/keyword flags and keeps them, never overrides a blocking flag, never reverses rejected/revoked, leaves unavailable/quarantined alone, still skips rights; re-trust restores approved-but-unpublished videos and keeps published ones published; discovery publishes uploads missing language/thumbnail/duration or with a keyword flag, never publishes live, not-made-for-kids or unknown-playability uploads. The 18 metadata/keyword/re-trust tests fail on the first Phase 2 version (the regression); the safety tests fail on HEAD. |
| `tests/test_security_headers.py` | 17 | Docs 404 by default; enabled only outside production; `debug` off in production; headers on JSON and errors; reset page keeps its CSP; route headers never overwritten; CORS checks. |
| `tests/test_account_deletion.py` (PostgreSQL) | 12 | Full purge incl. stored file; access ends immediately (parent, child, photo URL, login); wrong password deletes nothing; storage failure → 503 + rollback + successful retry; shared family keeps the other parent's child; other families untouched; child deletion removes only that child; password required; cross-family 404; children cannot delete; two parents deleting concurrently leave no orphan; concurrent second deletion → not found. |
| `test/features/external_link_gate_test.dart` | 15 | Safe-URI rules incl. malicious URLs; pending-link expiry; parent opens directly (web + YouTube); child YouTube blocked; unsafe never opens; cancelled gate; back-out; failed sign-in; success opens exactly once after sign-in. |
| Updated Flutter tests | — | Child-deletion dialog requires password and sends it; repository sends password and surfaces 503; child sees gate on learning link; parent opens directly; Settings no longer shows the two false claims. |

## 5. Test results (exact)

### 5.1 Backend — full suite on disposable PostgreSQL (schema at `0028_task_repeat_rule_jsonb` + local `audit_logs`)

| Run | Code | Result |
|---|---|---|
| Baseline | clean HEAD `d93370a` (temporary git worktree, since removed) | **143 failed, 1445 passed, 1 skipped** |
| Final | HEAD + Phase 2 | **144 failed, 1496 passed, 1 skipped** |

Diff of failing test IDs, final vs baseline: **no test fixed or broken by Phase 2** except `tests/test_mission_catalogue.py::test_the_weekday_theme_is_offered`, which is flaky (re-run 3× on the same code: pass, pass, fail; it seeds rotation with a random child UUID). Two failures introduced mid-phase (`test_api_contract::test_a_second_family_cannot_reach_the_first_familys_resources` — password checked before ownership leaked existence; `test_api_auth_sessions::test_deactivated_child_cannot_refresh` — used DELETE to pause) were fixed before the final run.

The 143 baseline failures are **pre-existing**; largest groups: `test_api_youtube.py` 46, `test_api_quizzes.py` 22, `test_api_admin.py` 21, `test_parent_interest_management_pg.py` 12, `test_api_parent_quiz_history.py` 9, `test_api_learning.py` 7. Sampled causes: tables missing from the reconstructed local schema (`admin_roles`, `educational_content`, …) and migration 0029 not applicable locally. They are **not** triaged in this phase and must not be read as "environment only" — earlier sessions found real regressions among them.

Targeted backend suites run after the last change: `test_api_contract`, `test_api_auth_sessions`, `test_account_deletion`, `test_security_headers`, `test_authorization_boundaries`, `test_api_uploads` → **77 passed**. YouTube unit suites (`test_trusted_channel_safety`, `test_youtube_auto_review`, `test_youtube_rules`) → **186 passed**.

Migrations: `alembic upgrade head` on the disposable DB **fails at 0029** (`constraint "star_transactions_transaction_type_check" … does not exist`) — pre-existing, blocker B-09.

### 5.2 Flutter — analyzer and targeted tests
- `flutter analyze lib test`: **2 issues, both pre-existing infos** in tests (`shorts_navigation_regression_test.dart:88` unawaited_futures, `watch_home_test.dart:351` prefer_const_constructors). No new issues.
- Targeted run (gate, learning, repositories, batch screens, parent mode, settings, help, localization audit + language switching, learning hub/quiz): **174 passed, 0 failed**.

### 5.3 Flutter — full suite: BLOCKED
Two full runs were invalid: `build/unit_test_assets` was deleted by another process during each run (2298 passed / 629 failed, then 1475 / 1452; failures dominated by `Unable to load asset: "AssetManifest.bin"` and `shaders/ink_sparkle.frag`). No repository code deletes that folder. A failing file re-run in isolation passed 19/19. A clean full-suite baseline needs a run with nothing else building in this checkout (B-10).

## 6. Not done / needs the owner
See `RELEASE_BLOCKERS.md`. Most important: privacy/terms publication (B-01..B-03), web deletion page (B-04), YouTube decision (B-05), retention periods (B-06), review/commit/deploy together (B-07), re-check of previously force-published videos (B-08).
