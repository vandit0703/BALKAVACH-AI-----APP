import 'dart:async';

import 'package:balkavach_app/core/diagnostics/crash_reporter.dart';
import 'package:balkavach_app/core/push/push_token_source.dart';
import 'package:balkavach_app/features/authentication/presentation/session_controller.dart';
import 'package:balkavach_app/features/notifications/presentation/push_registration.dart';
import 'package:balkavach_app/features/settings/presentation/crash_reporting_card.dart';
import 'package:balkavach_app/features/settings/presentation/parent_settings_screen.dart';
import 'package:balkavach_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_crash_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _prefKey = 'diagnostics.crash_reporting_enabled';

final _switch = find.byKey(const Key('settings.crashReports.switch'));

Future<void> _pumpCard(
  WidgetTester tester,
  Harness h,
  CrashReporter reporter,
) async {
  await pumpScreen(
    tester,
    const Scaffold(body: SingleChildScrollView(child: CrashReportingCard())),
    overrides: [
      ...h.overrides,
      crashReporterProvider.overrideWithValue(reporter),
    ],
  );
}

bool _switchValue(WidgetTester tester) =>
    tester.widget<SwitchListTile>(_switch).value;

class _ThrowingSource implements PushTokenSource {
  _ThrowingSource(this.error);

  final Object error;

  @override
  bool get isAvailable => true;

  @override
  Future<bool> requestPermission() async => throw error;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Stream<void> get onMessage => const Stream.empty();

  @override
  Future<void> deleteToken() async {}
}

void main() {
  group('parent setting', () {
    testWidgets('is off by default, explains itself and can be turned on', (
      tester,
    ) async {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: onboardedPrefs,
      );
      final backend = FakeCrashBackend();
      final reporter = CrashReporter(
        backend: backend,
        consent: h.prefs.crashReportingEnabled,
        isDebugBuild: false,
      );
      await _pumpCard(tester, h, reporter);

      expect(find.text('Send crash reports'), findsOneWidget);
      expect(_switchValue(tester), isFalse);

      await tester.tap(find.text('What is sent'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Firebase Crashlytics'), findsOneWidget);
      expect(find.textContaining('including Child Mode'), findsOneWidget);

      await tester.tap(_switch);
      await tester.pumpAndSettle();
      expect(_switchValue(tester), isTrue);
      expect(h.prefs.crashReportingEnabled, isTrue);
      expect(reporter.isCollecting, isTrue);
      expect(backend.calls.take(2), ['deleteUnsent', 'enabled:true']);
      expect(find.text('Crash reports turned on.'), findsOneWidget);
      // No test-crash or test-non-fatal controls outside dedicated test builds.
      expect(
        find.byKey(const Key('settings.crashReports.testCrash')),
        kCrashTestToolsEnabled ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(const Key('settings.crashReports.testNonFatal')),
        kCrashTestToolsEnabled ? findsOneWidget : findsNothing,
      );
    });

    testWidgets('remembers the choice and turning it off stops reporting', (
      tester,
    ) async {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: {...onboardedPrefs, _prefKey: true},
      );
      final backend = FakeCrashBackend();
      final reporter = CrashReporter(
        backend: backend,
        consent: h.prefs.crashReportingEnabled,
        isDebugBuild: false,
      );
      await reporter.start(pushAvailable: true);
      await _pumpCard(tester, h, reporter);
      expect(_switchValue(tester), isTrue);
      backend.calls.clear();

      await tester.tap(_switch);
      await tester.pumpAndSettle();
      expect(_switchValue(tester), isFalse);
      expect(h.prefs.crashReportingEnabled, isFalse);
      expect(backend.calls, ['enabled:false', 'deleteUnsent']);
      expect(reporter.isCollecting, isFalse);
      expect(find.text('Crash reports turned off.'), findsOneWidget);
    });

    testWidgets('is disabled with an explanation when Firebase is missing', (
      tester,
    ) async {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: {...onboardedPrefs, _prefKey: true},
      );
      await _pumpCard(tester, h, CrashReporter.unavailable());
      expect(_switchValue(tester), isFalse);
      expect(tester.widget<SwitchListTile>(_switch).onChanged, isNull);
      expect(
        find.text('Crash reporting is not set up in this version of the app.'),
        findsOneWidget,
      );
    });

    testWidgets('appears in Parent Settings', (tester) async {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: onboardedPrefs,
      );
      h.backend
        ..reply('GET', '/api/v1/settings/me', Fx.userSettings())
        ..reply('GET', '/api/v1/settings/families/${Fx.familyId}', {
          'family_id': Fx.familyId,
          'default_language': 'en',
          'mission_settings': {'timezone': 'Asia/Kolkata'},
          'reward_settings': <String, Object?>{},
          'video_settings': {'enabled': true, 'default_daily_limit_seconds': 0},
          'updated_at': null,
        });
      await pumpScreen(
        tester,
        const ParentSettingsScreen(),
        overrides: [
          ...h.overrides,
          crashReporterProvider.overrideWithValue(
            CrashReporter(backend: FakeCrashBackend(), consent: false),
          ),
        ],
      );
      await tester.scrollUntilVisible(_switch, 200);
      expect(_switch, findsOneWidget);
    });
  });

  group('child mode', () {
    testWidgets('never shows the setting', (tester) async {
      final h = await Harness.create(
        session: Fx.childSession(),
        prefs: onboardedPrefs,
      );
      await _pumpCard(
        tester,
        h,
        CrashReporter(backend: FakeCrashBackend(), consent: false),
      );
      expect(_switch, findsNothing);
    });

    test('cannot change the choice', () async {
      final h = await Harness.create(
        session: Fx.childSession(),
        prefs: onboardedPrefs,
      );
      final backend = FakeCrashBackend();
      final reporter = CrashReporter(
        backend: backend,
        consent: false,
        isDebugBuild: false,
      );
      final container = ProviderContainer(
        overrides: [
          ...h.overrides,
          crashReporterProvider.overrideWithValue(reporter),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);

      final changed = await container
          .read(crashReportingConsentProvider.notifier)
          .setEnabled(true);
      expect(changed, isFalse);
      expect(h.prefs.crashReportingEnabled, isFalse);
      expect(container.read(crashReportingConsentProvider), isFalse);
      expect(reporter.isCollecting, isFalse);
      expect(backend.calls, isEmpty);
    });
  });

  group('push registration (FCM) non-fatal reporting', () {
    Future<FakeCrashBackend> run(Object error, {bool consent = true}) async {
      final h = await Harness.create(session: Fx.parentSession());
      h.backend.reply(
        'GET',
        '/api/v1/settings/me',
        Fx.userSettings(push: true),
      );
      final backend = FakeCrashBackend();
      final container = ProviderContainer(
        overrides: [
          ...h.overrides,
          pushTokenSourceProvider.overrideWithValue(_ThrowingSource(error)),
          crashReporterProvider.overrideWithValue(
            CrashReporter(
              backend: backend,
              consent: consent,
              isDebugBuild: false,
            ),
          ),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);
      await container.read(userSettingsProvider.future);
      container.listen(pushRegistrationProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(container.read(pushRegistrationProvider), PushStatus.failed);
      return backend;
    }

    test(
      'an unexpected plugin failure is recorded once, as non-fatal',
      () async {
        final backend = await run(StateError('plugin broke'));
        expect(backend.records, hasLength(1));
        expect(backend.records.single.fatal, isFalse);
        expect(backend.records.single.reason, 'push_registration');
      },
    );

    test('expected failures are not recorded', () async {
      final backend = await run(TimeoutException('slow'));
      expect(backend.records, isEmpty);
    });

    test('nothing is recorded without consent', () async {
      final backend = await run(StateError('plugin broke'), consent: false);
      expect(backend.records, isEmpty);
    });
  });
}
