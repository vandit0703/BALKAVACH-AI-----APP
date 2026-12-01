import 'dart:async';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/api_exception.dart';
import 'crash_redactor.dart';

/// Lets a debug build send reports (`--dart-define=BALKAVACH_CRASHLYTICS_DEBUG=true`).
/// Only for a dedicated test device; see docs/firebase-crashlytics-setup.md.
const kCrashlyticsDebugCollection = bool.fromEnvironment(
  'BALKAVACH_CRASHLYTICS_DEBUG',
);

/// Shows the "send a test crash" control in Parent Settings
/// (`--dart-define=BALKAVACH_CRASH_TEST=true`). Never set for a store build.
const kCrashTestToolsEnabled = bool.fromEnvironment('BALKAVACH_CRASH_TEST');

/// Where a crash report goes. Firebase Crashlytics in the app; a fake in
/// tests. There is deliberately no way to attach a user identifier.
abstract interface class CrashBackend {
  /// Turns automatic (native and Dart) collection on or off. Persisted by the
  /// SDK, so native crashes on the next launch follow the last choice.
  Future<void> setCollectionEnabled(bool enabled);

  /// Discards reports stored on the phone that were not sent yet.
  Future<void> deleteUnsentReports();

  /// Sends one already-sanitized error.
  Future<void> recordError(
    SanitizedError error,
    StackTrace? stack, {
    required bool fatal,
    required String reason,
  });

  /// Sets one custom key. Values are short constants (see [CrashKey]).
  Future<void> setCustomKey(String key, String value);

  /// Forces a native crash. Test builds only ([kCrashTestToolsEnabled]).
  void crash();
}

/// Why a non-fatal error was reported. A fixed list, so no reason can ever
/// carry interpolated data.
enum NonFatalReason {
  pushRegistration('push_registration'),
  notificationLaunch('notification_launch'),
  testNonFatal('test_non_fatal');

  const NonFatalReason(this.code);

  final String code;
}

/// The only custom keys ever set.
enum CrashKey {
  buildMode('build_mode'),
  pushAvailable('push_available'),
  crashEnvironment('crash_environment');

  const CrashKey(this.key);

  final String key;
}

/// Expected failures (offline, server said no, timeouts, user cancelled)
/// are product behaviour, not defects, and are never reported as non-fatal.
bool isExpectedFailure(Object error) =>
    error is ApiException || error is DioException || error is TimeoutException;

/// Most reports sent in one app run. Crashlytics keeps only the latest few
/// non-fatals per session anyway; the cap also breaks any error loop (for
/// example a widget that fails on every frame).
const crashReportsPerSession = 25;

/// Reports crashes and selected errors to a [CrashBackend], only when a
/// parent consented, the backend exists (Firebase is configured) and this is
/// not a debug build (unless [allowCollectionInDebug]).
///
/// The global handlers always run the handlers that were installed before
/// them, so errors still reach the console (and any debug diagnostics) when
/// reporting is off or Firebase is missing. Nothing here throws.
class CrashReporter {
  CrashReporter({
    this._backend,
    required this._consent,
    this._allowCollectionInDebug = kCrashlyticsDebugCollection,
    this._isDebugBuild = kDebugMode,
    this._isTestBuild = kCrashTestToolsEnabled,
    void Function(String message)? log,
  }) : _log = log ?? debugPrint;

  /// A reporter that never sends anything (no Firebase on this build).
  CrashReporter.unavailable() : this(consent: false);

  final CrashBackend? _backend;
  final bool _allowCollectionInDebug;
  final bool _isDebugBuild;
  final bool _isTestBuild;
  final void Function(String message) _log;
  bool _consent;

  bool _installed = false;
  FlutterExceptionHandler? _previousFlutterHandler;
  ErrorCallback? _previousPlatformHandler;

  /// True while a report is being handed to the backend, so an error raised
  /// by the backend itself is never reported again (no loops).
  bool _reporting = false;
  int _sent = 0;

  /// False when this build has no Firebase (crash reporting cannot work).
  bool get isAvailable => _backend != null;

  /// The parent's stored choice.
  bool get hasConsent => _consent;

  /// Whether reports are actually sent right now.
  bool get isCollecting =>
      _backend != null &&
      _consent &&
      (!_isDebugBuild || _allowCollectionInDebug);

  /// Applies the stored consent at startup. With no consent, collection is
  /// switched off and reports stored on the phone are discarded.
  Future<void> start({required bool pushAvailable}) async {
    final backend = _backend;
    if (backend == null) return;
    await _guard('start', () async {
      if (isCollecting) {
        await backend.setCollectionEnabled(true);
        await _setKey(CrashKey.buildMode, _buildMode);
        await _setKey(CrashKey.pushAvailable, '$pushAvailable');
        if (_isTestBuild) await _setKey(CrashKey.crashEnvironment, 'test');
      } else {
        await backend.setCollectionEnabled(false);
        await backend.deleteUnsentReports();
      }
    });
  }

  /// A parent changed the setting. Turning it on discards anything stored
  /// before consent and then starts collecting; turning it off stops
  /// collection and discards reports not sent yet.
  Future<void> updateConsent(bool consent) async {
    final backend = _backend;
    if (consent == _consent) return;
    if (!consent) {
      _consent = false;
      if (backend == null) return;
      await _guard('revoke', () async {
        await backend.setCollectionEnabled(false);
        await backend.deleteUnsentReports();
      });
      return;
    }
    if (backend == null) {
      _consent = true;
      return;
    }
    await _guard('grant', () async {
      await backend.deleteUnsentReports();
      _consent = true;
      await backend.setCollectionEnabled(isCollecting);
      if (isCollecting) {
        await _setKey(CrashKey.buildMode, _buildMode);
        if (_isTestBuild) await _setKey(CrashKey.crashEnvironment, 'test');
      }
    });
    _consent = true;
  }

  /// Installs the Flutter framework and platform (uncaught async) handlers.
  /// Call once, after Firebase initialisation and before `runApp`.
  void installGlobalHandlers() {
    if (_installed) return;
    _installed = true;
    _previousFlutterHandler = FlutterError.onError;
    FlutterError.onError = handleFlutterError;
    final dispatcher = PlatformDispatcher.instance;
    _previousPlatformHandler = dispatcher.onError;
    dispatcher.onError = handlePlatformError;
  }

  /// Restores the handlers that were there before [installGlobalHandlers].
  void uninstallGlobalHandlers() {
    if (!_installed) return;
    _installed = false;
    FlutterError.onError = _previousFlutterHandler;
    PlatformDispatcher.instance.onError = _previousPlatformHandler;
    _previousFlutterHandler = null;
    _previousPlatformHandler = null;
  }

  /// Framework errors (build, layout, paint, gestures). The previous handler
  /// (normally the console dump) always runs first. Errors Flutter marks as
  /// `silent` (for example a failed image download) are not reported.
  void handleFlutterError(FlutterErrorDetails details) {
    final previous = _previousFlutterHandler;
    try {
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
    } finally {
      if (!details.silent) {
        unawaited(
          _report(
            details.exception,
            details.stack,
            fatal: true,
            reason: 'flutter_error',
          ),
        );
      }
    }
  }

  /// Uncaught asynchronous errors. Reports, then defers to the previous
  /// handler; with none, returns `false` so the engine still logs the error
  /// exactly as it did before crash reporting existed.
  bool handlePlatformError(Object error, StackTrace stack) {
    unawaited(_report(error, stack, fatal: true, reason: 'uncaught_async'));
    final previous = _previousPlatformHandler;
    if (previous == null) return false;
    return previous(error, stack);
  }

  /// Reports a caught error that points at a defect. Expected failures
  /// ([isExpectedFailure]) are ignored.
  Future<void> recordNonFatal(
    Object error,
    StackTrace? stack, {
    required NonFatalReason reason,
  }) async {
    if (isExpectedFailure(error)) return;
    await _report(error, stack, fatal: false, reason: reason.code);
  }

  /// Forces a native crash to verify the setup. Only in builds made with
  /// [kCrashTestToolsEnabled], and only while reports are being collected.
  bool sendTestCrash() {
    final backend = _backend;
    if (!_isTestBuild || backend == null || !isCollecting) {
      return false;
    }
    backend.crash();
    return true;
  }

  /// Records a controlled, sanitized non-fatal error without crashing the app.
  /// Only in builds made with [kCrashTestToolsEnabled], and only while reports
  /// are being collected.
  bool sendTestNonFatal() {
    if (!_isTestBuild || _backend == null || !isCollecting) {
      return false;
    }
    unawaited(
      recordNonFatal(
        StateError('Controlled non-fatal QA test'),
        StackTrace.current,
        reason: NonFatalReason.testNonFatal,
      ),
    );
    return true;
  }

  Future<void> _report(
    Object error,
    StackTrace? stack, {
    required bool fatal,
    required String reason,
  }) async {
    final backend = _backend;
    if (backend == null || !isCollecting) return;
    if (_reporting || _sent >= crashReportsPerSession) return;
    _reporting = true;
    _sent++;
    final Future<void> pending;
    try {
      pending = backend.recordError(
        SanitizedError.from(error),
        stack,
        fatal: fatal,
        reason: redactDiagnostic(reason, maxLength: 40),
      );
    } on Object catch (e) {
      _log('Crash report not sent (${e.runtimeType}).');
      return;
    } finally {
      _reporting = false;
    }
    try {
      await pending;
    } on Object catch (e) {
      _log('Crash report not sent (${e.runtimeType}).');
    }
  }

  Future<void> _setKey(CrashKey key, String value) async {
    final safe = safeCustomKeyValue(value);
    if (safe == null) return;
    await _backend?.setCustomKey(key.key, safe);
  }

  Future<void> _guard(String step, Future<void> Function() body) async {
    try {
      await body();
    } on Object catch (e) {
      // Reporting must never break the app; the console still has the error.
      _log('Crash reporting $step failed (${e.runtimeType}).');
    }
  }

  String get _buildMode => kReleaseMode
      ? 'release'
      : kProfileMode
      ? 'profile'
      : 'debug';
}

/// Overridden in `bootstrap()` with the started reporter.
final crashReporterProvider = Provider<CrashReporter>(
  (ref) => CrashReporter.unavailable(),
);
