import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'crash_redactor.dart';
import 'crash_reporter.dart';

/// Firebase Crashlytics behind [CrashBackend]. Nothing else in the app
/// imports `firebase_crashlytics`.
class FirebaseCrashBackend implements CrashBackend {
  FirebaseCrashBackend(this._crashlytics);

  final FirebaseCrashlytics _crashlytics;

  @override
  Future<void> setCollectionEnabled(bool enabled) =>
      _crashlytics.setCrashlyticsCollectionEnabled(enabled);

  @override
  Future<void> deleteUnsentReports() => _crashlytics.deleteUnsentReports();

  @override
  Future<void> recordError(
    SanitizedError error,
    StackTrace? stack, {
    required bool fatal,
    required String reason,
  }) => _crashlytics.recordError(
    error,
    stack,
    reason: reason,
    fatal: fatal,
    // The console already printed the original error via the previous
    // handler; printing again here would only duplicate it.
    printDetails: false,
  );

  @override
  Future<void> setCustomKey(String key, String value) =>
      _crashlytics.setCustomKey(key, value);

  @override
  void crash() => _crashlytics.crash();
}

/// The Crashlytics backend when Firebase was initialised (by
/// `createPushTokenSource()`, which stays the only place that initialises
/// Firebase); `null` otherwise, and crash reporting is then unavailable.
CrashBackend? createCrashBackend() {
  try {
    if (Firebase.apps.isEmpty) return null;
    return FirebaseCrashBackend(FirebaseCrashlytics.instance);
  } on Object {
    return null;
  }
}
