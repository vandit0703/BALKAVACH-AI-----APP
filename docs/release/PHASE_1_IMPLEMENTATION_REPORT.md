# BALKAVACH — Phase 1 Implementation Report

- **Date:** 2026-11-30
- **Baseline:** `main` @ `ef84076e2858aac9f3d5c865e26f97b0a39a8d2b` (working tree clean at phase start)
- **Status:** Implemented and tested locally against disposable PostgreSQL (`127.0.0.1:55432/balkavach_test`) and `fakeredis` (`redis://127.0.0.1:56379/0`). **Not committed, pushed, or deployed.**
- **Next Gate:** **STOP** — awaiting owner review and explicit approval before starting Phase 2.

---

## 1. Exact Files Changed

### Modified
- `balkavach-backend/app/api/v1/auth.py` — replaced broken `delete_account` (which imported non-existent `revoke_all_sessions`) with rate-limited, password-verified call to `account_deletion_service.delete_parent_account`.
- `balkavach-backend/app/api/v1/families.py` — updated `DELETE /api/v1/families/{family_id}/children/{child_id}` to require family/child authorization (404 before password check), rate-limiting, and parent password verification before calling `account_deletion_service.delete_child_profile`. `PATCH /api/v1/families/{family_id}/children/{child_id}` (`{"is_active": false}`) remains separate for pausing/deactivating a child.
- `balkavach-backend/app/db/base.py` — registered `AccountDeletionJob` (`account_deletion_jobs`) in `MODEL_TABLES`.
- `balkavach-backend/app/services/youtube_review_service.py` — removed `made_for_kids = True` and `screening_flags = []` overwrites in `_apply_trusted_channel_defaults`, added `_trusted_channel_blocker`, and updated `_force_publish_for_trusted_channel` so trusted channels never override `rejected`/`revoked` or safety/availability blocks.
- `balkavach-backend/app/core/config.py` — added `api_docs_enabled: bool = False` and `validate_production_config(cfg)`.
- `balkavach-backend/app/main.py` — disabled `/docs`, `/redoc`, `/openapi.json` and `debug` in production, registered `SecurityHeadersMiddleware`, and invoked `validate_production_config(settings)` in `lifespan`.
- `balkavach-backend/alembic/versions/0029_allow_quiz_passed_star_transaction.py` — changed `DROP CONSTRAINT` to `DROP CONSTRAINT IF EXISTS` in both `upgrade()` and `downgrade()` so it does not fail when a database lacks the legacy constraint name.
- `balkavach-backend/tests/test_api_auth_sessions.py` — updated `test_deactivated_child_cannot_refresh` to use `PATCH` `{"is_active": false}` for child deactivation.

### Added
- `balkavach-backend/app/services/account_deletion_service.py` — durable two-phase DB + storage deletion service (`delete_parent_account`, `delete_child_profile`, `purge_job_storage`, `process_pending_deletion_jobs`).
- `balkavach-backend/alembic/versions/0030_account_deletion_jobs.py` — creates `account_deletion_jobs` table and indexes.
- `balkavach-backend/app/core/security_headers.py` — `SecurityHeadersMiddleware` setting `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, default `Content-Security-Policy`, and `Strict-Transport-Security` (in production/HTTPS).
- `balkavach-backend/tests/test_account_deletion.py` — 8 integration tests covering parent/child deletion, shared-family preservation, storage unavailability, partial deletion + retry, DB failure rollback, duplicate deletion, and concurrent upload cleanup.
- `balkavach-backend/tests/test_trusted_channel_safety.py` — 28 unit + HTTP API integration tests covering eligible auto-publish, metadata/keyword preservation, all blocking safety flags/states, re-trust, and non-trusted moderation.
- `balkavach-backend/tests/test_security_headers.py` — 4 tests for security headers, API docs gating, and production config validation.

---

## 2. Root Cause of Every Fixed Issue

| Issue | Root Cause | Status |
|---|---|---|
| **1.1 Account deletion HTTP 500** | `auth.py` imported `revoke_all_sessions` from `app.services.session_service`, which did not exist; it also only soft-deleted PII and retained proof photos/activity. | **Implemented and tested** |
| **1.1 Child deletion only paused** | `DELETE /families/{id}/children/{child_id}` delegated to `update_child(is_active=False)` without password confirmation or data removal. | **Implemented and tested** |
| **1.2 Trusted-channel safety bypass** | `_force_publish_for_trusted_channel` moved `rejected`/`revoked` back to `approved`, and `_apply_trusted_channel_defaults` overwrote `review.made_for_kids = True` and `review.screening_flags = []`. | **Implemented and tested** |
| **1.3 API docs & debug in production** | `FastAPI(...)` in `app/main.py` left `/docs`, `/redoc`, `/openapi.json` enabled unconditionally and did not validate production settings at startup. | **Implemented and tested** |
| **1.3 Missing security headers** | `app/main.py` had only `CORSMiddleware` and no response security headers middleware. | **Implemented and tested** |
| **1.4 Migration `0029` failure** | `0029_allow_quiz_passed_star_transaction.py` executed `DROP CONSTRAINT star_transactions_transaction_type_check` unconditionally, failing on schemas without that exact constraint name. | **Implemented and tested** |

---

## 3. Implementation & Deletion Recovery Design

### Durable Two-Phase Deletion (`account_deletion_service.py` + `0030_account_deletion_jobs`)
1. **Transaction 1 (Database Lock, Delete, and Durable Job Creation):**
   - Locks target `families` in deterministic UUID order (`FOR UPDATE`), then locks `users` / `child_profiles` and `proof_uploads` (`FOR UPDATE`).
   - **Shared-family handling:** If another active parent (`User.role == "parent"`, `User.is_active == True`, `FamilyMember.is_active == True`) remains in a family, only the departing parent's membership and personal rows are removed; the family, children, and shared data are preserved. If no active parent remains, the entire family and all dependent child data are deleted in dependency order.
   - **FK safety:** Clears nullable references and attempts physical deletion of `users` inside a `BEGIN NESTED` savepoint; if a preserved shared family still holds a `NO ACTION` FK (e.g., `tasks.created_by`), the `users` row is irreversibly tombstoned (`deleted-<uuid>@deleted.invalid`, `password_hash = "!"`, `is_active = False`, PII cleared).
   - **Durable job:** Inserts an `AccountDeletionJob` row (`status = "pending_storage"`, `pending_storage_keys = [...]`, UUIDs/counts only, no PII) and commits Transaction 1.
   - If Transaction 1 fails, it rolls back cleanly and **no storage objects are touched**.
2. **Phase 2 (Idempotent Storage Purge & Receipt):**
   - `purge_job_storage` locks the job row (`FOR UPDATE`), deletes each key via `get_storage_provider().delete(key)`, and removes succeeded keys from `pending_storage_keys`.
   - If storage is unavailable or fails mid-batch, the remaining keys stay in `pending_storage_keys`, `status` is set to `"storage_retry_pending"`, `attempts` and `last_error` are recorded, and the API returns **HTTP 503 `deletion_incomplete`** (never falsely returning 204).
   - `process_pending_deletion_jobs(session)` retries any `"pending_storage"` or `"storage_retry_pending"` jobs idempotently.
   - Once all keys are purged, `status` becomes `"completed"`, `completed_at` is set, and a PII-free `audit_logs` receipt (`account.deleted` or `child.deleted`) is written.
3. **Concurrent Uploads:**
   - Because `child_profiles` / `families` are locked `FOR UPDATE` during Transaction 1, any concurrent `create_proof_upload` either commits before the lock (and is caught in `pending_storage_keys`) or blocks until Transaction 1 commits, fails its FK insert, and deletes its own orphaned storage object.

---

## 4. Database Changes and Migration Requirements

- **Modified:** `0029_allow_quiz_passed_star_transaction.py` (`DROP CONSTRAINT IF EXISTS`).
- **Added:** `0030_account_deletion_jobs.py` (creates `account_deletion_jobs` table + 2 indexes).
- **Alembic graph check:** Single head `0030_account_deletion_jobs (head)` verified. Tested `upgrade head` from `0028` -> `0029` -> `0030`, `downgrade` `0030` -> `0029`, and `upgrade` `0029` -> `0030` on disposable PostgreSQL.
- **Note for deployment:** Do **not** run against production without explicit authorization. Production DB revision must be verified first.

---

## 5. Test Results & Verification Evidence

All tests ran against the disposable local PostgreSQL (`127.0.0.1:55432/balkavach_test`) and `fakeredis` (`redis://127.0.0.1:56379/0`) via `scripts/testenv.py`:

| Suite / Command | Passed | Failed | Skipped | Notes |
|---|---|---|---|---|
| `tests/test_account_deletion.py` | 8 | 0 | 0 | **Implemented and tested** (wrong password, full purge, shared family, child delete, storage 503/partial retry, duplicate idempotency, DB commit failure, concurrent upload cleanup). |
| `tests/test_trusted_channel_safety.py` | 28 | 0 | 0 | **Implemented and tested** (auto-publish, 5 metadata/keyword preservation cases, 20 blocking conditions, re-trust, non-trusted unchanged, HTTP API integration). |
| `tests/test_security_headers.py` | 4 | 0 | 0 | **Implemented and tested** (security headers, `/docs` & `/openapi.json` disabled, prod config validation). |
| `tests/test_api_auth_sessions.py` | 14 | 0 | 0 | **Passed** |
| `tests/test_api_contract.py` | 13 | 0 | 0 | **Passed** |
| `tests/test_password_reset_page.py` | 4 | 0 | 0 | **Passed** |
| **Combined Phase 1 focused run** | **71** | **0** | **0** | Command: `scripts/testenv.py test -- tests/test_account_deletion.py tests/test_trusted_channel_safety.py tests/test_security_headers.py tests/test_api_auth_sessions.py tests/test_api_contract.py tests/test_password_reset_page.py -q` |
| `tests/test_api_youtube.py` | 41 | 6 | 0 | **Baseline match:** The 6 failures are identical to the pre-existing Phase 0 baseline (`RELEASE_BLOCKERS.md` B-15, B-16). Zero new failures introduced. |

---

## 6. Remaining Failures & Risks

- **Pre-existing backend baseline failures:** 6 failures in `test_api_youtube.py` (B-15 `channel_title` NULL validation, B-16 broken/obsolete tests & assertion drift) and the remaining pre-existing failures from Phase 0 §8 were not modified in Phase 1.
- **Flutter client compatibility (not yet updated in Phase 1):** `balkavach-frontend/lib/features/child_profile/data/family_repository.dart` (`deactivateChild`) currently calls `DELETE /api/v1/families/{id}/children/{child_id}` without a `{"password": ...}` body. Backend and frontend must be aligned before release.
- **Background retry scheduling:** `process_pending_deletion_jobs(session)` is implemented and tested, and should be wired to a periodic worker/cron in deployment so `storage_retry_pending` jobs retry automatically after transient storage outages.
- **Previously force-published videos in production (H-12):** Any videos force-published before this fix should be audited after deployment.
