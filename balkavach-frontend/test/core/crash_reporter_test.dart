import 'dart:async';
import 'dart:io';

import 'package:balkavach_app/core/diagnostics/crash_redactor.dart';
import 'package:balkavach_app/core/diagnostics/crash_reporter.dart';
import 'package:balkavach_app/core/diagnostics/firebase_crash_backend.dart';
import 'package:balkavach_app/core/errors/api_exception.dart';
import 'package:balkavach_app/core/storage/app_preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_crash_backend.dart';

const _child = 'Asha Patel';
const _email = 'parent.name+kid@example.com';
const _uuid = '3f2b9c1e-8a4d-4f6b-9c2e-1a2b3c4d5e6f';
const _jwt =
    'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N';

/// Fails when [text] contains anything that looks like personal data.
void expectNoPersonalData(String text) {
  expect(text, isNot(contains('@')), reason: text);
  expect(text, isNot(contains('Asha')), reason: text);
  expect(text, isNot(contains('Patel')), reason: text);
  expect(text, isNot(contains('example.com')), reason: text);
  expect(text, isNot(contains('balkavach.tech')), reason: text);
  expect(text, isNot(contains('eyJ')), reason: text);
  expect(text, isNot(contains('hunter2')), reason: text);
  expect(text, isNot(contains('?')), reason: text);
  expect(RegExp(r'\d{5,}').hasMatch(text), isFalse, reason: text);
  expect(
    RegExp(r'[0-9a-f]{8}-[0-9a-f]{4}-').hasMatch(text),
    isFalse,
    reason: text,
  );
}

CrashReporter _reporter(
  FakeCrashBackend? backend, {
  bool consent = true,
  bool debug = false,
  bool allowDebug = false,
  bool testBuild = false,
  List<String>? log,
}) => CrashReporter(
  backend: backend,
  consent: consent,
  isDebugBuild: debug,
  allowCollectionInDebug: allowDebug,
  isTestBuild: testBuild,
  log: (m) => log?.add(m),
);

/// Installs [reporter] over stub "previous" handlers, runs [body], and always
/// restores the test framework's own handlers.
Future<void> _withHandlers(
  CrashReporter reporter,
  Future<void> Function(
    List<FlutterErrorDetails> previousFlutter,
    List<Object> previousPlatform,
  )
  body, {
  bool previousPlatformResult = true,
  bool installPreviousPlatform = true,
}) async {
  final originalFlutter = FlutterError.onError;
  final dispatcher = PlatformDispatcher.instance;
  final originalPlatform = dispatcher.onError;
  final flutterSeen = <FlutterErrorDetails>[];
  final platformSeen = <Object>[];
  FlutterError.onError = flutterSeen.add;
  dispatcher.onError = installPreviousPlatform
      ? (error, stack) {
          platformSeen.add(error);
          return previousPlatformResult;
        }
      : null;
  try {
    reporter.installGlobalHandlers();
    await body(flutterSeen, platformSeen);
  } finally {
    reporter.uninstallGlobalHandlers();
    FlutterError.onError = originalFlutter;
    dispatcher.onError = originalPlatform;
  }
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('Firebase unavailable', () {
    test('no backend is created without a Firebase app', () {
      expect(createCrashBackend(), isNull);
    });

    test(
      'nothing is sent and errors still reach the previous handlers',
      () async {
        final reporter = _reporter(null);
        expect(reporter.isAvailable, isFalse);
        expect(reporter.isCollecting, isFalse);
        await reporter.start(pushAvailable: false);
        await reporter.updateConsent(false);
        await reporter.recordNonFatal(
          StateError('x'),
          StackTrace.current,
          reason: NonFatalReason.pushRegistration,
        );
        expect(reporter.sendTestCrash(), isFalse);

        await _withHandlers(reporter, (flutter, platform) async {
          reporter.handleFlutterError(
            FlutterErrorDetails(exception: StateError('build failed')),
          );
          expect(flutter, hasLength(1));
          expect(
            reporter.handlePlatformError(StateError('async'), StackTrace.empty),
            isTrue,
          );
          expect(platform, hasLength(1));
        });
      },
    );

    test(
      'with no earlier platform handler the engine still logs the error',
      () async {
        final reporter = _reporter(null);
        await _withHandlers(reporter, installPreviousPlatform: false, (
          _,
          _,
        ) async {
          expect(
            reporter.handlePlatformError(StateError('x'), StackTrace.empty),
            isFalse,
          );
        });
      },
    );
  });

  group('consent', () {
    test(
      'off: collection is switched off and stored reports are discarded',
      () async {
        final backend = FakeCrashBackend();
        final reporter = _reporter(backend, consent: false);
        await reporter.start(pushAvailable: true);
        expect(backend.calls, ['enabled:false', 'deleteUnsent']);
        expect(reporter.isCollecting, isFalse);

        await _withHandlers(reporter, (_, _) async {
          reporter
            ..handleFlutterError(
              FlutterErrorDetails(exception: StateError('a')),
            )
            ..handlePlatformError(StateError('b'), StackTrace.empty);
          await reporter.recordNonFatal(
            StateError('c'),
            null,
            reason: NonFatalReason.pushRegistration,
          );
          await _flush();
        });
        expect(backend.records, isEmpty);
      },
    );

    test('on: collection is switched on with constant custom keys', () async {
      final backend = FakeCrashBackend();
      final reporter = _reporter(backend);
      await reporter.start(pushAvailable: true);
      expect(backend.collectionEnabled, isTrue);
      expect(backend.calls.first, 'enabled:true');
      expect(backend.keys, {'build_mode': 'debug', 'push_available': 'true'});
      expect(backend.keys.containsKey('crash_environment'), isFalse);
      expect(backend.calls, isNot(contains('deleteUnsent')));
      expect(reporter.isCollecting, isTrue);
      expect(reporter.sendTestCrash(), isFalse);
      expect(reporter.sendTestNonFatal(), isFalse);
    });

    test(
      'test build sets crash_environment=test and requires consent to crash',
      () async {
        final backend = FakeCrashBackend();
        final reporter = _reporter(backend, consent: false, testBuild: true);
        await reporter.start(pushAvailable: true);
        expect(backend.keys, isEmpty);
        expect(reporter.sendTestCrash(), isFalse);
        expect(reporter.sendTestNonFatal(), isFalse);
        expect(backend.crashes, 0);
        expect(backend.records, isEmpty);

        await reporter.updateConsent(true);
        expect(backend.keys['crash_environment'], 'test');
        expect(reporter.sendTestNonFatal(), isTrue);
        await _flush();
        expect(backend.records, hasLength(1));
        expect(backend.records.single.fatal, isFalse);
        expect(backend.records.single.reason, 'test_non_fatal');
        expectNoPersonalData(backend.records.single.payload);
        expect(reporter.sendTestCrash(), isTrue);
        expect(backend.crashes, 1);

        final startedWithConsent = FakeCrashBackend();
        final testReporter = _reporter(
          startedWithConsent,
          consent: true,
          testBuild: true,
        );
        await testReporter.start(pushAvailable: false);
        expect(startedWithConsent.keys, {
          'build_mode': 'debug',
          'push_available': 'false',
          'crash_environment': 'test',
        });
      },
    );

    test('debug builds send nothing unless explicitly allowed', () async {
      final backend = FakeCrashBackend();
      final debug = _reporter(backend, debug: true);
      await debug.start(pushAvailable: true);
      expect(debug.isCollecting, isFalse);
      expect(backend.calls, ['enabled:false', 'deleteUnsent']);

      final allowed = _reporter(
        FakeCrashBackend(),
        debug: true,
        allowDebug: true,
      );
      expect(allowed.isCollecting, isTrue);
    });

    test('granting discards pre-consent reports, then collects', () async {
      final backend = FakeCrashBackend();
      final reporter = _reporter(backend, consent: false);
      await reporter.start(pushAvailable: true);
      backend.calls.clear();

      await reporter.updateConsent(true);
      expect(backend.calls.take(2), ['deleteUnsent', 'enabled:true']);
      expect(reporter.isCollecting, isTrue);
      await reporter.recordNonFatal(
        StateError('bug'),
        null,
        reason: NonFatalReason.pushRegistration,
      );
      expect(backend.records, hasLength(1));
    });

    test(
      'revoking stops collection, discards unsent reports and later errors',
      () async {
        final backend = FakeCrashBackend();
        final reporter = _reporter(backend);
        await reporter.start(pushAvailable: false);
        backend.calls.clear();

        await reporter.updateConsent(false);
        expect(backend.calls, ['enabled:false', 'deleteUnsent']);
        expect(reporter.hasConsent, isFalse);
        expect(reporter.isCollecting, isFalse);

        await _withHandlers(reporter, (_, _) async {
          reporter.handlePlatformError(StateError('after'), StackTrace.empty);
          await _flush();
        });
        expect(backend.records, isEmpty);
      },
    );

    test('the choice is off by default and survives a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final fresh = AppPreferences(await SharedPreferences.getInstance());
      expect(fresh.crashReportingEnabled, isFalse);
      await fresh.setCrashReportingEnabled(true);

      // A "restart": a new process reads what the last one stored.
      final stored = (await SharedPreferences.getInstance()).getBool(
        'diagnostics.crash_reporting_enabled',
      );
      SharedPreferences.setMockInitialValues({
        'diagnostics.crash_reporting_enabled': stored!,
      });
      final restarted = AppPreferences(await SharedPreferences.getInstance());
      expect(restarted.crashReportingEnabled, isTrue);

      final backend = FakeCrashBackend();
      await _reporter(
        backend,
        consent: restarted.crashReportingEnabled,
      ).start(pushAvailable: true);
      expect(backend.collectionEnabled, isTrue);

      await restarted.setCrashReportingEnabled(false);
      SharedPreferences.setMockInitialValues({
        'diagnostics.crash_reporting_enabled': false,
      });
      final revoked = AppPreferences(await SharedPreferences.getInstance());
      expect(revoked.crashReportingEnabled, isFalse);
    });
  });

  group('global handlers', () {
    test('installs both handlers and restores the previous ones', () async {
      final reporter = _reporter(FakeCrashBackend());
      final originalFlutter = FlutterError.onError;
      final originalPlatform = PlatformDispatcher.instance.onError;
      reporter.installGlobalHandlers();
      try {
        expect(FlutterError.onError, isNot(same(originalFlutter)));
        expect(PlatformDispatcher.instance.onError, isNotNull);
      } finally {
        reporter.uninstallGlobalHandlers();
      }
      expect(FlutterError.onError, same(originalFlutter));
      expect(PlatformDispatcher.instance.onError, same(originalPlatform));
    });

    test(
      'framework errors: the previous handler runs and a fatal is sent',
      () async {
        final backend = FakeCrashBackend();
        final reporter = _reporter(backend);
        final stack = StackTrace.current;
        await _withHandlers(reporter, (flutter, _) async {
          FlutterError.onError!(
            FlutterErrorDetails(
              exception: StateError('Bad state for $_child'),
              stack: stack,
              library: 'widgets library',
              context: ErrorDescription('building Text("$_child")'),
              informationCollector: () => [
                DiagnosticsProperty<String>('child', _child),
                ErrorDescription('email $_email'),
              ],
            ),
          );
          await _flush();
          expect(flutter, hasLength(1));
        });
        expect(backend.records, hasLength(1));
        final record = backend.records.single;
        expect(record.fatal, isTrue);
        expect(record.reason, 'flutter_error');
        expect(record.stack, same(stack));
        expect(record.error.typeName, 'StateError');
        expectNoPersonalData(record.payload);
      },
    );

    test('silent framework errors are not reported', () async {
      final backend = FakeCrashBackend();
      final reporter = _reporter(backend);
      await _withHandlers(reporter, (flutter, _) async {
        reporter.handleFlutterError(
          FlutterErrorDetails(exception: StateError('image'), silent: true),
        );
        await _flush();
        expect(flutter, hasLength(1));
      });
      expect(backend.records, isEmpty);
    });

    test(
      'uncaught async errors are fatal and defer to the previous handler',
      () async {
        final backend = FakeCrashBackend();
        final reporter = _reporter(backend);
        await _withHandlers(reporter, previousPlatformResult: true, (
          _,
          platform,
        ) async {
          final handled = PlatformDispatcher.instance.onError!(
            StateError('async bug'),
            StackTrace.current,
          );
          await _flush();
          expect(handled, isTrue);
          expect(platform, hasLength(1));
        });
        expect(backend.records.single.fatal, isTrue);
        expect(backend.records.single.reason, 'uncaught_async');
      },
    );

    test('a failing backend never throws into the app', () async {
      final log = <String>[];
      final backend = FakeCrashBackend()..throwOnRecord = StateError('sdk');
      final reporter = _reporter(backend, log: log);
      await _withHandlers(reporter, (flutter, _) async {
        reporter.handleFlutterError(
          FlutterErrorDetails(exception: StateError('a')),
        );
        expect(
          reporter.handlePlatformError(StateError('b'), StackTrace.empty),
          isTrue,
        );
        await _flush();
        expect(flutter, hasLength(1));
      });
      expect(log, isNotEmpty);
      expect(log.join(), isNot(contains('sdk')));
    });

    test('an error raised while reporting is not reported again', () async {
      final backend = FakeCrashBackend();
      final reporter = _reporter(backend);
      backend.onRecord = () =>
          reporter.handlePlatformError(StateError('loop'), StackTrace.empty);
      await _withHandlers(reporter, (_, platform) async {
        reporter.handlePlatformError(StateError('first'), StackTrace.empty);
        await _flush();
        // The nested error still reached the previous handler.
        expect(platform, hasLength(2));
      });
      expect(backend.records, hasLength(1));
    });

    test('reports are capped per app run', () async {
      final backend = FakeCrashBackend();
      final reporter = _reporter(backend);
      for (var i = 0; i < crashReportsPerSession + 10; i++) {
        await reporter.recordNonFatal(
          StateError('again'),
          null,
          reason: NonFatalReason.notificationLaunch,
        );
      }
      expect(backend.records, hasLength(crashReportsPerSession));
    });
  });

  group('non-fatal errors', () {
    test(
      'unexpected errors are sent as non-fatal with a constant reason',
      () async {
        final backend = FakeCrashBackend();
        final reporter = _reporter(backend);
        await reporter.recordNonFatal(
          StateError('Bad state'),
          StackTrace.current,
          reason: NonFatalReason.pushRegistration,
        );
        final record = backend.records.single;
        expect(record.fatal, isFalse);
        expect(record.reason, 'push_registration');
      },
    );

    test('expected failures are never reported', () async {
      final backend = FakeCrashBackend();
      final reporter = _reporter(backend);
      for (final error in <Object>[
        const NetworkException(),
        const RequestTimeoutException(),
        const UnauthorizedException(message: 'no'),
        DioException(requestOptions: RequestOptions(path: '/x')),
        TimeoutException('slow'),
      ]) {
        await reporter.recordNonFatal(
          error,
          null,
          reason: NonFatalReason.pushRegistration,
        );
      }
      expect(backend.records, isEmpty);
    });

    test('the test crash only works in test builds with consent', () {
      final backend = FakeCrashBackend();
      // kCrashTestToolsEnabled is false in this test run.
      expect(_reporter(backend).sendTestCrash(), kCrashTestToolsEnabled);
      expect(backend.crashes, kCrashTestToolsEnabled ? 1 : 0);
    });
  });

  group('redaction', () {
    test('removes personal data from diagnostic text', () {
      final inputs = [
        'Failed for $_email',
        'GET https://api.balkavach.tech/verify-email?email=$_email failed',
        '/login-code?email=a%40b.com&code=123456',
        'Authorization: Bearer abc.def.ghi',
        'token=$_jwt',
        'refresh_token: "r1-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"',
        'password=hunter2 next',
        'child $_uuid not found',
        'call +91 98765 43210 now',
        'OTP 482913 expired',
        'Invalid argument (name): "$_child"',
        "Unexpected 'Asha Patel'",
        'body {"full_name":"$_child","email":"$_email"}',
        'link code K7Q2M9X4P8R6T3W5Z1',
        'name: Asha',
      ];
      for (final input in inputs) {
        final out = redactDiagnostic(input);
        expectNoPersonalData(out);
        expect(out, isNot(contains('\n')));
      }
    });

    test('keeps useful developer text and limits the length', () {
      expect(
        redactDiagnostic('Bad state: No element'),
        'Bad state: No element',
      );
      expect(
        redactDiagnostic('A RenderFlex overflowed by 42 pixels on the right.'),
        'A RenderFlex overflowed by 42 pixels on the right.',
      );
      expect(
        redactDiagnostic('setCrashlyticsCollectionEnabled failed'),
        'setCrashlyticsCollectionEnabled failed',
      );
      expect(
        redactDiagnostic('x' * 500).length,
        lessThanOrEqualTo(crashMessageMaxLength),
      );
    });

    test('exception messages never leave the phone', () {
      final cases = <Object>[
        DioException(
          requestOptions: RequestOptions(
            path: 'https://api.balkavach.tech/api/v1/auth/login?email=$_email',
          ),
          message: 'Login failed for $_child',
        ),
        const FormatException('Unexpected character', '{"name":"$_child"}'),
        Exception('token=$_jwt for $_email'),
        PlatformException(code: 'ERROR', message: _email, details: _child),
        const HttpException('fail https://x.example.com/?email=a@b.c'),
        'thrown string $_email',
      ];
      for (final error in cases) {
        final safe = SanitizedError.from(error);
        expect(safe.message, anyOf(isNull, startsWith('code ')));
        expectNoPersonalData(safe.toString());
      }
      expect(
        SanitizedError.from(
          const ValidationException(message: 'Email $_email already used'),
        ).toString(),
        'ValidationException: status 422',
      );
    });

    test('our own error messages are dropped; free text is never sent', () {
      for (final error in <Object>[
        StateError('No session for $_child'),
        ArgumentError.value(_child, 'name'),
        UnimplementedError('todo for $_email'),
        AssertionError('child $_child missing'),
      ]) {
        final safe = SanitizedError.from(error);
        expect(safe.message, isNull, reason: '$error');
        expectNoPersonalData(safe.toString());
      }
    });

    test('runtime-worded errors keep a redacted one-line message', () {
      expect(
        SanitizedError.from(StateError('No element')).toString(),
        'StateError: Bad state: No element',
      );
      final range = SanitizedError.from(RangeError.range(5, 0, 3, 'index'));
      expect(range.message, contains('Not in inclusive range 0..3: 5'));

      Object? typeError;
      try {
        const dynamic value = _child;
        // ignore: unused_local_variable
        final int n = value as int;
      } on TypeError catch (e) {
        typeError = e;
      }
      final type = SanitizedError.from(typeError!);
      expect(type.message, contains('is not a subtype of type'));
      expectNoPersonalData(type.toString());

      final flutter = SanitizedError.from(
        FlutterError.fromParts([
          ErrorSummary('A RenderFlex overflowed by 12 pixels.'),
          ErrorDescription('RenderParagraph text: "$_child"'),
        ]),
      );
      expect(flutter.message, 'A RenderFlex overflowed by 12 pixels.');
    });

    test('custom key values must be short constants', () {
      expect(safeCustomKeyValue('release'), 'release');
      expect(safeCustomKeyValue('true'), 'true');
      expect(safeCustomKeyValue(_email), isNull);
      expect(safeCustomKeyValue(_child), isNull);
      expect(safeCustomKeyValue('a' * 40), isNull);
    });
  });

  group('source guards', () {
    final libFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    String read(String path) => File(path).readAsStringSync();

    test('no user identifiers and no Analytics anywhere in the app', () {
      for (final file in libFiles) {
        final source = file.readAsStringSync();
        expect(source, isNot(contains('setUserIdentifier')), reason: file.path);
        expect(
          source,
          isNot(contains('firebase_analytics')),
          reason: file.path,
        );
      }
      expect(read('pubspec.yaml'), isNot(contains('firebase_analytics')));
    });

    test('only the backend adapter talks to Crashlytics', () {
      final users = [
        for (final file in libFiles)
          if (file.readAsStringSync().contains('package:firebase_crashlytics/'))
            file.path.replaceAll(r'\', '/'),
      ];
      expect(users, ['lib/core/diagnostics/firebase_crash_backend.dart']);
    });

    test('Firebase is initialised in exactly one place', () {
      // Code lines only: generated files mention the call in doc comments.
      final inits = [
        for (final file in libFiles)
          for (final line in file.readAsLinesSync())
            if (!line.trimLeft().startsWith('//') &&
                line.contains('Firebase.initializeApp('))
              file.path.replaceAll(r'\', '/'),
      ];
      expect(inits, ['lib/core/push/push_token_source.dart']);
    });

    test('handlers are installed after Firebase starts and before runApp', () {
      final source = read('lib/bootstrap.dart');
      final firebase = source.indexOf('createPushTokenSource()');
      final install = source.indexOf('installGlobalHandlers()');
      final run = source.indexOf('runApp(');
      expect(firebase, isNonNegative);
      expect(install, greaterThan(firebase));
      expect(run, greaterThan(install));
    });

    test('Android turns automatic collection off by default', () {
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      expect(
        RegExp(
          r'android:name="firebase_crashlytics_collection_enabled"\s+'
          r'android:value="false"',
        ).hasMatch(manifest),
        isTrue,
      );
      final gradle = read('android/app/build.gradle.kts');
      expect(
        gradle,
        contains('apply(plugin = "com.google.firebase.crashlytics")'),
      );
    });
  });
}
