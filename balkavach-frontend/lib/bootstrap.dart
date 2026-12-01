import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/diagnostics/crash_reporter.dart';
import 'core/diagnostics/firebase_crash_backend.dart';
import 'core/push/notification_open_source.dart';
import 'core/push/push_token_source.dart';
import 'core/storage/app_preferences.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final appPreferences = AppPreferences(prefs);
  // Push is optional: without a Firebase configuration this is a no-op source.
  // This is also the only place Firebase is initialised.
  final pushSource = await createPushTokenSource();
  // Crash reporting is off unless a parent turned it on in Parent Settings.
  final crashReporter = CrashReporter(
    backend: createCrashBackend(),
    consent: appPreferences.crashReportingEnabled,
  )..installGlobalHandlers();
  try {
    await crashReporter
        .start(pushAvailable: pushSource.isAvailable)
        .timeout(const Duration(seconds: 3));
  } on TimeoutException {
    // Never hold the app back for diagnostics.
  }
  runApp(
    ProviderScope(
      overrides: [
        appPreferencesProvider.overrideWithValue(appPreferences),
        pushTokenSourceProvider.overrideWithValue(pushSource),
        crashReporterProvider.overrideWithValue(crashReporter),
        if (pushSource.isAvailable)
          notificationOpenSourceProvider.overrideWithValue(
            FirebaseNotificationOpenSource(
              local: pushSource is FirebasePushTokenSource
                  ? pushSource.local
                  : null,
            ),
          ),
      ],
      // Screens offer explicit retry; silent automatic retries would hide
      // auth failures and hammer a sleeping server.
      retry: (_, _) => null,
      child: const BalKavachApp(),
    ),
  );
}
