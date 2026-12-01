# BALKAVACH — Separate Firebase Test Environment Implementation Plan

- **Date:** 2026-12-01
- **Status:** `SUPERSEDED BY OWNER DECISION (2026-12-01)` — Owner decided to use **only the existing Firebase project (`balkavach-vk`, `com.balkavach.balkavach_app`)** and not create a second Firebase project or Android app. Dedicated test builds use `--dart-define=BALKAVACH_CRASH_TEST=true` (which attaches `crash_environment=test`) and a distinct `--build-number`, sharing the `balkavach-vk` Crashlytics dashboard. See [docs/firebase-crashlytics-setup.md](file:///c:/Users/PC/BALKAVACH-AI-----APP/docs/firebase-crashlytics-setup.md) §5. Kept below for historical reference only.
- **Goal:** Isolate Crashlytics test crashes, debug/QA builds, and R8 mapping uploads from the production Firebase project (`balkavach-vk`, Android app `com.balkavach.balkavach_app`, App ID `1:944002524542:android:c1873f042866f4b0e03f2f`).

---

## 1. Why a Separate Firebase Test Project is Recommended

Currently, `balkavach-frontend/android/app/google-services.json` and `lib/firebase_options.dart` point every build to `balkavach-vk`. Without flavor separation, forced test crashes (`BALKAVACH_CRASH_TEST=true`) and QA non-fatals mix with production crash-free metrics and alert streams.

---

## 2. Proposed Firebase Project & Android App Registration

1. **Create a separate Firebase project** in Firebase Console (e.g., `balkavach-vk-test` / "BalKavach Test").
2. **Do not link Google Analytics** (matches production privacy posture).
3. **Register an Android app** in `balkavach-vk-test`:
   - **Android package name:** `com.balkavach.balkavach_app.dev` (matches an Android `dev` product flavor with `applicationIdSuffix = ".dev"`).
   - **App nickname:** `BalKavach (Test)`
4. **Enable Crashlytics** in `balkavach-vk-test` → **Crashlytics** → select `com.balkavach.balkavach_app.dev`.
5. **Download `google-services.json`** from the test project.

---

## 3. Android Product Flavors & `google-services.json` Separation

Modify `balkavach-frontend/android/app/build.gradle.kts` (when authorized):

1. **Move `google-services.json` into flavor directories** (never commit test/prod credentials without reviewing repo policy; note production `google-services.json` is currently tracked):
   - `android/app/src/prod/google-services.json` → `balkavach-vk` (`com.balkavach.balkavach_app`)
   - `android/app/src/dev/google-services.json` → `balkavach-vk-test` (`com.balkavach.balkavach_app.dev`)
2. **Define `flavorDimensions` and `productFlavors` in `android/app/build.gradle.kts`:**
   ```kotlin
   flavorDimensions += "env"
   productFlavors {
       create("dev") {
           dimension = "env"
           applicationIdSuffix = ".dev"
           versionNameSuffix = "-dev"
       }
       create("prod") {
           dimension = "env"
       }
   }
   ```
3. **Update the `google-services.json` Gradle guard** in `android/app/build.gradle.kts:112-115` so it checks `file("src/prod/google-services.json").exists() || file("src/dev/google-services.json").exists()` (or applies the plugins unconditionally when flavor files exist, since `com.google.gms.google-services` resolves `src/<flavor>/google-services.json` automatically per variant).
4. **Keep `Firebase.initializeApp()` in `lib/core/push/push_token_source.dart:105`:** Because `createPushTokenSource()` calls `Firebase.initializeApp()` with no `options`, Android reads the variant's merged `google-services.json` resources automatically — no duplicate `firebase_options_<env>.dart` files are required.

---

## 4. Build Commands & Guardrails

- **Test / QA release APK (with test crash button enabled):**
  ```bash
  cd balkavach-frontend
  flutter build apk --release --flavor dev --dart-define=BALKAVACH_CRASH_TEST=true --build-number=9001
  ```
- **Test / QA debug run (if testing in debug mode):**
  ```bash
  flutter run --debug --flavor dev --dart-define=BALKAVACH_CRASH_TEST=true --dart-define=BALKAVACH_CRASHLYTICS_DEBUG=true
  ```
- **Production store bundle (never set `BALKAVACH_CRASH_TEST` or `BALKAVACH_CRASHLYTICS_DEBUG`):**
  ```bash
  flutter build appbundle --release --flavor prod
  ```
- **Note on signing:** Release builds in `app/build.gradle.kts:74-89` require `android/key.properties` and a valid keystore; debug builds use the debug key.

---

## 5. Crashlytics Test Delivery & R8 Mapping Upload Verification

1. **R8 mapping upload check:** During `flutter build apk --release --flavor dev ...`, inspect the Gradle build output for `uploadCrashlyticsMappingFileDevRelease` completing without error (requires network access to Firebase).
2. **Merged manifest check:** Verify `build/app/intermediates/merged_manifests/devRelease/processDevReleaseManifest/AndroidManifest.xml` still contains `firebase_crashlytics_collection_enabled="false"`.
3. **End-to-end crash delivery (test device only):**
   - Install the `devRelease` APK on a test device.
   - Sign in with a test parent account, open **Parent Settings → Send crash reports**, and turn it **ON**.
   - Tap **Send test crash (test build only)** (`Key('settings.crashReports.testCrash')`).
   - **Reopen the app** so Crashlytics uploads the stored crash report.
   - In Firebase Console (`balkavach-vk-test` → Crashlytics), verify within ~5 minutes that:
     - The crash appears under `com.balkavach.balkavach_app.dev` build `9001`.
     - Stack trace frames are deobfuscated (confirming R8 mapping upload worked).
     - Custom keys `build_mode=release` and `push_available` are present, and **no user identifier** is attached.
   - Turn **Send crash reports** **OFF** and uninstall the `dev` APK.
