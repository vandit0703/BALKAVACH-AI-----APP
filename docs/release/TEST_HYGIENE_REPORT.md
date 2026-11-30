# BALKAVACH — Test Hygiene Report (Phase 3.5 Final)

- **Date:** 2026-11-30
- **Baseline HEAD:** `ef84076e2858aac9f3d5c865e26f97b0a39a8d2b` (plus local Phase 1–3 changes)
- **Scope:** Full Flutter suite, full Backend suite, obsolete test repair, `families.py` contract review, and classification of all 53 backend baseline failures.

---

## 1. Obsolete Tests Reviewed & Repaired (0 Tests Deleted)

| File & Test | Decision | Justification & Coverage Impact |
|---|---|---|
| `tests/test_video_recommendations_and_integrity.py::test_alembic_single_head_includes_0022` | **Repaired** | Previously hardcoded `heads == ["0022_production_readiness"]`. Rewritten to verify `len(heads) == 1` and that `0022_production_readiness` is an ancestor in `script.walk_revisions("base", heads[0])`. Retains single-head + `0022` ancestry coverage without breaking on newer migrations (`0023`–`0031`). |
| `tests/test_api_youtube.py::test_old_verification_does_not_hide_the_video` | **Repaired** | Previously called non-existent helpers (`_child_feed`, `api.session_factory`, `youtube.import_video`, `youtube.approve(..., by=...)`). Note: `test_child_browsing_without_approval.py::test_old_verification_does_not_hide_the_video_and_recheck_refreshes_metadata` already covered feed visibility + recheck, but not `approved_stale` diagnostics. Rewritten against real `ApiHarness` endpoints (`/admin/videos/youtube/import`, `/diagnostics`, `/recheck`, `_feed_ids`) so both feed visibility and stale diagnostics are covered. |

---

## 2. `families.py` OpenAPI & Request Body Contract Review

Inspected `DELETE /api/v1/families/{family_id}/children/{child_id}` (`Body(default=None)` → `Body(default_factory=_ChildDeleteBody)`):
- **OpenAPI schema:** `requestBody` remains optional (`required` omitted); schema simplifies from `anyOf: [_ChildDeleteBody, null]` to `$ref: #/components/schemas/_ChildDeleteBody` (`{"password": {"type": "string", "default": ""}}`), which also resolves `test_authorization_boundaries.py::test_no_route_accepts_email_and_pin_to_issue_a_session`.
- **Missing request body:** Returns `404` for non-member/other family; `403 password_verification_failed` for own family.
- **Empty JSON `{}`:** Returns `404` for other family; `403` for own family.
- **Invalid JSON:** Returns `422`.
- **Conclusion:** Intended API contract is 100% preserved.

---

## 3. Classification of All 53 Backend Baseline Failures (from `task-538`)

| Test File & Test(s) | Count | Exact Failure Reason | Env/Schema vs App Defect | Test Needs Repair? | App Needs Fix? | Release Risk |
|---|---|---|---|---|---|---|
| `test_api_achievements.py::test_awarding_is_idempotent_when_called_repeatedly`, `test_concurrent_awards_unlock_a_badge_once` | 2 | `award_qualifying_badges` returns `set()` in local reconstructed DB | Env/schema or seed gap (unverified locally) | No | Investigate in Phase 6 | Low |
| `test_api_admin.py::test_content_manager_can_manage_content_but_not_users`, `test_category_management_and_visibility` | 2 | Missing `educational_content` / seed categories in local reconstructed DB | Env/schema gap | No | No | Low |
| `test_api_admin.py::test_user_listing_search_and_status`, `test_preset_tasks_admin_crud_and_parent_library`, `test_badge_edit_and_educational_content_edit`, `test_role_assignment_cannot_remove_the_last_super_admin`, `test_admin_me_reports_roles_and_effective_permissions` | 5 | `AdminUserPublic.last_login_at` required without default (`M-06`) + local `admin_roles` schema differences | App schema/DTO defect (`M-06`) + local env | No | Yes (`last_login_at` default) | Medium |
| `test_api_learning.py` (5 tests) | 5 | Missing `educational_content` / categories in local reconstructed DB | Env/schema gap | No | No | Low |
| `test_api_parent_mode.py::test_parent_mode_session_is_labelled_short_lived_and_linked_to_the_child` | 1 | `device_label` is `None` in local reconstructed `auth_sessions` | Env/schema gap | No | No | Low |
| `test_api_progress_reports.py::test_weekly_report_totals_categories_and_scope` | 1 | `StopIteration` / missing seeded category data in local DB | Env/schema gap | No | No | Low |
| `test_api_youtube.py::test_trusted_channel_discovers_future_uploads_and_keeps_formats_separate` | 1 | `YouTubeTrustedChannelPublic.channel_title` required `str` while DB allows `NULL` (`M-05`) | App defect (`M-05`) | No | Yes (`channel_title: str \| None`) | Medium |
| `test_api_youtube.py::test_child_watch_history_is_independent_and_completed_shorts_stay_listed`, `test_stale_verification_hides_the_video`, `test_auto_approval_is_safe_when_the_age_band_is_unset`, `test_channel_discover_more_is_restricted_to_selected_channel_and_not_global` | 4 | Assertion drift vs current behavior (age-band message text, stale-verification rule, discover-more count) | Test drift / owner decision needed | Yes | Owner decision | Low |
| `test_api_youtube.py::test_old_verification_does_not_hide_the_video` | 1 | **Repaired in this batch** (previously broken helper names) | Test defect (fixed) | **Fixed** | No | None |
| `test_cli_seed_daily_missions.py::test_an_invalid_catalogue_is_reported_and_nothing_is_written` | 1 | Monkeypatched lambda arity mismatch in test | Test defect | Yes | No | Low |
| `test_e2e_core_journey.py::test_parent_child_mission_reward_journey` | 1 | Calls undefined `login` helper in test | Test defect | Yes | No | Low |
| `test_flows_integration.py::test_auth_registration_and_login_on_isolated_database`, `test_task_approval_awards_once_and_retries_do_not_duplicate`, `test_playback_heartbeat_consumes_no_more_than_entitlement` | 3 | Harness attribute error (`'users'` has no `.user`), 5★ vs 10★ expectation, missing `video_watch_sessions` | Test defect + owner decision + env | Yes | Owner decision (5★ vs 10★) | Low |
| `test_mission_catalogue.py::test_the_weekday_theme_is_offered`, `test_mission_catalogue_expansion.py` (3 tests) | 4 | Weekday-theme catalogue rotation assertion mismatch | Possible rotation regression / test drift | Investigate | Investigate in Phase 6 | Low |
| `test_mission_video_entitlements.py` (4 tests) | 4 | Fake-object `TypeError: Boolean value of this clause` in unit test | Test defect (SQL clause vs fake) | Yes | No | Low |
| `test_notification_preferences.py::test_every_push_template_type_has_a_category` | 1 | `panda_chat_access_requested` missing preference category (`M-07`) | App defect (`M-07`) | No | Yes | Low |
| `test_parent_interest_management_pg.py` (12 tests) | 12 | Interest requests return `[]` / no notifications in local reconstructed DB | Env/schema gap (missing `pending_interest_requests` / `0022` graph) | No | Verify on prod schema | Low |
| `test_video_recommendations_and_integrity.py::test_alembic_single_head_includes_0022` | 1 | **Repaired in this batch** (hardcoded `0022` head) | Test defect (fixed) | **Fixed** | No | None |
| `test_video_time_alerts.py::test_yesterdays_grant_has_expired` | 1 | Expiry boundary / behavior drift | Owner decision / test drift | Yes | Owner decision | Low |
| `test_video_timezone.py` (3 tests) | 3 | Missing `video_watch_sessions` table in local reconstructed DB | Env/schema gap | No | No | Low |

**Total accounted for:** `50` remaining baseline failures in the final full run (`2` repaired in this batch — `test_alembic_single_head_includes_0022` and `test_old_verification_does_not_hide_the_video` — both confirmed passing in the full suite; `test_mission_catalogue.py::test_the_weekday_theme_is_offered` passed in the final run). `M-05`, `M-06`, and `M-07` remain explicitly identified as application defects until fixed and verified.

---

## 4. Before / After Verification Results

| Suite | Before Phase 3.5 | After Final Verification (`task-610`) |
|---|---|---|
| **Flutter (`flutter test --no-pub -j 2`)** | **2,928 passed, 2 skipped, 0 failed** | **2,928 passed, 2 skipped, 0 failed** (no Flutter files changed since verified run) |
| **Targeted Backend Suites (`task-597`)** | — | **66 passed, 0 failed** (32.00s) | `test_alembic_single_head_includes_0022`, `test_old_verification_does_not_hide_the_video`, `test_account_deletion.py`, `test_authorization_boundaries.py`, `test_trusted_channel_safety.py`, `test_api_contract.py`, `test_public_delete_and_consent.py` |
| **Full Backend (`scripts/testenv.py test -- -q`)** | **1,683 passed, 54 failed, 1 skipped** | **1,687 passed, 50 failed, 1 skipped** (516.39s, total 1,738; both repaired tests passed in full suite) |
