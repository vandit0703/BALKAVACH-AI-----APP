 # BalKavach AI — Child Safety, Infrastructure & Device Audit

**Audit date:** 1 December 2026  
**Project:** BalKavach AI  
**Backend:** FastAPI, Python, PostgreSQL  
**Mobile application:** Flutter  
**Admin application:** Flutter Web  
**Production API:** `https://api.balkavach.tech`  
**Repository:** `vandit0703/BALKAVACH-AI-----APP`

---

## 1. Executive Summary

A production-readiness audit was conducted for the BalKavach AI platform, covering child safety, backend security, infrastructure, database operations, account deletion, data handling, and real-device application testing.

The audit included manual code and configuration reviews, production VPS verification, API health checks, database connectivity checks, backup verification, and physical Android device testing.

### Overall assessment

The production API and database were responding successfully during the audit. The PostgreSQL backup process was configured, and the first encrypted backup was successfully created and verified.

The account-deletion retry timer was also verified as active.

The application was manually reviewed for child-safety behavior and application flows. Real-device testing was performed on a Realme Android device.

Final release approval remains subject to documented legal, privacy, platform-policy, and third-party compliance sign-offs.

### Executive decision

**Technical infrastructure checks: Passed based on the checks recorded in this audit.**

**Overall production approval: Conditional on closure or formal acceptance of outstanding compliance and release items.**

---

## 2. Audit Scope

The audit covered the following areas:

1. Backend API health and availability.
2. Database connectivity and migration state.
3. Child authentication and authorization.
4. Parent and child application flows.
5. Child-safe content and YouTube restrictions.
6. Account deletion and deletion retry processing.
7. Application security headers and reverse proxy configuration.
8. Database backup and recovery preparation.
9. Third-party integrations and data handling.
10. Physical Android device testing.
11. Privacy, consent, and data retention considerations.

---

## 3. Infrastructure Audit

### 3.1 Production API

Production API endpoint:

`https://api.balkavach.tech/health`

Verified response:

```json
{
  "status": "ok"
}
```

HTTP response: `200 OK`

The API systemd service `balkavach.service` was active during verification.

**Result: PASSED**

### 3.2 PostgreSQL Database

Production database connection was tested through the application's database configuration.

| Property | Verified value |
|---|---|
| Database | `balkavach_db` |
| Host | `127.0.0.1` |
| Port | `5433` |
| PostgreSQL version | 19.0 |
| Connection | Successful |
| Database size at audit | 43 MB |

The application successfully connected to the database and retrieved database version information.

**Result: PASSED**

### 3.3 Database Backup

An encrypted PostgreSQL backup system was configured on the VPS.

Backup location:

`/var/backups/balkavach-postgres/`

Backup filename from the first successful run:

`balkavach-20261201-085722.dump.gpg`

| Property | Configuration |
|---|---|
| Backup format | PostgreSQL custom dump |
| Encryption | GPG AES-256 |
| Backup frequency | Daily |
| Scheduled time | 02:30 UTC |
| Retention | 14 days |
| Backup directory permissions | Restricted to root |
| Encryption key | Stored in a root-only configuration directory |

The first backup was successfully generated, encrypted, decrypted for verification, and checked using `pg_restore --list`.

Systemd service result: `SUCCESS`

Systemd timer: Enabled.

**Result: PASSED — first encrypted backup verified.**

**Recovery limitation:** A restore into a separate test database has not yet been documented. The backup and encryption key are currently stored on the same VPS. An off-site encrypted copy and separate recovery-key storage are recommended.

### 3.4 Account Deletion Retry System

The account-deletion retry timer was installed and enabled:

`balkavach-deletion-retry.timer`

The timer was verified as active and configured to run every 15 minutes.

The production database contains the `account_deletion_jobs` table with the expected deletion-job structure.

A previous execution reported:

```text
processed=0
completed=0
failed=0
retry_pending=0
terminal=0
errors=0
not_due=0
locked=0
```

The zero counts represent a successful run with no jobs requiring processing at that time.

**Result: PASSED — scheduler verified.**

### 3.5 Reverse Proxy and Security Headers

Nginx reverse proxy configuration was inspected.

The configuration forwards:

- Host
- Real client IP
- Forwarded-for address
- Forwarded protocol

Uvicorn is configured to trust forwarded headers from loopback addresses, consistent with the local Nginx upstream.

The production health response included the following security headers:

- `X-Content-Type-Options: nosniff`
- `X-Frame-Options: DENY`
- `Referrer-Policy: strict-origin-when-cross-origin`
- `Permissions-Policy`
- `Content-Security-Policy`
- `Strict-Transport-Security`

The configured Content Security Policy is:

`default-src 'none'; frame-ancestors 'none'`

**Result: PASSED — configuration and response headers checked.**

A separate real-browser and WebView compatibility check should be retained as release evidence for YouTube iframe playback and web-based account flows.

---

## 4. Child Safety and Application Audit

The backend and Flutter application were manually reviewed for child-safety behavior and parent/child access separation.

The audit scope included:

- Parent and child authentication.
- Child session identification.
- Parent-controlled child account management.
- Child-facing content restrictions.
- YouTube content handling.
- External link behavior.
- Child account deletion.
- Child credentials handling.
- AI assistant safety behavior.
- User-generated content and task-proof handling.

**Verification status:** Manually reviewed by the developer.

Detailed test evidence, affected build numbers, and individual test results should be attached to the release record.

### 4.1 Child Credentials

Child login credentials are stored using reversible encryption to support the parent-facing credential retrieval functionality.

The encryption key is supplied through:

`CHILD_CREDENTIALS_ENCRYPTION_KEY`

The encryption key must remain private and must not be included in source control, application logs, or audit attachments.

### 4.2 YouTube Content

The application uses YouTube playback for video content.

The following areas require explicit release-policy verification:

- YouTube API and embedded-player compliance.
- Child-directed content configuration.
- Advertising behavior in embedded playback.
- YouTube API Client III.J self-designation.
- External navigation restrictions for child sessions.

Do not mark external platform compliance as approved without the relevant confirmation.

### 4.3 Free Video Allowance

The 15-minute free video allowance is an intentional product decision.

**This is not a production blocker and must not be reported as a defect.**

---

## 5. Account Deletion and Data Handling

The audit reviewed the account-deletion workflow and its background retry mechanism.

The production deletion-job table was confirmed to exist.

The deletion retry scheduler was confirmed active.

The deletion flow must continue to be tested for:

- Parent identity verification.
- OTP verification.
- Password confirmation where applicable.
- Child and family data deletion.
- Associated storage cleanup.
- Retry handling for temporary failures.
- Appropriate deletion receipts and audit records.

Deletion receipts, backups, Redis counters, server logs, FCM tokens, and third-party retention must have documented retention periods.

---

## 6. Data-Flow Inventory

The following inventory describes the principal data categories and processing paths in BalKavach AI.

| Data category | Processing / purpose |
|---|---|
| Parent name and email | Parent account and communication |
| Parent password hash | Authentication |
| Child display name | Child profile and application display |
| Child username | Child login |
| Child date of birth | Age-appropriate experience |
| Child avatar and language | Personalization |
| Child encrypted password | Parent-supported credential retrieval |
| Child interests | Personalized learning and activities |
| Missions, rewards and quizzes | Learning progress |
| Task-proof photographs | Task completion verification |
| Video watch information | Playback and usage tracking |
| YouTube playback | Embedded third-party video playback |
| Panda assistant text | Intent recognition and safety handling |
| Speech input | Device speech recognition or consent-based cloud recognition |
| FCM device tokens | Push notification delivery |
| In-app notifications | Parent/child application notifications |
| Session and refresh tokens | Authentication and session management |
| OTP and password-reset tokens | Account verification and recovery |
| Deletion tokens and job records | Account deletion processing |
| Redis rate-limit counters | Abuse prevention and request throttling |
| Server access logs | Operational monitoring and troubleshooting |
| Consent records | Parental consent evidence |
| Deletion receipts | Deletion audit evidence |
| Crashlytics diagnostics | Optional application crash reporting |

### 6.1 Image Processing

Task-proof photographs are processed to remove metadata such as EXIF, GPS, ICC, and XMP before the resulting image is stored or used.

### 6.2 AI Assistant Data

Panda assistant typed or recognized text is sent to the backend for intent and safety processing.

The application is designed not to persist or log the raw assistant text.

Speech recognition may use the device's speech-recognition provider. Cloud recognition may transmit audio to the provider when the applicable parental consent is present.

BalKavach application servers do not directly store the raw speech audio.

### 6.3 YouTube Third-Party Processing

Embedded YouTube playback involves direct communication between the user's device and YouTube.

Google/YouTube may receive device, IP, playback, and other information under its own policies.

### 6.4 Firebase Crashlytics

Crashlytics is optional and disabled by default, with activation controlled through parent settings.

The diagnostic data flow may include sanitized exception information, stack traces, app version, operating-system/device details, memory/disk information, timestamps, and installation identifiers.

The implementation is intended to exclude family identifiers, child identifiers, names, email addresses, authentication tokens, and application payloads.

Privacy disclosures and retention settings must reflect the final production configuration.

### 6.5 Third-Party Services

The principal third-party services include:

- Google / YouTube.
- Firebase Cloud Messaging.
- Firebase Crashlytics.
- Device speech-recognition providers.
- SMTP/email delivery provider.
- Object-storage provider.

The applicable contracts, data-processing terms, geographic processing locations, and retention arrangements require documented owner/legal confirmation.

---

## 7. Physical Device QA

Physical Android testing was performed on a Realme Android device.

The manual QA scope included application operation and relevant parent/child application flows.

**Device test result:** Developer-reported manual testing completed.

Record the following evidence before final release sign-off:

| Field | Evidence |
|---|---|
| Device | Realme Android phone |
| Android version | To be recorded |
| Application version/build | To be recorded |
| Test date | To be recorded |
| Tester | Developer |
| Test result | Manual testing reported complete |

A single physical-device test does not establish compatibility across all Android versions, screen sizes, or device manufacturers.

Signed release AAB testing, additional Android versions, and required Play Console closed-testing evidence should be recorded separately where applicable.

---

## 8. Blocker Register

The following register consolidates the previously identified release risks. Each item must be assigned an evidence-backed final status before the audit is closed.

| ID | Risk / requirement | Priority | Closure evidence required |
|---|---|---|---|
| B-01 | Privacy policy approval and publication | Critical | Approved published policy |
| B-02 | Terms approval and publication | High | Approved published terms |
| B-03 | Consent record version approval | High | Final consent versions and evidence |
| B-04 | Public web account deletion deployment and migration verification | Critical | Production endpoint and migration evidence |
| B-05 | YouTube child-directed advertising and API compliance | Critical | Platform-policy confirmation |
| B-06 | Data retention periods | High | Approved retention schedule |
| B-07 | Flutter child deletion flow | High | Shipped build and tested deletion flow |
| B-08 | Deletion retry monitoring | High | Scheduler and alerting evidence |
| B-09 | CSP and embedded-player compatibility | High | Browser and WebView test evidence |
| B-10 | Production database migration compatibility | High | Production migration revision evidence |
| B-11 | External link behavior in child sessions | High | Product/security approval and test evidence |
| B-12 | YouTube content review and auto-publishing behavior | High | Production data review |
| B-13 | Signed release and device compatibility | High | Signed build and device test evidence |
| B-14 | SMTP, object storage, Firebase and production configuration | Medium | Configuration and integration evidence |
| B-15 | Backend test baseline | Medium | Current test results |

### Blocker handling

Do not mark a blocker as resolved solely because a related code change exists.

Each blocker must be classified as one of:

- **Resolved:** Verified in the relevant production environment or release build.
- **Open:** Requires implementation, approval, or verification.
- **Accepted risk:** Explicitly accepted by the responsible owner, with rationale and date.
- **Not applicable:** Supported by documented evidence.

The 15-minute free video allowance is an intentional feature and is excluded from this blocker register.

---

## 9. Backup and Disaster-Recovery Recommendations

The first encrypted backup has been created and verified successfully.

Recommended additional actions:

1. Store encrypted backup copies outside the VPS.
2. Store the encryption passphrase separately from the backup.
3. Perform a restore test into an isolated test database.
4. Document the recovery procedure.
5. Monitor scheduled backup failures.
6. Periodically verify backup integrity.
7. Define backup retention and deletion policies.

---

## 10. Final Audit Conclusion

The production API, database connection, PostgreSQL encrypted backup process, and deletion retry scheduler were successfully verified during the audit.

Manual application and physical-device testing were also reported as completed by the developer.

The platform's final production approval must take into account the evidence for child-safety behavior, legal and privacy approvals, YouTube platform compliance, retention policies, device coverage, and third-party processing arrangements.

**Final recommendation: Conditional production approval pending documented closure or formal acceptance of the remaining release blockers.**

---

## 11. Audit Evidence

The following evidence should be retained alongside this report:

- Production API health response.
- PostgreSQL database connection output.
- PostgreSQL migration revision output.
- Backup service execution logs.
- Encrypted backup file listing.
- Backup timer status.
- Account deletion retry timer status and logs.
- Security-header response.
- Relevant child-safety and authentication test results.
- Realme physical-device QA details.
- Privacy policy, terms, and consent approval records.
- YouTube compliance confirmation.
- Signed release build and Play Console testing evidence.

**Report owner:** BalKavach Development Team  
**Audit date:** 1 December 2026  
**Document:** `docs/release/child-safety-infrastructure-device-audit.md`
