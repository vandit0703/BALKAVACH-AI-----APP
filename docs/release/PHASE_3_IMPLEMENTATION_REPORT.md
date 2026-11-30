# BALKAVACH — Phase 3 Implementation Report

- **Date:** 2026-11-30
- **Baseline:** `main` @ `ef84076e2858aac9f3d5c865e26f97b0a39a8d2b` (plus local Phase 1–3 changes; **nothing committed, pushed, published, or deployed**)
- **Next Gate:** **STOP** — awaiting owner review, owner-action inputs, and legal review before Phase 4 or publication.

---

## 1. Exact Files Changed in Phase 3

### Modified
- `balkavach-backend/app/integrations/email.py` — added `send_account_deletion_code(email, otp, *, minutes)`.
- `balkavach-backend/app/services/account_deletion_service.py` — added `issue_deletion_code` and `confirm_deletion_with_code` reusing `AuthOtpChallenge` (`purpose='account_delete'`) and `delete_parent_account`.
- `balkavach-backend/app/api/v1/auth.py` — added public `POST /api/v1/auth/account/delete-request` (rate-limited, non-enumerating 202) and `POST /api/v1/auth/account/delete-confirm` (rate-limited, requires `confirm: true`, returns 204 or 503 `deletion_incomplete`).
- `balkavach-backend/app/api/pages.py` — added public `GET /delete-account` (`GET /delete-account/`) with nonce CSP, no-store headers, clear scope/exceptions, email-OTP + confirmation flow, and privacy policy link.
- `balkavach-backend/app/api/v1/settings.py` — added `GET /api/v1/settings/families/{family_id}/consent-status` comparing accepted `ConsentRecord`s against server `consent_versions` (`reconsent_required`, `is_draft`).
- `balkavach-backend/tests/test_api_contract.py` — added the 2 public deletion endpoints to `PUBLIC_OPERATIONS` (`16` public operations).
- `balkavach-frontend/lib/features/settings/presentation/help_support_screen.dart` — updated account deletion FAQ text to match permanent deletion behavior and reference `https://api.balkavach.tech/delete-account`.
- `balkavach-frontend/lib/features/settings/presentation/parent_settings_screen.dart` — added **Privacy Policy** (`https://balkavach.tech/privacy-policy`) and **Terms of Service** (`https://balkavach.tech/terms`) links inside `_SafetyCard` using localized labels.
- `balkavach-frontend/lib/l10n/app_{en,gu,hi}.arb` (+ generated `app_localizations*.dart`) — added `settingsPrivacyPolicy` and `settingsTermsOfService` keys in English, Gujarati, and Hindi.
- `docs/release/PRIVACY_POLICY_DRAFT.md` — updated draft with verified behavior, provisional owner info, retention matrix, third-party inventory, and `OWNER ACTION` / `LEGAL REVIEW REQUIRED` markers.
- `docs/release/TERMS_AND_CONDITIONS_DRAFT.md` — updated draft with provisional owner info and `LEGAL REVIEW REQUIRED` markers.
- `docs/release/RELEASE_BLOCKERS.md` — updated while keeping `B-05`, `B-07`, `B-08`, `B-09`, `B-10`, `B-11` open.

### Added
- `balkavach-backend/alembic/versions/0031_allow_account_delete_otp_purpose.py` — updates `auth_otp_challenges` check constraint to allow `('login', 'account_delete')`.
- `balkavach-backend/tests/test_public_delete_and_consent.py` — 5 tests covering `/delete-account` HTML/CSP, non-enumerating OTP request, confirmation/OTP validation, 503 storage-pending honesty, and consent-versioning re-consent flow.

---

## 2. Public Account Deletion Page & Backend Relationship

- **Route:** `GET /delete-account` (proposed production URL `https://api.balkavach.tech/delete-account`), accessible without login.
- **Identity verification & no enumeration:** `POST /api/v1/auth/account/delete-request` always returns HTTP `202` with `"If an account exists for that email, a verification code has been sent."` regardless of whether the email exists.
- **Explicit confirmation & reuse:** `POST /api/v1/auth/account/delete-confirm` requires `confirm: true` and a valid 6-digit OTP (max 5 attempts, 15-minute expiry), then calls `account_deletion_service.delete_parent_account` (preserving the Phase 1 durable `AccountDeletionJob` and storage-retry design).
- **Honest limitations:** The page and API never promise instantaneous file deletion during a storage outage—if storage cleanup is pending retry, the API returns HTTP `503 deletion_incomplete` and the page informs the user that account records were removed while stored photo cleanup is pending retry.

---

## 3. Consent Versioning & Draft Status

- `app_settings_service.py` retains `DEFAULT_CONSENT_VERSIONS = {"parent_guardian_terms": "2026-10-draft"}` (not switched to a fake published version).
- `panda_voice_consent_service.py` retains `PANDA_VOICE_CONSENT_VERSION = "panda-voice-2026-11-20"` (still marked draft pending owner/legal approval).
- `GET /api/v1/settings/families/{family_id}/consent-status` enables the app to detect `reconsent_required` when an administrator publishes new `consent_versions` after legal approval.

---

## 4. Proposed `B-11` Grown-Up Gate (Prepared, Not Applied)

Per Phase 3 instructions, `balkavach-frontend/lib/features/learning/presentation/learning_screen.dart` was **not** modified without explicit owner approval.
- **Proposed change (awaiting owner approval):** In `LearningDetailScreen._open(Uri uri)`, when `await isChildSession(ref)` is true, route non-YouTube `https://` links through `askGrownUpThenOpen` (or a parent-mode step-up gate) instead of calling `linkOpenerProvider.open(uri)` directly, and update `learning_test.dart` accordingly.

---

## 5. Tests & Static Checks Executed (Final Verification Pass)

| Check / Suite | Command | Result |
|---|---|---|
| **Migration `0031` constraint targeting** (disposable PG) | Replaced `auth_otp_challenges_purpose_check` with nonstandard `legacy_custom_chk_otp` + added `unrelated_attempts_upper_chk CHECK (attempts <= 100)`; ran `alembic upgrade head` & `alembic downgrade 0030_account_deletion_jobs` | **Passed** (`legacy_custom_chk_otp` replaced by `auth_otp_challenges_purpose_check`; `unrelated_attempts_upper_chk`, `attempts >= 0`, PK, and FK untouched; downgrade restored `CHECK (purpose IN ('login'))`) |
| **Backend security, deletion & regression suites** | `scripts/testenv.py test -- tests/test_public_delete_and_consent.py tests/test_account_deletion.py tests/test_trusted_channel_safety.py tests/test_security_headers.py tests/test_api_auth_sessions.py tests/test_api_contract.py tests/test_password_reset_page.py tests/test_panda_voice_consent.py tests/test_api_mission_flow.py tests/test_api_rewards_flow.py -q` | **121 passed, 0 failed** (covers expired/replayed/max-attempt/cross-account OTP, rate limiting, storage retry idempotency, consent-status isolation, missions, rewards) |
| **Flutter localization audit** | `flutter test --no-pub test/localization/localization_audit_test.dart` | **11 passed, 0 failed** |
| **Flutter static analysis (modified files)** | `flutter analyze --no-pub lib/features/settings/` | **No issues found** |
| **Full Flutter test suite** | `flutter test --no-pub -j 2` | **2,928 passed, 2 skipped, 0 failed** (covers video feed, Shorts, iframe playback, watch-time, video rewards, Panda, missions, parent settings, localization) |

**Checks still pending:** Real browser/WebView CSP verification (`B-09`); physical-device testing (`B-13`); production migration check (`B-10`).

---

## 6. Owner-Action & Legal-Review Checklist

### Owner Actions Required (`OWNER ACTION`)
1. Confirm legal operator identity (proposed: Dhatri Patel, individual operator).
2. Confirm postal/contact address or legally acceptable contact method.
3. Confirm email/SMTP provider, object storage provider (and S3 versioning), backend hosting provider & region, PostgreSQL/Redis hosting provider & region.
4. Define retention periods for: `audit_logs` deletion receipts, database backups/snapshots, server/reverse-proxy logs, Redis rate-limit TTLs, and FCM tokens.
5. Confirm Firebase project configuration and whether any external analytics/crash reporting is enabled.
6. Confirm YouTube API Client Section III.J child-directed self-designation and obtain written Google Play / legal confirmation on YouTube embed ads (`B-05`).
7. Approve the proposed `B-11` grown-up gate for `LearningDetailScreen` external links.
8. Align Flutter `family_repository.dart` (`deactivateChild`) to send the required password body (`B-07`).

### Legal Review Required (`LEGAL REVIEW REQUIRED`)
1. Review `PRIVACY_POLICY_DRAFT.md` and `TERMS_AND_CONDITIONS_DRAFT.md` under Indian law (including **DPDPA 2023** verifiable parental consent for children under 18, grievance redressal, and data principal rights) and **Google Play Families Policy**.
2. Approve `PANDA_VOICE_CONSENT_VERSION` wording before finalizing.
3. Confirm Indian state/court jurisdiction and limitation-of-liability clauses in Terms.

---

## 7. Release-Readiness Assessment

**NOT READY FOR GOOGLE PLAY PRODUCTION.**
Critical blockers remain open: unpublished/unapproved Privacy Policy & Terms (`B-01`, `B-02`, `B-03`), undefined retention periods (`B-06`), unresolved YouTube Families Ads & III.J status (`B-05`), unapproved `B-11` external-link gate, Flutter child-deletion password alignment (`B-07`), scheduled deletion-job worker (`B-08`), real-browser CSP verification (`B-09`), production migration check (`B-10`), and signed AAB + 14-day closed testing (`B-13`).
