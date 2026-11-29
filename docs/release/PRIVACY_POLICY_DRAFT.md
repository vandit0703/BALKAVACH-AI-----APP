# BALKAVACH Privacy Policy — DRAFT (not for publication)

> **Status:** DRAFT for technical and legal review. Not published. Based on the owner's draft of 29 November 2026, corrected against the code as of the same date. Every correction is marked **[Corrected]** or **[Added]**; unresolved items are marked **OWNER ACTION**. Do not publish until every OWNER ACTION is closed and the account-deletion changes are deployed.

## Verification notes (remove before publishing)

| # | Topic | Owner draft said | Verified in code | Change made |
|---|---|---|---|---|
| 1 | Deletion web page | `https://balkavach.tech/delete-account` | No such page exists anywhere. Approved interim host: `https://api.balkavach.tech/delete-account` — **not built yet** | URL changed; page is blocker B-04 |
| 2 | Deletion behaviour | "intended to cover …" | Implemented locally (not deployed): permanent deletion of the account, sole-parent families, children's profiles, photos (rows and stored files) and activity; a UUID-and-counts receipt is kept | §8 rewritten to match |
| 3 | Voice | Microphone and platform recogniser only | The **recognised text** is sent to the BALKAVACH server to choose Panda's reply; the server code states it is not stored or logged (`companion_chat_service.py`). Audio itself is not sent to BALKAVACH | §2 Voice extended |
| 4 | Child login | Not mentioned | Children get a username and password; the password is stored **encrypted (reversibly)** so the parent can view it (`child_credentials.py`, `GET …/credentials`) | §2 Child profile extended |
| 5 | Preferences | Not mentioned | Language, family time zone, child interests (for video recommendations), notification choices, optional parent PIN (hashed) | §2 Added |
| 6 | Administrator access | Not mentioned | BALKAVACH administrators can list users and family details and change a child's status through the admin panel (`admin_manage.py`) | §6 Added |
| 7 | IP addresses | Not mentioned | Used for rate limiting and abuse protection (Redis keys with expiry); reverse-proxy/server log retention UNKNOWN | §2 Added, OWNER ACTION |
| 8 | Photo metadata | "where supported by the upload pipeline" | Every accepted photo (JPEG, PNG, WebP) is fully decoded and re-encoded without EXIF/GPS/XMP metadata; other formats are refused | Wording made exact |
| 9 | Notification content | Missions, approvals, progress | Push text includes mission titles and streak counts and passes through Firebase Cloud Messaging (Google) | Kept, made explicit |
| 10 | Ads | YouTube may show ads | Correct. BALKAVACH bundles no ad or analytics SDK (`pubspec.yaml`) | Kept |

---

**Draft — 29 November 2026**
**Website:** https://balkavach.tech
**Privacy contact:** dhatripatel67@gmail.com
**Operator:** Dhatri Patel (individual operator; legal identity to be confirmed — **OWNER ACTION**)
**Jurisdiction:** India

## 1. Introduction

BALKAVACH is an educational application designed to help children participate in learning activities, missions and educational experiences under parental supervision.

This Privacy Policy explains how BALKAVACH collects, uses, stores and protects information relating to parents, guardians and children who use the application.

BALKAVACH is operated by an individual operator in India.

Parents and guardians should review this policy before creating an account or adding a child profile.

## 2. Information we collect

Depending on the features used, BALKAVACH may process the following information.

### Parent and guardian information
- Name and account details.
- Email address and authentication information (a hashed password; one-time codes sent by email).
- Password-related security information.
- Family and account relationships.
- Consent and account security records.
- **[Added]** Preferences: app language, the family's time zone, notification choices, and an optional parental-control PIN (stored only as a hash).

### Child profile information
- Child's name.
- Age or date-of-birth information.
- Avatar or profile information.
- Parent-child account relationship.
- **[Added]** A username and password for child mode, created by the parent. The child's password is stored encrypted in a form that lets the parent view it again in the app.
- **[Added]** Interests chosen by the parent or child, used to suggest videos.

### Educational activity information
- Missions assigned and completed.
- Task submissions and reviews.
- Stars, XP, rewards and progress.
- Quiz attempts and answers.
- Learning and video watch history.
- Streaks, badges and activity records.

### Photos and media
Children may submit photographs as proof of completing a mission. These photographs are uploaded to BALKAVACH's backend storage.

**[Corrected]** Every uploaded photo (JPEG, PNG or WebP) is decoded and saved again without its embedded metadata, which removes EXIF data including GPS location. Other file types are refused.

Access is restricted to the relevant child and the parents of the child's family under the application's access controls.

### Notifications and device information
BALKAVACH uses Firebase Cloud Messaging to support notifications.

This may involve:
- Push notification registration tokens.
- Firebase installation identifiers.
- Device and application metadata.
- Notification content relating to missions, approvals and progress. **[Corrected]** Notification text can include a mission's title and streak counts, and is delivered through Google's Firebase Cloud Messaging service.

### Voice interaction
BALKAVACH includes a voice interaction feature called Panda.

The application requests microphone access when the user chooses to use voice interaction.

On-device speech recognition is preferred when available. If an on-device recognizer is unavailable, the application may use the device's platform speech-recognition service, which may process audio through a third-party provider.

Cloud voice functionality is subject to the applicable parental consent requirements.

**[Added]** The words recognised from speech (text, not audio) are sent to the BALKAVACH server so Panda can choose a reply. The server is designed not to store or log this text; only the general topic of the request is used to pick a reply.

Voice processing and third-party speech-provider retention practices must be confirmed in the relevant provider's documentation. (**OWNER ACTION**)

### Educational videos
BALKAVACH includes educational video functionality using YouTube's embedded player.

When a user plays an embedded YouTube video, YouTube may receive information such as IP address, device information and viewing activity. YouTube may also display advertising and branding.

YouTube's own privacy policy and terms apply to its processing.

> **OWNER ACTION:** this section must match the decision on child YouTube playback (`YOUTUBE_CHILD_PLAYBACK_PROPOSAL.md`). If children no longer use the embedded player, say so here.

### [Added] Security and technical information
- IP addresses, used to limit repeated sign-in attempts and protect against abuse. Rate-limit records expire automatically.
- Server logs that may contain IP addresses and request details. Retention period: **OWNER ACTION**.

## 3. Why we use information

Information is processed for purposes including:

- Creating and managing parent and child accounts.
- Authenticating users and protecting accounts.
- Connecting children with their authorized family.
- Providing educational missions and activities.
- Reviewing task submissions.
- Calculating educational progress and rewards.
- Delivering notifications.
- Providing educational video functionality and suggestions based on interests.
- Supporting voice interaction.
- Responding to support requests.
- Preventing misuse, fraud and unauthorized access.
- Maintaining application security and reliability.

We aim to collect and use only information needed for these purposes.

## 4. Parental involvement and children's privacy

BALKAVACH is designed for use by children under parental or guardian supervision.

Parents and guardians are responsible for creating and managing linked child profiles and reviewing the permissions and features used by their children.

We intend to provide appropriate parental controls over children's information and processing activities.

Before publishing this policy, the operator must verify that the actual parent-verification and consent mechanisms satisfy the applicable Indian legal requirements for children's personal data. (**OWNER ACTION**)

## 5. Sharing and third-party services

BALKAVACH uses third-party services to operate certain features.

Known services include:

- **Firebase Cloud Messaging (Google):** push notifications and device registration.
- **YouTube (Google):** embedded educational video playback.
- **Platform speech recognition:** speech processing when the on-device recognition path is unavailable.
- **Email delivery provider:** registration verification, sign-in codes and password-reset messages. (**OWNER ACTION:** name the provider)
- **Object storage provider:** storage of uploaded task-proof photos. (**OWNER ACTION:** confirm whether local server disk or an S3-compatible service is used in production)
- **VPS/backend hosting provider:** application APIs and related data processing. (**OWNER ACTION:** name the provider and region)

The exact production email provider, object storage provider, hosting provider and hosting region must be confirmed before publication.

We do not claim that no information is shared with third parties. Certain information is necessarily processed by service providers to deliver the features described above.

We do not intend to sell children's personal information or use it for behavioural advertising. BALKAVACH does not include advertising or analytics SDKs in the app.

## 6. Storage and security

BALKAVACH uses a backend API hosted under:

https://api.balkavach.tech

The application communicates with the API over HTTPS.

The application uses access controls to restrict access to family information and uploaded task-proof photos.

Security measures identified in the current implementation include:
- Authentication and authorization checks.
- Restricted access to uploaded photos.
- File validation and image metadata removal.
- Secure handling of authentication tokens.
- Protected account sessions.
- Restricted access to family-linked information.

**[Added] Who can access information:** the parents of a family and the child concerned, within the app; and authorised BALKAVACH administrators, through an administration panel, to operate and support the service.

No online service can guarantee absolute security. We work to protect information against unauthorized access, alteration, disclosure and loss.

The precise production storage provider, hosting region, backup arrangements and security retention periods must be confirmed. (**OWNER ACTION**)

## 7. Retention of information

Information should be retained only for as long as necessary for the purposes described in this policy or where retention is required by applicable law.

The operator is finalizing specific retention periods for:
- Parent account records.
- Child profiles.
- Task submissions and proof photographs.
- Quiz and educational activity records.
- Notifications and device tokens.
- Authentication and security records.
- Audit records and legally required records.
- **[Added]** Database backups (deleted information remains in backups until they expire).
- **[Added]** Deletion receipts (a record containing only internal identifiers and counts, kept to show that a deletion request was carried out).

These periods must be established and implemented before this policy is published as final. (**OWNER ACTION**)

## 8. Account and data deletion

**[Corrected]** Parents can delete their BALKAVACH account in the app (Settings → Delete account) and can delete a single child's data from that child's profile. Both require the parent's password.

Deleting an account permanently removes:
- the parent's personal information, sign-in sessions and notification registrations;
- for each family where the parent is the only parent: the family, each child's profile and login, task-proof photos (including the stored image files), submissions, stars, XP, rewards requests, quiz attempts, video history and other activity records.

A family shared with another parent stays with that parent.

Deletion is reported as complete only after both the database records and the stored photos have been removed. If photos cannot be removed, nothing is deleted and the request can be repeated.

BALKAVACH keeps a deletion receipt containing only internal identifiers and counts (no names, emails, photos or content). Retention period: **OWNER ACTION**.

A public deletion-request page that works without the app will be available at:

https://api.balkavach.tech/delete-account **(OWNER ACTION: page not built yet; required before submission)**

Certain records may need to be retained where a specific legal obligation applies. Any such retention must be limited, justified and explained to the requester.

A deactivated account must not be represented as a fully deleted account.

## 9. Your privacy requests

Parents or authorized guardians may contact us to request:
- Information about personal data processing.
- Correction of inaccurate information.
- Account and data deletion.
- Withdrawal of applicable consent.
- Assistance with privacy-related concerns.

Contact:

**Email:** dhatripatel67@gmail.com

We may need to verify the requester's identity and authority before disclosing or deleting account information.

## 10. International processing

Some third-party providers may process information outside India.

The actual locations and applicable safeguards depend on the providers used by the production application. These must be confirmed before publication. (**OWNER ACTION**)

## 11. Changes to this policy

We may update this policy when application features, service providers, legal requirements or data practices change.

Material changes should be communicated to parents through appropriate application or website notices.

Where renewed consent is required, it must be obtained through an appropriate consent process. (Note: the app currently records consent to version `2026-10-draft`; the published policy needs its own version identifier — **OWNER ACTION**.)

## 12. Contact

For privacy questions, account deletion or data-related requests:

**BALKAVACH Privacy Contact**
Dhatri Patel — individual operator (legal identity confirmation pending)
Email: dhatripatel67@gmail.com
Website: https://balkavach.tech

**Important:** This document is a draft for technical and legal review. It must not be treated as a final published privacy notice until the outstanding provider, retention, operator identity and deletion details have been verified.
