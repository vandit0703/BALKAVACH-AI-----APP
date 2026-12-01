# BALKAVACH — Proposed Crashlytics Legal Disclosure (For Legal Review)

- **Date:** 2026-12-01
- **Status:** `PROPOSED — NOT APPROVED — DO NOT PUBLISH`
- **Purpose:** Resolve the contradiction between the current [privacy_policy.md](file:///c:/Users/PC/BALKAVACH-AI-----APP/balkavach-backend/app/content/legal/privacy_policy.md) (line 44: *"contains no advertising, analytics or crash-reporting software"*) and the `firebase_crashlytics` (`^5.4.1`) SDK present in the working tree.
- **Note:** This document does not modify `privacy_policy.md`, `PRIVACY_POLICY_DRAFT.md`, or `approvals.json`, and does not claim regulatory compliance.

---

## 1. Verified Technical Facts vs Legal Assumptions & Open Questions

### Verified Technical Facts (checked in code)
1. **Provider & SDK:** `firebase_crashlytics: ^5.4.1` (Google LLC) behind [firebase_crash_backend.dart](file:///c:/Users/PC/BALKAVACH-AI-----APP/balkavach-frontend/lib/core/diagnostics/firebase_crash_backend.dart). **No** `firebase_analytics` and **no** `setUserIdentifier` call exist anywhere in the app.
2. **Default OFF:** `AndroidManifest.xml:66-67` sets `firebase_crashlytics_collection_enabled=false`; `AppPreferences.crashReportingEnabled` (`diagnostics.crash_reporting_enabled`) defaults to `false`. Debug builds never collect unless built with `--dart-define=BALKAVACH_CRASHLYTICS_DEBUG=true`.
3. **Parent-only opt-in & withdrawal:** Only a signed-in parent sees `CrashReportingCard` in Parent Settings (`crash_reporting_card.dart:79-80`); `CrashReportingConsentController.setEnabled` refuses non-parents (`crash_reporting_card.dart:20-21`). Turning it off saves `false`, calls `setCollectionEnabled(false)`, and calls `deleteUnsentReports()`.
4. **Device-local scope & child-only devices:** Consent is stored locally on the phone in `SharedPreferences` (`diagnostics.crash_reporting_enabled`). When enabled on a shared device, it applies to Child Mode on that device. On child-only devices (where no parent signs in), the setting is never shown and collection remains **OFF**.
5. **Data sent when enabled:**
   - Sanitized error type name (plus a redacted one-line message *only* for runtime/Flutter-worded errors; `ApiException` HTTP status; safe constant `PlatformException` code).
   - Stack trace, timestamp, fixed `NonFatalReason` (`push_registration` or `notification_launch`), and two constant custom keys: `build_mode` (`debug`/`profile`/`release`) and `push_available` (`true`/`false`).
   - Standard Firebase Crashlytics SDK metadata: app/OS version, device model/manufacturer, orientation, free RAM/disk, rooted flag, Crashlytics installation UUID, and Firebase Installation ID (IP address seen in transit by Google).
6. **Data never sent:** No user/child/family IDs, no names, emails, passwords, PINs, OTPs, access/refresh/FCM tokens, task-proof photos, voice audio, Panda text, raw `DioException`s, API response bodies, or widget-tree dumps.

### Legal Assumptions & Unresolved Questions (require Legal / Owner sign-off)
- **L-1 / Q-17:** Whether Firebase Crashlytics (with Analytics disabled and parent opt-in) is acceptable in a child-directed app under Google Play Families Policy and Firebase's terms for child-directed services.
- **L-2 / L-4 / L-7 / Q-18:** Under India's DPDPA 2023 (and rules on children's data), whether device-local parent opt-in is sufficient or whether opt-in must be recorded server-side as a versioned `consent_records` entry, and whether child-only devices must remain permanently excluded.
- **L-3 / Q-19:** Exact Google Play Data Safety classification for Crashlytics (`Crash logs`, `Diagnostics`, `Device or other IDs`): "Collected" vs "Shared" (service-provider processing), and purpose (`App functionality` vs `Analytics`).
- **L-5 / Q-20:** Exact retention period to state for Firebase Crashlytics reports (operator/legal to confirm against current Firebase documentation, e.g. 90 days default) and whether a separate Firebase testing project is required.

---

## 2. Proposed Wording for `privacy_policy.md` (Pending Legal Approval)

### A. Section 2 ("Information we collect", replacing line 44)
> **Current (contradictory):** "We do not collect your phone number, location, contacts, or advertising identifiers through the app, and BALKAVACH contains no advertising, analytics or crash-reporting software."
>
> **Proposed:** "We do not collect your phone number, location, contacts, or advertising identifiers through the app. BALKAVACH contains no advertising or analytics software. It includes optional crash reporting (Firebase Crashlytics), which is **off by default** and activates only if a parent turns it on in Parent Settings (see section 8A below)."

### B. New Section 8A — "Crash reports (optional)"
> "If a parent turns on **Send crash reports** in Parent Settings, the app sends diagnostic reports to **Firebase Crashlytics** (a Google service) when the app crashes or encounters an unexpected technical error, solely to help us find and fix stability problems.
>
> - **What is collected:** the error type (and, for system-generated runtime errors only, a short filtered summary), the code stack trace, date and time, app version, phone model and Android version, available memory and storage, device orientation, rooted status, and random installation identifiers generated by Firebase (`Crashlytics installation UUID` and `Firebase Installation ID`). Google also receives the device's IP address in transit.
> - **What is excluded:** BALKAVACH does not attach user, parent, child, or family identifiers to crash reports, and filters error text on the device before sending so reports do not include names, email addresses, passwords, PINs, sign-in codes, photos, voice recordings, or what a child types.
> - **Parent control and scope:** Crash reporting is **off by default**. Only a signed-in parent can turn it on or off in Parent Settings. Because this setting is stored **on the device only** (not synced to your account), turning it on applies to everyone using BALKAVACH on that phone, including Child Mode on that phone. On a phone where only a child signs in (with no parent sign-in on that device), the setting is not shown and crash reporting stays **off**.
> - **Withdrawing consent:** You can turn **Send crash reports** off at any time in Parent Settings. Turning it off stops future crash reports and deletes any unsent reports stored on the phone.
> - **Retention:** Crash reports are retained by Firebase Crashlytics for **`[OWNER / LEGAL TO CONFIRM RETENTION PERIOD]`** and are used only to diagnose and fix app defects."

### C. Section 9 ("Third-party services that receive personal data")
> Add bullet:
> "- **Firebase Crashlytics (Google):** receives crash and diagnostic reports **only** if a parent has turned on **Send crash reports** in Parent Settings (see section 8A). Crashlytics is used without Google Analytics."

### D. Section 17 ("Cookies and analytics")
> **Proposed:** "BALKAVACH's own web pages do not set cookies, and the BALKAVACH app does not use advertising trackers or Google Analytics. Optional crash reporting via Firebase Crashlytics is off by default and runs only with a parent's opt-in (see section 8A). YouTube's embedded player may use cookies or similar identifiers when a video plays (see section 9)."

---

## 3. Proposed Google Play Data Safety & Families Disclosures (Q-19)

| Data Type | Collected | Shared | Optional | Encrypted in Transit | Deletion | Purpose |
|---|---|---|---|---|---|---|
| **App info and performance → Crash logs** | Yes (if parent opts in) | `[LEGAL: No — service provider?]` | **Yes** (off by default; parent opt-in) | Yes (HTTPS/TLS) | Unsent reports deleted on opt-out; server deletion per Firebase retention `[Q-20]` | `[LEGAL: App functionality]` |
| **App info and performance → Diagnostics** | Yes (non-fatal/ANR/memory/OS state, if opted in) | `[LEGAL: No — service provider?]` | **Yes** | Yes | Same as above | `[LEGAL: App functionality]` |
| **Device or other IDs** | Yes (Crashlytics installation UUID, Firebase Installation ID, if opted in) | `[LEGAL: No — service provider?]` | **Yes** | Yes | Same as above | `[LEGAL: App functionality]` |
