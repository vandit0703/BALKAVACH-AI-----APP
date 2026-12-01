# Phase 5 — Implementation Plan (Product Experience and Store Readiness)

- **Date:** 2026-11-30 · **Status:** Plan for owner review. Nothing implemented, committed, built or published in the audit pass.
- **Inputs:** `docs/product/phase-5-navigation-inventory.md`, `docs/product/phase-5-guided-tour-specification.md`, `docs/release/crashlytics-privacy-assessment.md`, `docs/release/google-play-aso-draft.md`, `docs/release/legal-data-inventory.md`, `docs/release/RELEASE_BLOCKERS.md`, `docs/release/PRIVACY_POLICY_DRAFT.md`.
- **Owner decision recorded:** welcome-first, optional tour per mode (`Start Tour` / `Maybe Later`), replay from Help / App Guide.

## 1. Part E — Privacy, legal and Play policy impact

### 1.1 New data processing by feature

| Feature | New personal data? | New third party? | Notes |
|---|---|---|---|
| Guided tours + welcome | No. Device-local flags keyed by parent user ID / child profile ID (UUIDs), no names | No | SharedPreferences is included in Android Auto Backup (existing open owner item) |
| App Guide replay | No | No | — |
| Crashlytics | **Yes**: crash/diagnostic data and installation identifiers (assessment §4) | **Yes**: Google Firebase Crashlytics (same Google/Firebase relationship as FCM, new service) | Opt-in recommended; scrubbing mandatory |
| ASO listing | No | No | Listing claims must match Data Safety and the Privacy Policy |

### 1.2 Data Safety changes (only if Crashlytics ships)
App info and performance → Crash logs, Diagnostics; Device or other IDs → installation IDs. Collected; optional if opt-in; encrypted in transit. "Shared" and purpose classification to be decided by legal (assessment §6). The tour adds **no** Data Safety change.

### 1.3 Privacy Policy changes
- Crashlytics section and provider-table row (assessment §6).
- Correct any statements about video time so they match the server (the in-app Help FAQ is currently wrong, see inventory A4.1). Don't publish minute values that differ from `video_entitlement_service.py`.
- Update `legal-data-inventory.md` "Verified absences" when Crashlytics is added.

### 1.4 Families policy considerations
- Target audience includes children → Families policy applies to the app and every SDK in it.
- Existing open items carry over: **B-05** (YouTube embed may show ads in child sessions), B-01/B-02 (policy/terms drafts), B-06 (retention).
- Crashlytics in a child-directed app: legal confirmation needed (L-1).
- Listing copy must not overclaim safety or monitoring, and must disclose YouTube ads truthfully (ASO §1).
- Child **Share** on Rewards (inventory A4.5) sends the child's display name and progress to an app the device chooses, without a parent step. Flag for Families review; unchanged.

### 1.5 Parental disclosure / consent
- Tour: no consent needed.
- Crashlytics: parent opt-in in Parent Settings recommended. Whether it must be a versioned server `consent_records` entry (like `panda_voice`) is legal decision L-7. Child-only devices default off (L-4).

### 1.6 Decisions requiring legal review (consolidated)

| ID | Decision |
|---|---|
| L-1 | Crashlytics permitted in a child-directed app (Families policy, Firebase child-directed terms)? |
| L-2 | DPDPA 2023: parental opt-in sufficient for diagnostics involving child users? |
| L-3 | Data Safety "collected vs shared" and purpose for crash data |
| L-4 | Collect crash data from child-only devices at all? |
| L-5 | Crash-data retention statement |
| L-7 | Opt-in as a server-recorded, versioned consent record? |
| L-8 | Listing statement "videos are chosen from a reviewed catalogue": acceptable given B-12? |
| L-9 | Category choice (Parenting vs Education) and Designed for Families enrolment |
| L-10 | Child-mode Share action and Families policy |

No item here asserts compliance.

## 2. Recommended implementation order (stop for approval after each step)

| Step | Work | Depends on | Risk |
|---|---|---|---|
| 0 | **Owner decisions**: D-1…D-8 (tour spec §12), L-1…L-10, Help FAQ correction (A4.1) | — | — |
| 1 | **Help FAQ accuracy fix** (en/hi/gu text in `help_support_screen.dart`) to match server video time and per-mission stars/XP. Copy change, owner-approved text only | D-3 | Low |
| 2 | **Tour foundation**: `features/guide/` (store, controller, target registry, overlay), ARB keys, add stable keys (`child.nav.*`, `parent.signOut`). No visible change except an overlay that is never shown yet. Unit tests | D-5 | Low–medium (overlay + lifecycle) |
| 3 | **Welcome sheets** for Parent and Child (first entry per identity; Maybe Later never re-shows). Widget tests, en/hi/gu, text scale 2.0 | Step 2, D-1 | Low |
| 4 | **Parent tour** (P1–P11) and **Child tour** (C1–C11), with skip predicates, phone/tablet/rail layouts, route/session abort, celebration coordination | Step 3 | Medium |
| 5 | **App Guide replay**: card in Parent Help; card in Child Profile | Step 4, D-2 | Low |
| 6 | Device QA: Android phone + tablet, 3 languages, TalkBack, large text, rotate, Start child mode ↔ Parent Gate, notification cold-start | Steps 2–5 | — |
| 7 | **Crashlytics**, only after L-1…L-5 and the Privacy Policy update: dependency + guarded Gradle plugin, manifest default-off, opt-in switch, global handlers, `SanitizedError`, scrubbing test, debug-disabled | Legal, B-01 | Medium (privacy) |
| 8 | **Data Safety + Privacy Policy publication** in the same release as Step 7 | Step 7 | Policy |
| 9 | **ASO**: finalize copy after native review; capture screenshots from a demo family; feature graphic; competitor research (ASO §7) | B-01, B-05 decisions; steps 1–5 so screenshots show the final UI | Policy |

Tours (2–6) are independent of legal and can proceed first. Crashlytics (7–8) and the listing (9) are gated by legal and the existing release blockers.

## 3. Constraints carried into implementation

- Preserve Panda speech, consent and privacy behaviour; the tour only describes them.
- No Firebase Analytics, ads, or engagement-tracking SDKs. Tours record no analytics.
- Don't rename routes, move files, or change existing `Key`s (tests depend on them).
- No backend or production configuration changes in this phase.
- The user commits and pushes "deploy" frequently: keep every edit self-consistent and format only changed files.

## 4. Verification not performed in the audit pass

- No `flutter analyze`, `flutter test`, build, or device run (audit only; no code changed).
- No Gradle dependency tree (transitive Analytics via `firebase-messaging` unverified).
- No Firebase console inspection (Analytics link, Crashlytics enabled state, API-key restrictions).
- No external competitor research for ASO.
- Hindi and Gujarati texts are drafts without native review.
- Crashlytics facts were checked against Firebase public docs (cited in the assessment), not against the installed SDK version.
