# BALKAVACH — Legal Review Register

- **Prepared:** 2026-11-30, for the legal team and the product owner.
- **Status:** `READY FOR LEGAL REVIEW`. **Nothing in this register is approved.**
- **Companion documents:** `legal-data-inventory.md` (verified facts with code references),
  `PRIVACY_POLICY_DRAFT.md`, `TERMS_AND_CONDITIONS_DRAFT.md` (drafts; markers intact),
  `four-issue-remediation-report.md` (engineering changes).
- **Publication gate (unchanged):** `/privacy-policy` and `/terms` are served only from
  `balkavach-backend/app/content/legal/privacy_policy.md` / `terms.md`, and only when the file contains
  none of `OWNER ACTION`, `LEGAL REVIEW`, `NOT FOR PUBLICATION`, `DRAFT`
  (`app/api/legal_pages.py:31,129-139`). Neither file exists, so both pages answer 503. The guard was
  not modified.

Status values: **Verified** (fact checked in code) · **Proposed** (wording awaiting review) ·
**Unknown** (needs owner input) · **Legal decision** (needs the legal team) · **Approved** (only with
recorded approval evidence — none yet).

## 1. App wording changed in this pass (shipped in code, awaiting legal approval)

These strings are already in the app source (they replaced inaccurate claims). Legal may revise them;
any revision should be applied in all three languages together. **Recommended sequence:** legal approves
or edits → developer applies → owner bumps the consent version in the admin panel so existing parents
re-consent on the corrected disclosure → release.

### 1.1 Parental consent screen — advertising card (`consentAdsTitle`, `consentAdsBody`)

Previous (removed, inaccurate): "Zero Advertisements — 100% ad-free environment. No commercial trackers,
marketing profiling, or third-party retargeting." (and hi/gu equivalents).

| Lang | Title | Body |
|---|---|---|
| en | About Ads & YouTube | BALKAVACH does not add its own ads or third-party advertising services. Educational videos play in YouTube's embedded player, which may show ads, and YouTube and Google may process data under their own terms and policies. Our Privacy Policy explains how BALKAVACH handles your family's data. |
| hi | विज्ञापन और YouTube के बारे में | BALKAVACH अपने विज्ञापन या थर्ड-पार्टी विज्ञापन सेवाएँ नहीं जोड़ता। शैक्षिक वीडियो YouTube के एम्बेडेड प्लेयर में चलते हैं, जिसमें विज्ञापन दिख सकते हैं, और YouTube और Google अपनी शर्तों और नीतियों के अनुसार डेटा प्रोसेस कर सकते हैं। BALKAVACH आपके परिवार के डेटा को कैसे संभालता है, यह हमारी गोपनीयता नीति में बताया गया है। |
| gu | જાહેરાતો અને YouTube વિશે | BALKAVACH પોતાની જાહેરાતો કે થર્ડ-પાર્ટી જાહેરાત સેવાઓ ઉમેરતું નથી. શૈક્ષણિક વિડિયો YouTube ના એમ્બેડેડ પ્લેયરમાં ચાલે છે, જેમાં જાહેરાતો દેખાઈ શકે છે, અને YouTube અને Google તેમની પોતાની શરતો અને નીતિઓ મુજબ ડેટા પ્રોસેસ કરી શકે છે. BALKAVACH તમારા પરિવારના ડેટાને કેવી રીતે સંભાળે છે તે અમારી ગોપનીયતા નીતિમાં સમજાવેલું છે. |

The card's icon changed from a "blocked" symbol to a neutral video symbol. The other consent cards
(approval, private family space, parent-controlled goals) and the checkbox text were **not** changed;
see Q-12 about the checkbox naming a "Child Data Protection Policy" that does not exist as a document.

### 1.2 Other surfaces

| Key | en | hi | gu |
|---|---|---|---|
| `welcomeFooter` (welcome screen) | Private • No BALKAVACH Ads • 100% Parent Controlled | निजी • BALKAVACH के अपने विज्ञापन नहीं • 100% माता-पिता नियंत्रित | ખાનગી • BALKAVACH ની પોતાની જાહેરાતો નહીં • 100% માતા-પિતા નિયંત્રિત |
| `safetyPointNoAds` (defined, **not displayed**) | BALKAVACH adds no ads of its own; YouTube videos may show YouTube's ads. | BALKAVACH अपनी ओर से विज्ञापन नहीं जोड़ता; YouTube वीडियो में YouTube के विज्ञापन दिख सकते हैं। | BALKAVACH પોતાની કોઈ જાહેરાત ઉમેરતું નથી; YouTube વિડિયોમાં YouTube ની જાહેરાતો દેખાઈ શકે છે. |
| `rewardsShareText` / `rewardsShareBadgeText` (shared outside the app) | "…the safe, ad-free kids learning app!" removed; now ends "…earning rewards on BALKAVACH! 📚✨" / "I earned this badge on BALKAVACH! 📚⭐" | unchanged (never had the claim) | unchanged (never had the claim) |
| `videoFeedAdsNotice` (video screens) | unchanged: "Videos from YouTube play in YouTube's own player and may show ads." | unchanged | unchanged |

### 1.3 Account deletion wording (Settings)

| Key | en |
|---|---|
| `settingsDeleteConfirmBody` (replaced "…anonymizes… ledgers and audit history are retained in anonymized form", which did not match the hard-delete implementation) | This permanently deletes your parent account and signs you out on every device. If no other parent is in your family, your family, child profiles, missions, rewards and task-proof photos are deleted too. If another parent remains, the family stays with them. This cannot be undone. |
| `settingsDeleteDone` | Your account has been permanently deleted and you have been signed out. |
| `settingsDeleteDoneCleanupPending` | Your account has been deleted and you have been signed out. A few stored photos are still being removed; this finishes automatically. |
| `settingsDeleteUnconfirmed` | We couldn't confirm whether your account was deleted because the connection was lost. Check your connection, then tap Check status. Don't send the request again until you know. |
| `settingsDeleteStillActive` | Your account is still active. Nothing was deleted. |

Hindi and Gujarati versions are in `balkavach-frontend/lib/l10n/app_hi.arb` / `app_gu.arb` under the same
keys and were written to be semantically equivalent; **a native-speaker legal check is requested**
(Q-13).

## 2. Review table

| # | Topic | Verified implementation fact | Proposed disclosure | Evidence/source | Legal decision required | Status |
|---|---|---|---|---|---|---|
| R-01 | BALKAVACH's own ads | No ad SDK, no analytics SDK in the app (a crash-reporting SDK was added 2026-12-01, opt-in only: see R-20) | "BALKAVACH does not add its own ads or third-party advertising services." | `balkavach-frontend/pubspec.lock` | Is this wording sufficient for Play "Contains ads" and Families? | Verified · Proposed |
| R-02 | YouTube ads and data | Child sessions play the official YouTube embed; YouTube may show ads and receives video IDs, IP, device/player data | §1.1 consent text; Privacy draft §2.5 | `youtube_player_iframe`; `videoFeedAdsNotice` | Families-policy compliance of ad-capable embed in child sessions; Play Ads declaration | Verified · **Legal decision** |
| R-03 | Child passwords | Stored with reversible encryption so parents can view them | Privacy draft §2.2 (already disclosed) | `app/core/child_credentials.py`; `families.py:157-179` | Acceptable under DPDPA security duties? | Verified · **Legal decision** |
| R-04 | Proof photos | EXIF/GPS/ICC/XMP removed before storage; served only to the family | Privacy draft §2.4 | `upload_service.py:32-55` | — | Verified · Proposed |
| R-05 | Push content | FCM payloads generic (no names/titles); in-app centre names child + mission | Privacy draft §2.6 (corrected 2026-11-30) | `push_service.py:42-66`; `task_service.py:98` | — | Verified · Proposed |
| R-06 | Speech | On-device mode keeps audio on the phone; cloud mode needs `panda_voice` consent; no audio reaches BALKAVACH; text not stored | Privacy draft §2.7 | `schemas/companion.py:25-34`; `companion_chat_service.py:8-16` | Is a per-child parental consent record adequate for cloud recognition by a device provider? | Verified · **Legal decision** |
| R-07 | Rate limiting | Redis keys are SHA-256 digests of IP/email, auto-expiring | Privacy draft §2.8 (corrected) | `rate_limit.py:96-103` | — | Verified · Unknown (TTLs, Q-07) |
| R-08 | Account deletion | In-app (password) and web (email code + confirmation); sole-parent families fully deleted; shared families kept; sessions and device tokens revoked | Privacy draft §4; §1.3 strings | `account_deletion_service.py`; `auth.py:479-578` | — | Verified · Proposed |
| R-09 | Deletion of stored photos | Bounded automatic retry (default 10 attempts ≈ 16 h), then operator action; never reported complete while photos remain | Privacy draft §4 (corrected) | `account_deletion_service.py` `purge_job_storage` | — | Verified · Proposed |
| R-10 | Deletion receipt | PII-free receipt (UUIDs + counts) written only if `audit_logs` exists | Privacy draft §4 | `_record_receipt` | Retention period | Verified · Unknown (Q-05) |
| R-11 | Phone number | Not accepted by any current API | Privacy draft §2.1 (corrected) | `app/schemas/auth.py` | — | Verified · Unknown (Q-03) |
| R-12 | Time zone | Device time zone saved in family settings | Privacy draft §2.3 (added) | `device_time_zone.dart` | — | Verified · Proposed |
| R-13 | Backups on device | Android Auto Backup on by default; includes SharedPreferences | Not yet in the policy | merged release manifest | Disclose, or disable/limit backup? | Verified · **Legal decision** |
| R-14 | Operator identity, address, grievance contact | Not in code | — | — | Required content under DPDPA / Play | **Unknown** (Q-01, Q-02) |
| R-15 | Processors and regions | SMTP, storage, hosting, DB, Redis providers not identifiable from code | — | `legal-data-inventory.md` §2 | Cross-border transfer disclosure | **Unknown** (Q-06) |
| R-16 | Retention periods | None defined for logs, backups, receipts, support mail | — | — | Set periods | **Unknown** (Q-05) |
| R-17 | Children's consent model | Parent confirms parent/guardian status via checkbox; consent version recorded per family | Consent screen + `consent_records` | `consent_screen.dart`; `settings.py:211` | Is this "verifiable parental consent" under DPDPA s.9? | **Legal decision** |
| R-18 | Terms of Service | Draft only; operator, address, effective date, IP owner open | `TERMS_AND_CONDITIONS_DRAFT.md` | — | Full review | **Legal decision** |
| R-19 | "Private" / "100% Parent Controlled" claims | Families are private (no public directories); YouTube content is curated but YouTube itself is not parent-controlled | Kept unchanged pending review | `welcomeFooter` | Are these marketing claims acceptable? | **Legal decision** |
| R-20 | Crash reporting (Firebase Crashlytics), added 2026-12-01 | SDK present; collection **off by default** (manifest flag); turned on only by a parent in Parent Settings ("Send crash reports"), device-local, applies to Child Mode on that phone; opt-out stops collection and deletes unsent reports; errors sanitized on the phone (type only for app/server messages; emails, URLs, tokens, IDs, numbers, quoted text redacted); no user identifier; no Analytics | **Current published-candidate text is now inaccurate:** `app/content/legal/privacy_policy.md:44` says the app "contains no advertising, analytics or crash-reporting software" (also §9 and §17 do not list Crashlytics). Proposed replacement in §6 below. In-app explanation strings `crashReportsDetails` / `crashReportsScope` (en/hi/gu) | `lib/core/diagnostics/*`; `crash_reporting_card.dart`; `AndroidManifest.xml`; `docs/firebase-crashlytics-setup.md` | Is opt-in by the parent on the device adequate (DPDPA s.9, Play Families)? Data Safety classification? Retention? | Verified · Proposed · **Legal decision** (blocks release with collection available) |

## 3. Open questions (owner / legal)

| ID | Question | For |
|---|---|---|
| Q-01 | Legal identity of the operator (individual or company), and who is responsible as data fiduciary | Owner |
| Q-02 | Postal address and grievance-officer contact to publish | Owner + legal |
| Q-03 | Does production hold phone numbers from earlier app versions? If yes, purpose and deletion | Owner |
| Q-04 | YouTube: Families Ads / API client self-designation status; may an ad-capable embed run in child sessions? | Owner + legal (+ Google) |
| Q-05 | Retention periods: server/proxy logs, database backups, deletion receipts, support emails | Owner + legal |
| Q-06 | Providers and regions: hosting, PostgreSQL, Redis, SMTP, object storage | Owner |
| Q-07 | Production rate-limit windows/TTLs (env overrides) | Owner |
| Q-08 | Effective dates and version numbers of Privacy Policy and Terms | Owner + legal |
| Q-09 | Jurisdiction and governing law clause (draft says India; confirm) | Legal |
| Q-10 | Legal basis/consent wording for children under DPDPA, including age of the child user base | Legal |
| Q-11 | Android backup policy: disclose, limit or disable | Owner + legal |
| Q-12 | Consent checkbox cites a "Child Data Protection Policy": publish one, or reword to "Privacy Policy" | Legal |
| Q-13 | Native-language legal check of the Hindi and Gujarati wording in §1 | Legal |
| Q-14 | Is reversible storage of child passwords acceptable, or should parents only reset them? | Legal + owner |
| Q-15 | Internal admin access policy (who may view family records, logging, retention) | Owner + legal |
| Q-16 | Intellectual-property owner named in the Terms | Owner |
| Q-17 | Crashlytics in a child-directed app: acceptable under Play Families policy and Firebase terms for child-directed services? (assessment L-1) | Legal |
| Q-18 | Is a device-local parent opt-in enough, or must it be a server-recorded, versioned consent record like `panda_voice`? Child-only devices (no parent on the device) currently can never opt in (assessment L-2, L-4, L-7) | Legal + owner |
| Q-19 | Play Data Safety for crash logs / diagnostics / device IDs: purpose (App functionality vs Analytics), "collected" vs "shared", "optional" = yes (assessment L-3) | Legal |
| Q-20 | Retention period to state for crash data (verify current Firebase Crashlytics retention). *(Owner decided 2026-12-01 to use the single `balkavach-vk` Firebase project; test builds are distinguished by `--build-number` and `crash_environment=test`, sharing the same Crashlytics dashboard.)* | Owner + legal |

## 4. Approval record

Privacy Policy and Terms approved by the owner on 2026-12-01 (recorded in `balkavach-backend/app/content/legal/approvals.json`). The other rows are still unapproved. Fill them in only with real evidence (signed email, ticket, or document link).

| Document | Version | Approver (name, role) | Approval date | Effective date | Evidence | Open questions resolved? |
|---|---|---|---|---|---|---|
| Privacy Policy (sha256 `0940574381b465bc6356f5a13c5fec68df8d5e08a751fc82d88c71fb13c10dba`, includes the "Optional crash reports" section) | 2026-12-01 | Jadeja Ajaysinh, App owner / operator | 2026-12-01 | 1 December 2026 | Owner-supplied approval details ("Approval details received"), given in the Claude Code session of 2026-12-01 | Not stated by the approver |
| Terms of Service (sha256 `defc10f8ddec6659add643664720e44cc97e6fd24f791c6cb30d454c3e462880`) | 2026-12-01 | Jadeja Ajaysinh, App owner / operator | 2026-12-01 | 1 December 2026 | Same as above | Not stated by the approver |
| Consent wording (§1.1) en/hi/gu | — | — | — | — | — | No |
| Deletion wording (§1.3) en/hi/gu | — | — | — | — | — | No |
| Crash-reporting wording (R-20) en/hi/gu + Privacy Policy section | — | — | — | — | — | No |

## 5. Publication steps (for the authorised owner, only after §4 is complete)

1. Create **publication copies** from the approved text (do not edit the drafts into publication form):
   `balkavach-backend/app/content/legal/privacy_policy.md` and `terms.md`. Remove draft markers only in
   these copies; set the approved version and effective date in the text.
2. Check locally: `grep -n -E "OWNER ACTION|LEGAL REVIEW|NOT FOR PUBLICATION|DRAFT" app/content/legal/*.md`
   returns nothing; `pytest tests/test_legal_pages.py` passes; start the API locally and confirm
   `GET /privacy-policy` and `GET /terms` return 200 with the approved text.
3. Commit, deploy and restart the API (owner's normal process).
4. Verify production: both URLs return 200 `text/html` with the approved text, `Cache-Control: public,
   max-age=300`, and the nonce CSP.
5. In the admin panel, bump the consent version so parents re-consent; record the new version here.
6. Rebuild the app (the existing APK links to the dead `balkavach.tech` host) and update the Play
   Console privacy-policy URL to `https://api.balkavach.tech/privacy-policy`.
7. Record the publication date and production check result in §4.

## 6. Proposed Privacy Policy changes for crash reporting (R-20) — PROPOSED, NOT APPROVED

Engineering proposal only. Do not copy into `app/content/legal/privacy_policy.md` until legal approves
the wording; the publication rules in §5 still apply.

1. Replace in §2 (line 44): "…and BALKAVACH contains no advertising, analytics or crash-reporting
   software." with: "BALKAVACH contains no advertising or analytics software. It contains optional crash
   reporting, which is off unless a parent turns it on (see "Crash reports" below)."
2. Add a section **"Crash reports (optional)"**: "If a parent turns on *Send crash reports* in Parent
   Settings, the app sends a report to Firebase Crashlytics, a Google service, when it crashes or hits an
   unexpected error. A report contains the type of error, where in the app's code it happened, the date
   and time, the app version, the phone model and Android version, memory and storage state, and random
   identifiers created by Firebase for this installation. Error text is filtered on the phone so reports
   do not include names, email addresses, passwords, sign-in codes, photos, voice recordings, messages or
   what a child types. The setting applies to the phone it is turned on for, including Child Mode on that
   phone. Turning it off stops new reports and deletes reports that were not sent yet. Reports are kept
   for `[RETENTION — OWNER/LEGAL]` and used only to find and fix problems in the app."
3. Add to §9 (third-party services): "**Firebase Crashlytics (Google):** receives crash reports only if a
   parent turned crash reporting on (see "Crash reports")."
4. §17 (cookies and analytics): state that no analytics is used and crash reporting is optional.
5. Same release: update the Play Data Safety form (Q-19) and bump the consent version if legal requires
   re-consent.

