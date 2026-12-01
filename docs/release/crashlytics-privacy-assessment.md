# Firebase Crashlytics — Feasibility and Privacy Assessment

- **Date:** 2026-11-30 · **Type:** Read-only assessment. No dependency, Gradle, manifest or Firebase setting was changed.
- **Update 2026-12-01 — implemented (uncommitted, not released):** the §2 design was implemented with these differences: (a) only the type name is sent for every error except messages worded by the Dart runtime/Flutter (stricter than §2.4, because free-text names cannot be scrubbed reliably); (b) no route/mode/locale custom keys, only `build_mode` and `push_available`; (c) no breadcrumb logs; (d) no isolate error listener (the main isolate's errors already reach `PlatformDispatcher.onError`). Engineering guide: `docs/firebase-crashlytics-setup.md`. Legal items §7 remain **open** (register R-20, Q-17…Q-20); §8 release gating still applies.
- **Verdict:** Technically feasible with low code effort. **Not release-ready** until the legal, Privacy Policy and Data Safety items in §7–§8 are decided. This document does not claim legal compliance.

## 1. Current state (verified in code)

| Item | Finding | Evidence |
|---|---|---|
| Firebase packages | `firebase_core ^4.15.0`, `firebase_messaging ^16.7.0` only. **No** `firebase_crashlytics`, **no** `firebase_analytics` in `pubspec.yaml` or `pubspec.lock` | `balkavach-frontend/pubspec.yaml`, `pubspec.lock:196-236` |
| Initialisation | `Firebase.initializeApp()` with no options, inside `createPushTokenSource()`. On failure it falls back to `NoopPushTokenSource`. No `firebase_options.dart` (relies on `google-services.json`) | `lib/core/push/push_token_source.dart:103-117`, `lib/bootstrap.dart` |
| Firebase project | `balkavach-vk`, Android package `com.balkavach.balkavach_app`. **One project and one app** for every build type (no separate test project) | `android/app/google-services.json` (tracked in git) |
| Gradle | `com.google.gms.google-services 4.4.2` declared `apply false`; applied in `app/build.gradle.kts` only if `google-services.json` exists. AGP 9.0.1, Kotlin 2.3.20. R8 release with `proguard-rules.pro` | `android/settings.gradle.kts`, `android/app/build.gradle.kts` |
| Manifest | INTERNET, POST_NOTIFICATIONS, RECORD_AUDIO; FCM default icon/colour/channel meta-data; no Crashlytics meta-data | `android/app/src/main/AndroidManifest.xml` |
| Global error handlers | **No** `PlatformDispatcher.instance.onError`, **no** `runZonedGuarded`, no `ErrorWidget.builder` override. The only `FlutterError.onError` hook is the temporary debug-only `video_diag.dart`, which chains the previous handler and is a no-op outside `kDebugMode` | `lib/shared/diag/video_diag.dart:21-39` |
| Logging | `debugPrint` / `vdiag` debug diagnostics. The Panda sheet prints a `Panda[trace]` line with phase/flags (no text) | `panda_talk_sheet.dart:265` |
| Not verified | Whether `firebase-messaging` pulls an Analytics connector transitively (no Gradle dependency tree was run; build commands were out of scope) | — |

## 2. Proposed design (for approval; nothing implemented)

### 2.1 Dependencies and build
- Add `firebase_crashlytics` (same FlutterFire BoM generation as `firebase_core 4.x`).
- Android: add `id("com.google.firebase.crashlytics")` to `settings.gradle.kts` (`apply false`) and apply it in `app/build.gradle.kts` **inside the same `google-services.json` exists guard**, so builds without Firebase keep working. R8 mapping upload is handled by the plugin. No NDK component is needed (no native code of our own).
- **No** `firebase_analytics`, no `google_analytics_adid_collection`, no Analytics in the Firebase console link.

### 2.2 Collection model: off by default, opt-in
- Manifest: `<meta-data android:name="firebase_crashlytics_collection_enabled" android:value="false" />`. Verify the exact flag against current Crashlytics Android docs at implementation time.
- At startup, after `Firebase.initializeApp()` succeeds: `setCrashlyticsCollectionEnabled(enabled)`, where `enabled = !kDebugMode && parentOptIn`.
- **Parent opt-in** switch in Parent Settings ("Send crash reports to help fix problems"). Device-local preference: Child Mode on the same device follows it. **Child-only devices** (child logs in on their own phone) have no parent on-device: default **off**, unless a family-level server setting is added later (backend change, out of scope; decision L-4).
- Unsent reports while disabled are not sent. On opt-out, call `deleteUnsentReports()`.

### 2.3 Error capture
- `FlutterError.onError`: keep chaining (so `video_diag` still works in debug), then `recordFlutterFatalError` (rendering/framework errors).
- `PlatformDispatcher.instance.onError`: `recordError(error, stack, fatal: true)`; return `true`.
- Isolate errors: `Isolate.current.addErrorListener` for the main isolate.
- **Non-fatal**: report only unexpected programming errors (`StateError`, `TypeError`, assertion-like failures in catch-alls). **Do not** report expected outcomes: `ApiException`, 4xx, network offline, mic denied, YouTube embed errors.
- **Android ANR**: reported automatically by Crashlytics on **Android 11+ only** (uses `ApplicationExitInfo`) [Firebase Crashlytics FAQ]. No extra code.

### 2.4 Privacy scrubbing (mandatory)
Exception messages, not stack traces, are where personal data leaks. For example, `DioException.toString()` includes the request URI; routes like `/verify-email?email=…` and `/login-code?email=…` carry emails in query strings; reset tokens arrive in `?token=…`; API error bodies may echo names or mission titles.

- Never pass raw `DioException`, `ApiException` or response objects. Wrap reported errors in a `SanitizedError(typeName, httpStatus?, routeTemplate?)` and drop `message`.
- Allowed custom keys (fixed enum values only): `mode` = `parent|child|signed_out`; `route` = route **template** (`/child/missions/:taskId`, never the real path or query); `locale` = `en|hi|gu`; `build` = `debug|profile|release`; `push_available` = bool.
- **Never**: `setUserIdentifier`, user/child/family IDs, names, emails, phone numbers, OTPs, link codes, passwords, tokens, FCM tokens, mission titles/notes, Panda typed text or transcripts, speech audio, URLs with query strings, request/response bodies, photo paths.
- `log()` breadcrumbs: either none, or a fixed allow-list of constant strings (e.g. `video_player_opened`). No interpolation.
- A unit test that serialises every custom key/log call site and fails on `@`, digits longer than 5, UUID patterns, or `?`.

### 2.5 Testing vs production
- Debug builds: collection disabled in code regardless of the switch.
- Closed-test and production builds share `balkavach-vk`, so test crashes mix with production. Options: (a) a second Firebase project/app for testing (new `google-services.json` per flavour, needs build flavours), or (b) rely on version/build filters in the console. **Owner decision L-6.**
- Verify with a forced test crash on a test device only, never in production builds.

## 3. Features unavailable without Google Analytics

| Feature | Without Analytics |
|---|---|
| **Breadcrumb logs** (automatic screen/event trail before a crash) | **Unavailable.** Breadcrumbs are powered by Google Analytics, which must be enabled in the project *and* present as an SDK in the app [Customize crash reports — Android] |
| Crash-free users / sessions | Available on Crashlytics Android SDK **18.6.0+ (BoM 32.6.0+)**, which no longer uses Analytics for this metric [Crash-free metrics]. With opt-in collection, the figures cover only opted-in users and may be unrepresentative |
| Audience / user-property filtering, Analytics-linked custom events | Unavailable |
| Crash stack traces, non-fatals, ANRs (Android 11+), custom keys, our own constant logs, velocity/regression alerting | Available (alerting not independently verified for no-Analytics projects; confirm in the console) |

## 4. Data Crashlytics would process

Per crash/non-fatal/ANR report: stack trace and exception type, timestamp, app version/build, OS version, device model/manufacturer, orientation, free RAM and disk, rooted state, process state, a **Crashlytics installation UUID**, plus a **Firebase Installation ID** used by the SDK. The IP address is necessarily seen in transit by Google. The data is processed by Google as a Firebase service provider. Retention: verify Firebase's current Crashlytics retention statement and record it in the Privacy Policy (B-06 is already open for undefined retention).

## 5. Child-focused app implications

- Automatic collection would start before any parent sees a disclosure, including on child-only devices. **Recommendation: default off; parent opt-in.**
- Crash reports are tied to an installation ID, which counts as a persistent device identifier under Play's Data Safety and, for child users, under Families policy expectations.
- Keep crash reporting out of the child UI. No child-facing prompt.

## 6. What changes outside the app

| Area | Change |
|---|---|
| Privacy Policy (`PRIVACY_POLICY_DRAFT.md`) | New section "Crash and diagnostic data": what is collected (§4), purpose (fixing crashes, stability), provider (Google Firebase Crashlytics), opt-in control and how to withdraw, retention, that no names/content/contact data are included, and whether child-device reports are collected. Add a row to the "Third-Party Providers" table |
| Legal data inventory (`legal-data-inventory.md`) | New row "Crash diagnostics" + provider row. Update the "Verified absences" note (it currently states no crash-reporting SDK) |
| Play Data Safety | App info and performance → **Crash logs**, **Diagnostics**: collected; **Device or other IDs**: collected (installation IDs); shared: no (service-provider processing, *legal to confirm*); optional: **yes** if opt-in; encrypted in transit: yes; deletable: per Firebase deletion APIs/console (*to confirm*); purpose: App functionality and/or Analytics (*legal to choose*) |
| Consent | If opt-in is chosen, decide whether it is a `consent_records` type (server-recorded, versioned like `panda_voice`) or a device preference only |

## 7. Decisions requiring legal review

| ID | Question |
|---|---|
| L-1 | Is Crashlytics acceptable in a child-directed app under Google Play Families policy and the Firebase terms for child-directed services? |
| L-2 | DPDPA 2023: is crash diagnostics from child users "processing of a child's personal data" that needs verifiable parental consent, or does opt-in by the parent suffice? |
| L-3 | Data Safety purpose classification (App functionality vs Analytics) and "shared" vs "collected" |
| L-4 | Collect from child-only devices at all? If yes, how does the parent opt in (server-side family setting)? |
| L-5 | Retention period statement for crash data |
| L-6 | Separate test Firebase project (owner/engineering) |
| L-7 | Should the opt-in be server-recorded as a consent record with a document version? |

## 8. Release gating

Do not ship Crashlytics until: L-1–L-5 are decided; the Privacy Policy and legal inventory are updated and the policy is published (existing B-01); Data Safety is updated in the same release; and the scrubbing test (§2.4) passes.

## Sources

- [Customize crash reports for Android — Firebase Crashlytics](https://firebase.google.com/docs/crashlytics/android/customize-crash-reports)
- [Understand crash-free metrics — Firebase Crashlytics](https://firebase.google.com/docs/crashlytics/crash-free-metrics)
- [Crashlytics troubleshooting and FAQ](https://firebase.google.com/docs/crashlytics/troubleshooting)
- [Get started with Crashlytics for Flutter](https://firebase.google.com/docs/crashlytics/flutter/get-started)
