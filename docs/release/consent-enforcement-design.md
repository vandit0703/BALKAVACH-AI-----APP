# Server-side consent enforcement and withdrawal — design (2026-12-01)

Status: implemented locally, uncommitted, not deployed. Consent version stays `2026-10-draft`.

## 1. Architecture as found

- **Storage:** `consent_records` (`family_id`, `child_id`, `parent_user_id`, `consent_type`, `document_version`, `accepted`, `accepted_at`, `revoked_at`, `created_at`). The same table also holds the per-child `panda_voice` and `panda_chat_access` grants, which their own services write.
- **Required versions:** `app_settings.consent_versions` (admin-editable with `settings:write`, audited; default `{"parent_guardian_terms": "2026-10-draft"}`), published at `GET /api/v1/app-config`.
- **Consent API** (`/api/v1/settings/...`): `POST families/{id}/consents`, `GET families/{id}/consents`, `GET families/{id}/consent-status`, `POST consents/{id}/revoke`.
- **Gaps before this change:**
  1. `POST …/consents` accepted any `consent_type`, any `document_version`, `accepted=false` and a `child_id`. A client could forge a `panda_voice` grant with any version and skip the disclosure flow.
  2. Nothing on the server checked consent. Children could be created, and children could use the app, with no record at all.
  3. Re-posting the same version created duplicate active records.
  4. `consent-status` counted records from parents who had left the family.
- **Child-profile creation paths:** one route, `POST /api/v1/families/{id}/children`. The admin API has no create route; admin `PATCH /admin/children/{id}/status` only toggles `is_active`.
- **Child-token paths:** child login (`POST /auth/login` with `username`), `POST /auth/children/{id}/session` (parent hands over device), `POST /families/{id}/children/{cid}/link-code` plus `POST /auth/child-link/redeem`, and `POST /auth/refresh`.
- **Child-data endpoints:** 49 routes use `require_child`. Others use `get_current_user` and branch on role: progress, rewards lists, task lists, uploads, notifications, settings/me, logout. So the only complete chokepoint for child tokens is `get_current_user`.
- **Account deletion:** deletes the departing parent's own `consent_records`, including those for a family preserved for a co-parent.

## 2. Consent state model

`ENFORCED_TYPE = "parent_guardian_terms"`. Other configured types are validated and reported in `consent-status` but do not gate access. The app records only the enforced type, so gating on others would lock every family out.

A record **counts** when: type = enforced; `accepted` true; `revoked_at` null; `document_version` = the currently required version; `parent_user_id` is an **active parent member** of that family.

- **Parent consent** (family F, parent P): P has a counting record for F.
- **Family consent** (family F): any active parent member of F has a counting record.

Family consent is therefore lost when the version changes, when the only consenting parent revokes, or when the only consenting parent leaves or deletes the account. The remaining co-parent must then consent. This is deliberate: the person who consented is gone.

## 3. What is gated

Error for every gate: **HTTP 403** `{"error": {"code": "consent_required", "message": …, "details": {"consent_type", "required_version", "scope": "parent"|"family"}}}`.

| Gate | Requires | Routes |
|---|---|---|
| Create child | **parent** consent of the acting parent | `POST /families/{id}/children` |
| Child tokens | family consent | child login, `POST /auth/children/{id}/session`, link-code create, link-code redeem |
| Every child request | family consent | `get_current_user` for role `child`, except `POST /auth/logout` and `POST /notifications/devices/unregister` (security: let a device sign out and stop pushes) |
| Parent changes to a child | family consent | `PATCH /families/{id}/children/{cid}`, `PUT …/credentials`, `PUT …/interests` |
| Parent processing that awards or targets children | family consent | `POST /tasks`, `PATCH /tasks/{id}`, `POST /reviews/submissions/{id}`, redemption approve/reject/fulfill |
| Push to children | family consent | push delivery skips child recipients (in-app row still stored) |

`POST /auth/refresh` is not separately gated: a refreshed child token is refused by the per-request gate.

**Always allowed for parents** (consent management, access to existing data, deletion, security): all reads of family data, `POST/GET consents`, `consent-status`, `revoke`, delete child (`DELETE /families/{id}/children/{cid}`), revoke child sessions, delete account (in app, `/delete-account`, OTP flow), delete task, reward catalogue, settings, notifications, invites, family creation, parent mode, logout, Panda voice/chat consent changes.

A rollout switch, `CONSENT_ENFORCEMENT_ENABLED` (default `true`), turns gates off in an emergency. Validation of `POST …/consents` always applies. `python -m app.cli consent-coverage` (read-only) counts families with children but no family consent, so the impact can be measured **before** deploying.

## 4. Withdrawal behaviour

| Area | Effect of withdrawal (no family consent) |
|---|---|
| Child login | Refused (`consent_required`). Existing child tokens are refused on every request. Sessions are **not** revoked, so re-consent restores access without signing in again. |
| Parent access | Unchanged for reading, consent management, deletion, settings. Gated only for the processing rows above. |
| Child-profile creation | Refused. |
| Existing child data | **Kept, not deleted.** Readable by parents. |
| Mission submissions / reviews | No new submissions (child blocked). Pending submissions cannot be reviewed until re-consent. |
| Uploaded photos | No new uploads. Existing photos kept and visible to parents. |
| Notifications | No pushes to children. In-app rows are still stored. Parents still notified. |
| Account / child deletion | Always available. Deletion is the only path that removes data. |
| Re-consent | Accepting the current version from an active parent restores everything immediately. |

Revocation never deletes data automatically.

## 5. Consent submission rules (`POST …/consents`)

- `consent_type` must be a key of the server's `consent_versions`; otherwise 422 `unsupported_consent_type`. Panda types cannot be posted here.
- `document_version` must equal the server's current version for that type; otherwise 422 `consent_version_mismatch` (details give `required_version`). Old or future versions are rejected.
- `accepted` must be `true` (422 `consent_not_accepted`). Withdrawal goes through revoke.
- `child_id` is not accepted for these family-level documents (422 `consent_child_not_supported`).
- The parent must be an active member of the family (404 otherwise, unchanged).
- Idempotent: if this parent already has a counting record for this type and version, it is returned with 200 and no duplicate is created. Requests are serialised on the family row.
- The server sets `accepted_at`.

## 6. Open decisions (operator / legal)

1. Gate other configured consent types (e.g. a separate `privacy_policy`) once the app records them?
2. Account deletion erases the departing parent's consent records. Should proof of consent be kept (anonymised) for a period?
3. Should withdrawal also revoke child sessions or devices (stricter, but re-consent then needs a new sign-in)?
4. Existing production families without a server record lose child access on deploy. Run `consent-coverage` first, and decide whether to ship with the switch on.
