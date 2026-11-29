# Account and Child Deletion — Specification

- **Status:** implemented locally 2026-11-29 (uncommitted, not deployed). Web deletion request page: **not built** (see RELEASE_BLOCKERS.md B-04).
- **Code:** `balkavach-backend/app/services/account_deletion_service.py`; endpoints in `app/api/v1/auth.py` (`DELETE /api/v1/auth/account`) and `app/api/v1/families.py` (`DELETE /api/v1/families/{family_id}/children/{child_id}`).
- **Tests:** `balkavach-backend/tests/test_account_deletion.py` (12 tests, disposable PostgreSQL).
- **Approved rules (owner, 2026-11-29):** delete children's task-proof photos, storage objects, personal records and associated personal data; keep only records with a documented legal or security necessity, irreversibly anonymized where possible, with a defined retention period; never invent a retention period.

## 1. What existed before

- `DELETE /auth/account` *intended* to anonymize names and keep everything else (photos, submissions, ledgers, history). **It never worked:** it imported `revoke_all_sessions` from `app.services.session_service`, which does not exist, so every confirmed request failed with HTTP 500 after the password check.
- `DELETE /families/{id}/children/{child_id}` only set `is_active = false`.

## 2. Endpoints

| Endpoint | Who | Confirmation | Success | Failure |
|---|---|---|---|---|
| `DELETE /api/v1/auth/account` body `{"password"}` | Parent (own account) | Account password; 5 wrong attempts / 15 min per account (`password_change_limiter`, key `account-delete:<id>`) | `204` after DB **and** storage deletion | `403 password_verification_failed`; `404 account_not_found` (concurrent deletion already done); `503 deletion_incomplete` (storage failed, nothing committed); `429` rate limit |
| `DELETE /api/v1/families/{family_id}/children/{child_id}` body `{"password"}` | Active parent member of that family | Same; key `child-delete:<id>` | `204` after DB **and** storage deletion | `404` if not the caller's family/child (checked **before** the password, so other families' IDs are never confirmed); `403` wrong password; `503 deletion_incomplete` |
| `PATCH /api/v1/families/{family_id}/children/{child_id}` `{"is_active": false}` | Parent | none | Pauses child mode, keeps data (unchanged behaviour) | — |

Children cannot call either deletion endpoint (403).

## 3. Scope of an account deletion

For parent **P**:

1. Families where P is a member are locked `FOR UPDATE` (id order).
2. For each family: if another **active parent** remains, P only leaves it (the family, its children and their data stay with that parent). Otherwise the **whole family is deleted** (§4).
3. P's own rows are deleted: `auth_sessions`, `device_tokens`, `notifications`, `user_settings`, `auth_otp_challenges`, `parent_email_verifications`, `password_reset_tokens`, `family_members`, `user_admin_roles`, `child_link_codes` P created, `consent_records` P gave, `audit_logs` where P is actor or entity. `content_reports.reported_by` and `auth_sessions.issued_by` are set to NULL.
4. P's `users` row is deleted. If the live schema still references it (e.g. P reviewed missions in a family that stays with another parent — `task_reviews.reviewed_by`, `tasks.created_by`, `rewards.created_by`, `families.created_by` are `NO ACTION` in the local schema), it is turned into an **irreversible tombstone**: email `deleted-<uuid>@deleted.invalid`, name `Deleted user`, `username`, `phone_number`, `parent_pin_hash`, `email_verified_at`, `avatar_url` cleared, `password_hash = "!"` (matches no password), `is_active = false`.

## 4. Scope of a family / child deletion

Child **C** (child user **U**):

| Data | Action |
|---|---|
| `proof_uploads` of C (rows **and storage objects** `proofs/<family_id>/<uuid>.<ext>`) | deleted |
| Tasks assigned only to C (`tasks.assigned_child_id`) and all their submissions, reviews, mission watch sessions | deleted |
| `quiz_attempt_answers`, `quiz_attempts`, `quiz_reward_grants` | deleted |
| `task_submissions`, `task_reviews` of C's submissions | deleted |
| `star_transactions`, `xp_transactions`, `video_access_entitlements` | deleted |
| `mission_video_watch_sessions`, `video_watch_sessions`*, `video_play_tickets`*, `child_video_watch_history`, `child_video_daily_usage` | deleted |
| `daily_mission_assignments`, `redemption_requests`, `consent_records`, `child_link_codes` | deleted |
| `child_activity_days`, `child_progress`, `child_streaks`, `child_badges` | deleted |
| `audit_logs` with entity = C | deleted |
| `child_profiles` row | deleted |
| U's sessions, device tokens, notifications, settings, memberships, audit rows | deleted |
| U's `users` row | deleted (tombstoned only if the live schema still references it) |

\* tables that exist in production code paths but not in the local test schema; handled when present.

A family with no remaining parent additionally loses: remaining `proof_uploads` (rows + objects), all `tasks` and their dependents, `rewards` and their `redemption_requests`, `daily_mission_assignments`, `consent_records`, `child_link_codes`, `family_settings`, `family_members`, `audit_logs` with entity = family, and the `families` row.

No step relies on `ON DELETE CASCADE`: the local schema is a reconstruction, production FK rules for baseline tables are **UNKNOWN**, so every dependent table is deleted explicitly in dependency order. Each table is optional (`has_model`), because production's schema is reflected at runtime.

## 5. Foreign keys mapped (local disposable schema at revision 0028)

References into the deleted entities, with their ON DELETE rule in the **local reconstruction** (production unverified):

- `child_profiles` ← child_activity_days, child_badges, child_link_codes, child_progress, child_streaks, child_video_daily_usage, child_video_watch_history, consent_records, daily_mission_assignments, proof_uploads, quiz_attempts, quiz_reward_grants, star_transactions, task_submissions, video_access_entitlements, xp_transactions [CASCADE]; mission_video_watch_sessions [RESTRICT]; redemption_requests [NO ACTION]; tasks.assigned_child_id [SET NULL]
- `families` ← child_link_codes, child_profiles, consent_records, daily_mission_assignments, family_members, family_settings, proof_uploads, rewards, tasks [CASCADE]
- `users` ← auth_otp_challenges, auth_sessions.user_id, child_link_codes.created_by, child_profiles.user_id, device_tokens, family_members, notifications, parent_email_verifications, password_reset_tokens, proof_uploads.uploaded_by, user_settings [CASCADE]; consent_records.parent_user_id, families.created_by, redemption_requests.reviewed_by, rewards.created_by, task_reviews.reviewed_by, tasks.created_by, videos.created_by/uploaded_by [NO ACTION]; app_settings.updated_by, auth_sessions.issued_by, child_profiles.interests_updated_by, content_reports.*, preset_tasks.created_by, quizzes.created_by, youtube_* [SET NULL]
- `task_submissions` ← task_reviews [CASCADE]; proof_uploads, star_transactions, video_access_entitlements, xp_transactions [SET NULL]
- `tasks` ← task_submissions [CASCADE]; mission_video_watch_sessions [RESTRICT]; daily_mission_assignments, video_access_entitlements [SET NULL]
- `rewards` ← redemption_requests [NO ACTION]

## 6. Transaction, failure and retry model

All database work runs in **one transaction**:

1. Lock families → re-read and lock the parent row (a deletion already committed by a concurrent request yields `404 account_not_found`).
2. Delete rows, recording the proof-photo storage keys (`SELECT … FOR UPDATE` on `proof_uploads`).
3. Delete the storage objects (idempotent: a missing file or S3 key is not an error).
4. Write the deletion receipt, then **commit**.

- Storage failure → `StorageDeletionError` → rollback → `503 deletion_incomplete`. The account stays usable so the parent can retry. Objects already removed simply make those photos return 404 until the retry.
- Database failure → rollback → generic 500; retry is safe.
- `204` is returned **only** after both the storage and the database deletions succeeded.
- Access ends at commit: sessions and device tokens are deleted in the same transaction and `get_current_user` rejects inactive or missing users, so outstanding access tokens (30-minute JWTs) stop working immediately.
- A photo uploaded *during* a deletion: its row insert waits on the locked child row and then fails its FK check after the child is deleted; `create_proof_upload` then deletes its own object. **Depends on production having the `proof_uploads.child_id` FK** (UNKNOWN).

### Concurrency (tested)
- Two parents of the same family deleting at once: family rows are locked, so the second sees the first's membership gone and deletes the family; no orphaned child (`test_two_parents_deleting_at_once_leave_no_orphaned_child`).
- A second deletion of the same account after the first committed: `LookupError` → 404 (`test_concurrent_second_deletion_of_the_same_account_finds_nothing`).

## 7. What is kept, and why

| Kept | Content | Reason | Retention |
|---|---|---|---|
| Deletion receipt (`audit_logs` action `account.deleted` / `child.deleted`) | UUIDs and counts only (`children_deleted`, `families_deleted`, `photos_deleted`); no names, emails or content | Proof that a deletion request was honoured | **OWNER ACTION** — no legal basis or period documented |
| Parent `users` tombstone (only when still referenced by a family that stays with another parent) | UUID, role, timestamps; no personal data | Referential integrity of the other parent's records | Until that family is deleted. **OWNER ACTION** to confirm |
| Records of a family that stays with another parent | That family's data | Belongs to the remaining parent | Governed by that parent's account |

Nothing else is retained by the application database. Not covered by this code (**OWNER ACTION / UNKNOWN**):
- **Database backups and snapshots** (provider, frequency, rotation) — deleted data persists until backups expire.
- **Server / reverse-proxy logs** (may contain IP addresses and request paths with UUIDs).
- **Redis** rate-limit and lockout keys (expire by TTL; keys are derived from account IDs and client addresses).
- **Email provider** copies of sent OTP/reset emails.
- **Firebase Cloud Messaging** registration on Google's side.
- **Object-storage versioning** (if S3 bucket versioning is enabled, deleted objects remain as old versions).

## 8. Not yet implemented
- Public **web** deletion request page (`/delete-account`) with secure requester verification — required by Google Play. Proposed design: email-OTP verification using the existing `auth_otp_challenges` mechanism, then the same `delete_parent_account` service; no deletion by unauthenticated form submission.
- Deletion confirmation email.
