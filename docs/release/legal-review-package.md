# BALKAVACH — Legal Review Package (Privacy Policy & Terms)

Prepared 2026-12-01 for the legal reviewer and the operator. **Status: NOT APPROVED. Do not publish.**
Nothing in this package is legal advice; statements about the law are from secondary sources and must be
checked against the official texts.

## 1. Documents under review

| Document | File | SHA-256 (LF-normalised, as `python -m app.cli legal-status` reports) |
|---|---|---|
| Privacy Policy | `balkavach-backend/app/content/legal/privacy_policy.md` | `b7ddaf3655a0dea4abc57f169c4bafbc4880a1663a19e6e72b42bcb9421a38f8` |
| Terms of Service | `balkavach-backend/app/content/legal/terms.md` | `78a9d014ef71bc44e074efef69091ad70758382027860c06abeac2366f538b09` |

Both files contain no draft markers. **The only thing keeping them offline is the missing `approvals.json`.**
Any edit (including the corrections proposed in §5) changes the hash; record approval only against the
final text. Served at `https://api.balkavach.tech/privacy-policy` and `/terms` (API host — the main
website `balkavach.tech` does not resolve in DNS as of 2026-12-01).

Related: `legal-data-inventory.md` (data-flow inventory), `legal-review-register.md` (in-app wording,
open questions, approval record §4), `crashlytics-privacy-assessment.md` and `docs/firebase-crashlytics-setup.md`
(Firebase Crashlytics is implemented in the working tree, **off by default**, and gated on R-20 / Q-17…Q-20).

## 2. Claims verified against the code (2026-12-01)

| Claim in the Privacy Policy | Result | Evidence |
|---|---|---|
| Parent passwords, parent PIN, emailed one-time codes stored only as one-way hashes; codes expire | Verified | `core/security.py` (pwdlib), `login_code_service.py`, `email_verification_service.py`, `account_deletion_service.py` |
| Refresh tokens and password-reset tokens stored as hashes | Verified | `session_service.py`, `password_reset_service.py` |
| Rate-limit counters keyed by a SHA-256 of IP/email, expiring | Verified | `core/rate_limit.py` |
| Child passwords use reversible encryption (Fernet) so parents can view them | Verified | `core/child_credentials.py` |
| Photo metadata (EXIF/GPS/ICC/XMP) removed and image re-encoded before storage | Verified | `services/upload_service.py` |
| Push messages contain no child names or mission titles | Verified for the FCM payload (generic text, optional star/XP counts, notification id/type). In-app notifications **do** name the child. | `services/push_service.py` |
| No advertising, analytics or crash-reporting SDKs | **Contradiction (crash-reporting SDK added 2026-12-01):** no advertising or analytics SDKs, but `firebase_crashlytics` (`^5.4.1`) is now in `pubspec.yaml` (off by default via `firebase_crashlytics_collection_enabled=false` and `diagnostics.crash_reporting_enabled=false`; parent opt-in only). `privacy_policy.md:44` still states "contains no advertising, analytics or crash-reporting software" and must be updated before shipping Crashlytics (register R-20, §6). See §5 item 2 on YouTube ads. | `balkavach-frontend/pubspec.yaml`, `AndroidManifest.xml`, `lib/core/diagnostics/*` |
| Panda typed text not stored or logged; only intent and safety category logged | Verified in application code | `api/v1/companion.py`, `services/companion_chat_service.py` |
| No audio sent to BALKAVACH servers; on-device recognition used when available; cloud recognition needs parent consent | Verified | `companion/domain/panda_interaction.dart` |
| Videos chosen from a curated catalogue and filtered by age | Verified (age fields in video access service; YouTube Data API calls are admin-only) | `services/video_access_service.py`, `api/v1/videos.py` |
| Deleting the last parent deletes family, children, records, photos; shared family kept for remaining parent | Verified | `account_deletion_service.delete_parent_account` |
| Photo deletion retried until complete | Verified (durable job + retry CLI), **but the retry timer is an example unit only — confirm it is installed in production** | `deploy/systemd/balkavach-deletion-retry.*` |
| Account record may be kept only in anonymised form | Verified (`_tombstone_user` clears email, name, PIN, password) | same file |
| Deletion record has only internal ids and counts | Verified (audit row: actor id + counts) | `_record_receipt` |
| Web deletion without sign-in via emailed code; in-app deletion with password | Verified | `/delete-account`, settings dialog |
| In-app "Report this video" exists (Terms §8) | Verified | `videoReport` strings, video actions |
| Phone number not collected | Verified (a `phone_number` column exists but no endpoint accepts it) | schemas/API |
| BALKAVACH's own web pages set no cookies | Verified (no `set_cookie` in the backend) | — |

## 3. Third-party processors / recipients

| Recipient | What it receives | Name / region confirmed? |
|---|---|---|
| YouTube (Google) — embedded player (`youtube.com`, not the privacy-enhanced `youtube-nocookie.com` host) | Video requested, device IP, device/player info, cookies/identifiers; **may show ads** | Google — region not controlled |
| Firebase Cloud Messaging (Google) | Device push token (and the Firebase installation identity behind it), generic message text, notification id | Google |
| Phone speech recognition / text-to-speech | Child's audio (only with cloud recogniser + parent consent), Panda reply text | Phone vendor / Google |
| Email (SMTP) provider | Parent email, codes and notices | **No — operator must name it** |
| Database host (PostgreSQL) | All account and family data | **No — operator must confirm provider and region** |
| Object storage (S3-compatible; production refuses local disk) | Task-proof photos | **No — operator must name provider and region** |
| API hosting / Redis | Requests, IP addresses, logs, rate-limit counters | **No — operator must name provider and region** |

## 4. Consent and deletion workflow (as implemented)

1. Onboarding shows the consent screen. The checkbox is unchecked by default. Privacy Policy and Terms links open the published pages. The parent ticks a **self-declaration** that they are the parent or lawful guardian; the screen states that only control of the email address is checked, not identity, age or relationship.
2. The tick is stored **on the device only**. It is not consent on its own.
3. After the parent creates a family, the app records `parent_guardian_terms` at the current version on the server (`POST /api/v1/settings/families/{id}/consents`). This server record is the consent.
4. The current version comes from `GET /api/v1/app-config` (admin-editable). Production and the default are `2026-10-draft`. When it changes, the app sends the parent back to the consent screen and records the new version.
5. Withdrawal: per-child microphone consent (Settings → Talk to Panda: microphone), or account deletion (Settings → Delete account, `/delete-account`, or email). `POST /api/v1/settings/consents/{id}/revoke` exists and works (tested), but the app has no button for revoking the parent terms (see §6 item 3).

## 5. Proposed corrections for the reviewer (not applied)

1. **Logs and backups (Privacy §13).** The policy says that copies in logs and backups go "when overwritten in their normal cycle", but no retention periods are known. State the real periods once the operator confirms them. Also check this against the reported DPDP Rules duty (Rule 8(3), per commentary) to keep processing logs for at least one year. That duty may conflict with "permanently deleted at once" style wording from its commencement (reported as about 13 May 2027).
2. **"No advertising … software" (Privacy §2) and "we do not show targeted advertising" (§3).** These are literally true for BALKAVACH's own code, but the embedded YouTube player can show ads, and the standard (non-nocookie) host is used. Consider cross-referencing §9 in both places so that no reader thinks the experience is ad-free.
3. **30-day response (Privacy §16, Terms §16).** This is a voluntary commitment, not a statutory figure. Commentary on DPDP Rule 14(3) describes a "reasonable period not exceeding ninety days" (commencement reported as about 13 May 2027). Keep 30 days only if the operator can meet it. Do not describe it as a legal requirement.
4. **Processors and transfers (Privacy §9, §11).** Name the email, database, storage and hosting providers and their regions, or decide deliberately not to name them. "India or other countries" is acceptable only if it is true.
5. **FCM (Privacy §9).** Consider mentioning the Firebase installation identifier as well as the push token.
6. **Consent timing (Privacy §6).** "Before BALKAVACH is used, we … record that confirmation" holds only once a family exists, and the server does not block child-profile creation when the record is missing (§6 item 1).

## 6. Unresolved questions

1. **Server-side enforcement:** no API checks for an active `parent_guardian_terms` consent before a child profile is created or child data is processed. Should it? This is a product and legal decision: enforcing it would block existing families that have no record.
2. **Version validation:** `POST …/consents` accepts any `document_version` from the client. Should the server reject versions other than the current required one?
3. **Revoking the parent terms in the app:** this is not offered. If it is added, decide what the app does afterwards (sign out? block? delete?). Otherwise onboarding would record consent again.
4. **Panda microphone wording:** the in-app `pandaConsentIntro` says "The microphone stays off until you agree". On phones with an on-device recogniser the microphone works without agreement unless a parent refused it. The Privacy Policy §8 wording is consistent with the code; this in-app string is not.
5. **Operator facts:** confirm that "Jadeja Ajaysinh" is the accurate and authorised operator name, that the postal address (Madhavsinh Bhatel, Jamnagar, Gujarat – 361305) is intended for public disclosure, and that +91 97377 99412 is controlled by the operator and intended for publication. `/contact` publishes these **without** an approval gate.
6. **Verifiable parental consent (DPDP §9 and the Rules on children's data, reported commencement about 13 May 2027):** email control plus self-declaration is unlikely to meet the verifiability standard described in commentary (reliable age/identity details or a virtual token). Decide on a mechanism before that date.
7. **Google Play:** the target audience includes children, so the Families policy applies. The embedded YouTube player can show ads that BALKAVACH does not control, and it is not a Families self-certified ads SDK. Get a decision (Google policy support or counsel) on whether the embed is acceptable, and keep the **Ads declaration = "Yes, contains ads"** while YouTube can show ads. The Data Safety form must list: email, name, user IDs, photos, app interactions, device IDs (FCM), audio (cloud speech, where applicable); encrypted in transit; deletion available (in-app and web URL `https://api.balkavach.tech/delete-account`).
8. **Jurisdiction (Terms §15):** the choice of the courts at Jamnagar, Gujarat needs legal sign-off, including whether it can bind consumers.
9. **SPDI Rules (current regime):** the grievance-officer timeline in SPDI Rule 5(9), believed to be one month, could not be verified because the source fetches failed. Check it alongside the voluntary 30-day commitment (§5 item 3).
10. **Superseded documents:** `legal-review-register.md`, `legal-data-inventory.md` and `PRIVACY_POLICY_DRAFT.md` still name an earlier proposed operator. Treat `app/content/legal/*.md` as the texts under review, and reconcile or mark those documents superseded before the reviewer relies on them.
11. **Server-side consent enforcement** is now implemented (see `consent-enforcement-design.md`). It resolves items 1–3 above in code, but the rollout and proof-of-consent retention questions there still need a decision.

### Indian law timeline (secondary sources — verify against G.S.R. 846(E))

| Item | Status on 2026-12-01 |
|---|---|
| DPDP Act sections on the Data Protection Board; Rules 1, 2, 17–21 | In force since 13 Nov 2025 (reported) |
| Consent Manager provisions (Rule 4) | Reported in force from about 13 Nov 2026 |
| Notice, security safeguards, breach reporting, retention and logs, children's data / verifiable consent, grievance redressal, rights of data principals (Rules 3, 5–16, 22, 23 and the remaining Act sections) | **Future** — reported about 13 May 2027 |
| IT Act 2000 / SPDI Rules 2011 | Currently applicable until DPDP fully commences (counsel to confirm) |
| Recommended now: accurate notice, server-recorded consent, working deletion, grievance contact | Implemented (except items above) |

## 7. Deployment checklist (do not deploy until legal approval for the documents; app code may ship separately)

- **Production commit:** unknown (no version endpoint). Live behaviour: `/privacy-policy` and `/terms` → 503 (guard), `/contact` and `/account-deletion` → **404**, so the legal-pages changes are not deployed. `/delete-account` → 200. `/health` → 200. Local HEAD is `ff8e3ad`.
- **Working tree:** uncommitted. Legal work: `legal_pages.py`, `cli.py`, `content/legal/*`, `tests/test_legal_pages.py`, `tests/test_public_delete_and_consent.py`, `app_config.dart`, `consent_screen.dart`, `parent_settings_screen.dart`, `l10n/*`, `test/features/legal_consent_links_test.dart`. Concurrent work in the same tree (do not drop): guided tour (`features/guide/`, `app_preferences.dart`, guide strings), Help FAQ text, product docs, Crashlytics/ASO/Phase 5 docs.
- **Migrations:** none required for this work (latest `0031`, unchanged).
- **Backend tests:** legal pages, consent (incl. new withdrawal test), deletion, authorization, OTP and session files — 146 passed (local disposable PostgreSQL, not production).
- **Flutter tests:** full suite 3026 passed, 2 skipped.
- **Method:** the operator's existing deploy (commit + push "deploy" → server pull + API restart). Confirm the server process and restart command on the host before running them.
- **Rollback:** redeploy the previous commit. The new code adds only GET routes and app UI, with no schema change, so rollback is safe.
- **After approval only:** write `approvals.json` with the real reviewer, date, version, effective date and the hashes of the approved text → `legal-status` shows `published: YES` → deploy → raise `consent_versions.parent_guardian_terms` in the admin panel to the approved version, so every parent re-accepts.
