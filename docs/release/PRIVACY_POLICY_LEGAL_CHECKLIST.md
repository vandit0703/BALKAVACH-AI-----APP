# BALKAVACH — Privacy Policy Legal-Review Checklist

- **Date:** 2026-12-01
- **Status:** `UNRESOLVED — OWNER & LEGAL ACTION REQUIRED BEFORE PUBLICATION`
- **Target File:** [PRIVACY_POLICY_PUBLICATION_CANDIDATE.md](file:///c:/Users/PC/BALKAVACH-AI-----APP/docs/release/PRIVACY_POLICY_PUBLICATION_CANDIDATE.md)

---

## 1. Factual Contradictions Identified in Current `privacy_policy.md`

| Section | Current `privacy_policy.md` Statement | Actual Codebase Reality | Status in Candidate |
|---|---|---|---|
| **§2 (line 44) & §17 (line 169)** | *"contains no advertising, analytics or crash-reporting software"* | `firebase_crashlytics: ^5.4.1` is integrated (off by default, parent opt-in in Parent Settings, device-local, no Analytics) | **Fixed** in §2, §8A, §9, §17 |
| **§2 (line 34), §3 (line 53), §9 (line 99)** | Implies children watch YouTube embeds in-app | `childYouTubeEmbedEnabledProvider = false` (paused in Child Mode by default to prevent YouTube ads in child sessions) | **Fixed** in §2, §3, §9, §17 |
| **§9 (lines 102–103)** | Generic *"Email delivery provider"* / *"Hosting, database and file-storage providers"* | Actual provider names and regions are not confirmed in code | **Flagged** with `[OWNER ACTION]` |
| **§13 (lines 135–136)** | *"when overwritten in their normal cycle"* / deletion receipt kept | Exact retention periods for logs, backups, deletion receipts, and Crashlytics reports are undefined | **Flagged** with `[OWNER ACTION]` |

---

## 2. Missing Owner Information Required Before Publication

1. **Firebase Crashlytics retention period (§8A, Q-20):** Confirm and insert Firebase Crashlytics' retention period (e.g., 90 days default) rather than guessing.
2. **Third-party processor names & regions (§9, Q-06):** Confirm and insert the actual SMTP email provider, VPS/hosting provider (`189.72.152.112`), PostgreSQL host, Redis host, and S3-compatible object storage provider + regions.
3. **Retention periods (§13, Q-05):** Define exact retention windows for server/nginx logs, database backups, and `audit_logs` deletion receipts.
4. **Grievance response SLA (§16):** Confirm that the operator can meet the voluntary **30-day** response commitment (DPDP Rule 14(3) commentary cites up to 90 days).
5. **Version & Effective Date:** Choose the published `version` (e.g. `2026-12-01`) and `effective_date` for `approvals.json` and `consent_versions.parent_guardian_terms`.

---

## 3. Unresolved Legal Questions

| ID | Question | Impact on Privacy Policy / Release |
|---|---|---|
| **Q-17 (L-1)** | Is optional Firebase Crashlytics (without Analytics, off by default) acceptable in a child-directed app under Google Play Families policy and Firebase terms? | Determines whether Crashlytics can ship in Play release |
| **Q-18 (L-2, L-4, L-7)** | Under DPDPA 2023 s.9, is device-local parent opt-in (`diagnostics.crash_reporting_enabled`) sufficient, or must Crashlytics opt-in be recorded server-side in `consent_records`? Confirm child-only devices remain excluded. | May require backend consent-record integration |
| **Q-19 (L-3)** | Confirm Google Play Data Safety declarations for Crashlytics (`Crash logs`, `Diagnostics`, `Device or other IDs`; `optional = Yes`; Collected vs Shared). | Required for Play Console submission |
| **Q-04 (B-05)** | Confirm whether keeping YouTube embeds paused in Child Mode (`childYouTubeEmbedEnabledProvider = false`) allows Play Ads declaration = "No" (or "Yes" if Parent Mode YouTube counts). | Blocks Play Store release |
| **Q-10 / Q-17 (R-17)** | Confirm whether email-control + self-declaration satisfies DPDPA verifiable parental consent before Rules commencement. | Legal compliance |
| **Q-11 (R-13)** | Android Auto Backup is enabled by default and includes `SharedPreferences` (`diagnostics.crash_reporting_enabled`); decide whether to disclose or disable backup. | Policy accuracy |
| **Q-14 (R-03)** | Confirm reversible Fernet encryption of child passwords is acceptable under DPDPA security duties. | Legal compliance |
