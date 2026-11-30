# BALKAVACH — Privacy Policy (DRAFT — NOT FOR PUBLICATION)

> **STATUS: DRAFT — NOT LEGALLY APPROVED OR PUBLISHED.**
> Every item marked `OWNER ACTION` or `LEGAL REVIEW REQUIRED` must be completed and approved before publication.
> **Revision 2026-11-30 (accuracy pass):** statements re-checked against the code; every change is traced in `docs/release/legal-review-register.md` and `docs/release/legal-data-inventory.md`.

- **Proposed Operator:** Individual operator — Dhatri Patel (`OWNER ACTION`: confirm legal operator identity)
- **Privacy Contact:** [dhatripatel67@gmail.com](mailto:dhatripatel67@gmail.com)
- **Postal Address:** NOT PROVIDED (`OWNER ACTION`: confirm postal address or legally acceptable contact method under Indian law)
- **Jurisdiction:** India
- **Website:** https://balkavach.tech
- **API Domain:** https://api.balkavach.tech
- **Public Account Deletion URL:** https://api.balkavach.tech/delete-account
- **Effective Date:** `OWNER ACTION` (do not publish until approved)

---

## 1. Who We Are and Scope

BALKAVACH is a parent-supervised family mission, reward, and educational content application. Parent/guardian accounts are created and managed by adults. Child profiles are created and controlled by an active parent in the family.

## 2. Information We Process (Verified Application Behavior)

1. **Parent Account Details:** Full name, email address, password hash (no API in the current code accepts a phone number; `OWNER ACTION`: confirm whether production holds phone numbers from earlier versions), email verification status, preferred language (`en`, `gu`, `hi`), and account activity timestamps.
2. **Child Profiles & Child-Mode Credentials:** Child display name, date of birth (used for age-band filtering), avatar selection, interests, and child-mode username and password. **Child-mode passwords are stored using reversible encryption (Fernet) so parents can view or reset their child's sign-in credentials.**
3. **Missions, Activity & Progress Records:** Daily and custom parent-created missions, mission submissions, parent approval/rejection decisions, stars, XP, badges, levels, streaks, reward redemption requests, quiz attempts, and the family's time zone (read from the parent's device to schedule daily missions).
4. **Task-Proof Photos:** Photos uploaded by a child as mission proof. Before storage, the backend decodes each image, **strips EXIF/GPS/ICC/XMP metadata**, resizes/re-encodes it, and serves it only through authenticated family-authorized endpoints.
5. **Educational Video Viewing & YouTube Interactions:** Video watch-time tracking, daily video-minute allowances/rewards, and watch history. Embedded videos play via the official YouTube IFrame Player API (`youtube_player_iframe`), which transmits video IDs, IP address, and player telemetry to YouTube (Google) and may display YouTube's own advertisements. BALKAVACH itself includes no advertising or analytics SDK and does not add its own ads. (`OWNER ACTION` / `UNCONFIRMED`: YouTube Families Ads & API Client III.J self-designation status.)
6. **Push Notifications & Device Identifiers:** Firebase Cloud Messaging (FCM) device registration tokens and notification preferences. **Push payloads sent through FCM contain only a generic localized sentence (and, for approvals, the stars/XP earned) plus a notification id — no child name or mission title.** The in-app notification centre, stored on BALKAVACH servers, does show the child's display name and mission title (for example "Aarav submitted Brush teeth.").
7. **Panda Companion & Speech Recognition:**
   - **On-device speech recognition** is preferred when available on the device.
   - **Cloud speech recognition** (via the device's system `RecognitionService`, typically Google) is used **only with explicit parent consent** (`panda_voice` consent record).
   - **No raw audio is stored or transmitted to the BALKAVACH backend.** Only the recognized text is sent to the backend to generate Panda's reply, and recognized text is not logged by the backend.
8. **Authentication, Security & Rate-Limiting Data:** Active authentication sessions, refresh token hashes, one-time verification/login/deletion codes (hashed), password-reset tokens (hashed), and rate-limiting counters for authentication endpoints. Counters are keyed by the client IP address or email address, **stored only as a SHA-256 digest** in Redis and expire automatically (`OWNER ACTION`: confirm the exact windows/TTLs configured in production). Raw IP addresses may still appear in reverse-proxy and server logs (see retention).
9. **Admin Access:** Authorized BALKAVACH administrators may access family/account/moderation records strictly for support, safety moderation, and compliance enforcement (`LEGAL REVIEW REQUIRED`: define internal access controls & retention).

## 3. Third-Party Providers

| Provider | Data Received | Purpose | Child Data? | Region / Retention |
|---|---|---|---|---|
| **YouTube (Google)** | Video IDs, IP/telemetry via IFrame player | Educational video playback | Yes | `OWNER ACTION` / `UNCONFIRMED` |
| **Firebase Cloud Messaging (Google)** | FCM tokens, generic notification title/body, notification id | Push notifications | Device token of parent/child devices; no names or mission titles in payload | `OWNER ACTION` |
| **Device Speech Recognition (`RecognitionService`)** | Spoken audio (only if cloud mode used with parent consent) | Voice-to-text for Panda | Yes | `OWNER ACTION` |
| **Email / SMTP Provider** | Parent email, OTPs, reset/deletion links | Verification & security emails | No | `OWNER ACTION` |
| **Object Storage Provider** | Metadata-stripped task-proof photos | Mission proof storage | Yes | `OWNER ACTION` |
| **Hosting, Database, Redis & Reverse Proxy** | API traffic, IP addresses, DB records | Service operation & rate limiting | Yes | `OWNER ACTION` |

## 4. Account Deletion & Shared-Family Behavior

- **In-App Deletion:** Parents can delete their account in **Parent Settings → Delete Account** (requires password confirmation), or delete an individual child profile (pausing/deactivating a child via `PATCH` remains a separate operation).
- **Web Deletion:** Parents can request deletion without signing in at **https://api.balkavach.tech/delete-account** via email one-time code verification and explicit confirmation.
- **What Happens on Deletion:**
  - All active parent sessions and push tokens are revoked/removed.
  - **Sole-parent families:** The family, child profiles, missions, progress, and uploaded task-proof photos are permanently deleted.
  - **Shared families:** If another active parent remains in a family, that family and its children's data are preserved for the remaining parent. Where database referential integrity requires it, the departing parent's user row is irreversibly anonymized (tombstoned).
  - **Storage cleanup:** Database records are removed immediately upon confirmation. If external object storage is temporarily unavailable, remaining photo cleanup is queued in a durable deletion job (`account_deletion_jobs`) for automatic retry with increasing delays (by default up to 10 attempts over roughly 16 hours). If cleanup still fails, the job is flagged for operator action and is never marked complete while stored photos remain. Retries only delete stored photos; they cannot restore deleted account data.
  - **Minimal Audit Receipt:** A PII-free deletion receipt (UUIDs and counts only; no names, emails, or content) is retained in `audit_logs` (`OWNER ACTION`: define receipt retention period).
  - **Backups & Logs:** Residual data in database backups and server/proxy logs expires according to backup/log rotation (`OWNER ACTION`: define retention periods).

## 5. Retention Matrix (`OWNER ACTION` & `LEGAL REVIEW REQUIRED`)

| Data Category | Removal / Retention Behavior |
|---|---|
| Active parent accounts & child profiles | Retained while active; deleted/tombstoned on confirmed deletion |
| Task submissions & proof photos | Deleted on child/sole-parent deletion; queued for retry if storage unavailable |
| Video watch history & allowances | Deleted on child/sole-parent deletion |
| Auth sessions & FCM device tokens | Revoked/deleted immediately on account/child deletion |
| Redis rate-limit keys (IP/account) | Expire automatically by TTL (`OWNER ACTION`: confirm exact TTLs) |
| Deletion receipts (`audit_logs` UUIDs/counts) | `OWNER ACTION` (no period defined yet) |
| Server / reverse-proxy logs | `OWNER ACTION` (no period defined yet) |
| Database backups / snapshots | `OWNER ACTION` (no period defined yet) |

## 6. Children's Privacy & Indian Law Compliance (`LEGAL REVIEW REQUIRED`)

`LEGAL REVIEW REQUIRED`: Review against India's **Digital Personal Data Protection Act, 2023 (DPDPA)** (including verifiable parental consent for children under 18, data principal rights, and grievance officer requirements) and **Google Play Families Policy**.
