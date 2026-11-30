import 'package:balkavach_app/features/authentication/data/auth_repository.dart';
import 'package:balkavach_app/features/authentication/presentation/session_controller.dart';
import 'package:balkavach_app/features/settings/presentation/parent_settings_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _delete = '/api/v1/auth/account';
const _me = '/api/v1/auth/me';
const _logout = '/api/v1/auth/logout';
const _settingsPath = '/api/v1/settings/families/${Fx.familyId}';

const _done =
    'Your account has been permanently deleted and you have been signed out.';
const _donePending =
    'Your account has been deleted and you have been signed out. A few stored '
    'photos are still being removed; this finishes automatically.';

Future<Harness> _pump(WidgetTester tester) async {
  final h = await Harness.create(
    session: Fx.parentSession(),
    prefs: onboardedPrefs,
  );
  h.backend
    ..reply('GET', '/api/v1/settings/me', Fx.userSettings())
    ..reply('GET', _settingsPath, {
      'family_id': Fx.familyId,
      'default_language': 'en',
      'mission_settings': {'timezone': 'Asia/Kolkata'},
      'reward_settings': <String, Object?>{},
      'video_settings': {'enabled': true, 'default_daily_limit_seconds': 0},
      'updated_at': null,
    })
    ..reply('GET', '$_settingsPath/consents', <Object?>[])
    ..reply('POST', '/api/v1/auth/refresh', {
      'error': {'code': 'invalid_refresh_token', 'message': 'Invalid'},
    }, status: 401);
  await pumpScreen(
    tester,
    const ParentSettingsScreen(),
    overrides: h.overrides,
  );
  return h;
}

ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(ParentSettingsScreen)),
);

Future<void> _openDialogAndSubmit(WidgetTester tester) async {
  final entry = find.byKey(const Key('settings.deleteAccount'));
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const Key('settings.deletePassword')),
    'correct-password',
  );
  await tester.tap(find.byKey(const Key('settings.deleteConfirm')));
  await tester.pumpAndSettle();
}

Future<void> _expectSignedOutAfterDeletion(
  WidgetTester tester,
  Harness h,
) async {
  final container = _container(tester);
  expect(container.read(sessionControllerProvider).value, isNull);
  expect(await h.storage.read(), isNull, reason: 'credentials cleared');
  expect(
    container.read(sessionEndedProvider),
    isFalse,
    reason: 'no misleading "session ended" notice after a deletion',
  );
  expect(
    h.backend.requestsTo('POST', _logout),
    isEmpty,
    reason: 'the server already revoked every session',
  );
  expect(find.byType(AlertDialog), findsNothing);
}

void main() {
  testWidgets('deleted with cleanup finished: signs out and says so', (
    tester,
  ) async {
    final h = await _pump(tester);
    h.backend.on('DELETE', _delete, (_) => const FakeReply(204));

    await _openDialogAndSubmit(tester);

    expect(h.backend.requestsTo('DELETE', _delete).single.data, {
      'password': 'correct-password',
    });
    await _expectSignedOutAfterDeletion(tester, h);
    expect(find.text(_done), findsOneWidget);
  });

  testWidgets(
    'deleted with storage cleanup pending (503 deletion_incomplete) is not '
    'shown as a failure',
    (tester) async {
      final h = await _pump(tester);
      h.backend.on(
        'DELETE',
        _delete,
        (_) => FakeReply.error(
          503,
          'deletion_incomplete',
          'Account data was removed, but some stored photos could not be '
              'deleted yet. Cleanup will retry.',
        ),
      );

      await _openDialogAndSubmit(tester);

      await _expectSignedOutAfterDeletion(tester, h);
      expect(find.text(_donePending), findsOneWidget);
      expect(find.textContaining('Cleanup will retry'), findsNothing);
    },
  );

  testWidgets('refused before anything was deleted: stays signed in', (
    tester,
  ) async {
    final h = await _pump(tester);
    h.backend.on(
      'DELETE',
      _delete,
      (_) => FakeReply.error(403, 'http_error', 'Password verification failed'),
    );

    await _openDialogAndSubmit(tester);

    final container = _container(tester);
    expect(container.read(sessionControllerProvider).value, isNotNull);
    expect(await h.storage.read(), isNotNull);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Password verification failed'), findsOneWidget);
    expect(find.text(_done), findsNothing);
  });

  testWidgets('a server error before the deletion commits keeps the account', (
    tester,
  ) async {
    final h = await _pump(tester);
    h.backend.on(
      'DELETE',
      _delete,
      (_) => FakeReply.error(500, 'internal_error', 'Internal server error'),
    );

    await _openDialogAndSubmit(tester);

    expect(_container(tester).read(sessionControllerProvider).value, isNotNull);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byKey(const Key('settings.deleteConfirm')), findsOneWidget);
  });

  group('connection lost after sending', () {
    Future<Harness> lose(WidgetTester tester) async {
      final h = await _pump(tester);
      h.backend.on(
        'DELETE',
        _delete,
        (_) => const FakeReply.fail(DioExceptionType.connectionError),
      );
      await _openDialogAndSubmit(tester);
      expect(
        find.byKey(const Key('settings.deleteUnconfirmed')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('settings.deleteConfirm')), findsNothing);
      expect(
        find.byKey(const Key('settings.deleteCheckStatus')),
        findsOneWidget,
      );
      return h;
    }

    testWidgets('check status finds the session revoked: signed out', (
      tester,
    ) async {
      final h = await lose(tester);
      h.backend.on(
        'GET',
        _me,
        (_) => FakeReply.error(401, 'http_error', 'Session revoked'),
      );

      await tester.tap(find.byKey(const Key('settings.deleteCheckStatus')));
      await tester.pumpAndSettle();

      expect(
        h.backend.requestsTo('DELETE', _delete),
        hasLength(1),
        reason: 'the deletion is never re-sent blindly',
      );
      await _expectSignedOutAfterDeletion(tester, h);
      expect(find.text(_done), findsOneWidget);
    });

    testWidgets('check status finds the account active: nothing deleted', (
      tester,
    ) async {
      final h = await lose(tester);

      await tester.tap(find.byKey(const Key('settings.deleteCheckStatus')));
      await tester.pumpAndSettle();

      expect(h.backend.requestsTo('DELETE', _delete), hasLength(1));
      expect(
        _container(tester).read(sessionControllerProvider).value,
        isNotNull,
      );
      expect(
        find.text('Your account is still active. Nothing was deleted.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('settings.deleteConfirm')), findsOneWidget);
    });

    testWidgets('check status while still offline keeps the unknown state', (
      tester,
    ) async {
      final h = await lose(tester);
      h.backend.on(
        'GET',
        _me,
        (_) => const FakeReply.fail(DioExceptionType.connectionError),
      );

      await tester.tap(find.byKey(const Key('settings.deleteCheckStatus')));
      await tester.pumpAndSettle();

      expect(h.backend.requestsTo('DELETE', _delete), hasLength(1));
      expect(
        _container(tester).read(sessionControllerProvider).value,
        isNotNull,
      );
      expect(
        find.byKey(const Key('settings.deleteUnconfirmed')),
        findsOneWidget,
      );
    });
  });

  testWidgets('a double tap sends one deletion request', (tester) async {
    final h = await _pump(tester);
    h.backend.on('DELETE', _delete, (_) => const FakeReply(204));
    final entry = find.byKey(const Key('settings.deleteAccount'));
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('settings.deletePassword')),
      'correct-password',
    );
    final confirm = find.byKey(const Key('settings.deleteConfirm'));
    await tester.tap(confirm);
    await tester.tap(confirm, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(h.backend.requestsTo('DELETE', _delete), hasLength(1));
    await _expectSignedOutAfterDeletion(tester, h);
  });

  group('AuthRepository', () {
    test('maps the three server answers to outcomes', () async {
      final h = await Harness.create(session: Fx.parentSession());
      final repo = h.container().read(authRepositoryProvider);

      h.backend.on('DELETE', _delete, (_) => const FakeReply(204));
      expect(await repo.deleteAccount('pw'), AccountDeletionOutcome.completed);

      h.backend.on(
        'DELETE',
        _delete,
        (_) => FakeReply.error(503, 'deletion_incomplete', 'pending'),
      );
      expect(
        await repo.deleteAccount('pw'),
        AccountDeletionOutcome.cleanupPending,
      );

      h.backend.on(
        'DELETE',
        _delete,
        (_) => FakeReply.error(503, 'storage_unavailable', 'down'),
      );
      expect(() => repo.deleteAccount('pw'), throwsA(isA<Exception>()));
    });

    test('sessionRevoked never re-sends the deletion', () async {
      final h = await Harness.create(session: Fx.parentSession());
      final repo = h.container().read(authRepositoryProvider);

      expect(
        await repo.sessionRevoked(accessToken: 'parent.jwt.token'),
        isFalse,
      );
      h.backend.on(
        'GET',
        _me,
        (_) => const FakeReply.fail(DioExceptionType.connectionTimeout),
      );
      expect(
        await repo.sessionRevoked(accessToken: 'parent.jwt.token'),
        isNull,
      );
      expect(h.backend.requestsTo('DELETE', _delete), isEmpty);
    });
  });
}
