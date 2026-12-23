import 'package:balkavach_app/app.dart';
import 'package:balkavach_app/core/routing/app_router.dart';
import 'package:balkavach_app/shared/widgets/parent_pin_setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _status = '/api/v1/auth/parent-pin';
const _login = '/api/v1/auth/login/pin';
const _enter = '/api/v1/auth/parent-mode/enter';
const _reset = '/api/v1/auth/parent-pin/reset';

Future<ProviderContainer> _pumpApp(WidgetTester tester, Harness h) async {
  setWindow(tester, const Size(393, 852));
  await tester.pumpWidget(
    ProviderScope(
      overrides: h.overrides,
      retry: (_, _) => null,
      child: const BalKavachApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(BalKavachApp)));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _pin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await _tap(tester, find.byKey(Key('pin.digit.$digit')));
  }
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  final dialog = find.byType(ParentPinSetupDialog);

  group('PIN setup on the parent home', () {
    Future<Harness> newParent({required bool pinSet}) async {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: onboardedPrefs,
      );
      var isSet = pinSet;
      h.backend
        ..reply('GET', '/api/v1/families', <Object?>[])
        ..reply('POST', '/api/v1/families', Fx.family(), status: 201)
        ..on('GET', _status, (_) => FakeReply(200, {'is_set': isSet}))
        ..on('POST', _status, (_) {
          if (isSet) {
            return FakeReply.error(403, 'current_credential_required', 'x');
          }
          isSet = true;
          return const FakeReply(204);
        });
      return h;
    }

    Future<void> createFamily(WidgetTester tester) async {
      await tester.enterText(find.byKey(const Key('family.name')), 'Sharma');
      await _tap(tester, find.byKey(const Key('family.create')));
    }

    testWidgets('a new parent is asked for a PIN once, not again after '
        'creating the family', (tester) async {
      final h = await newParent(pinSet: false);
      await _pumpApp(tester, h);
      expect(dialog, findsOneWidget);
      await _pin(tester, '482913');
      await _pin(tester, '482913');
      expect(dialog, findsNothing);

      await createFamily(tester);
      expect(dialog, findsNothing);
      expect(h.backend.requestsTo('POST', _status), hasLength(1));
    });

    testWidgets('a PIN that already exists closes the dialog instead of '
        'trapping the parent', (tester) async {
      final h = await newParent(pinSet: true);
      // The status said "none", but the first save had gone through and only
      // its answer was lost.
      h.backend.reply('GET', _status, {'is_set': false});
      await _pumpApp(tester, h);
      expect(dialog, findsOneWidget);
      await _pin(tester, '482913');
      await _pin(tester, '482913');
      expect(dialog, findsNothing);
    });

    testWidgets('an easy PIN is explained and a new one can be chosen', (
      tester,
    ) async {
      final h = await newParent(pinSet: false);
      var calls = 0;
      h.backend.on(
        'POST',
        _status,
        (_) => ++calls == 1
            ? FakeReply.error(422, 'weak_pin', 'server text')
            : const FakeReply(204),
      );
      await _pumpApp(tester, h);
      await _pin(tester, '123456');
      await _pin(tester, '123456');
      expect(_text(tester, 'parentPinSetup.error'), contains('easy to guess'));
      expect(find.text('Create Parent PIN'), findsOneWidget);
      await _pin(tester, '482913');
      await _pin(tester, '482913');
      expect(dialog, findsNothing);
    });
  });

  group('PIN sign-in', () {
    Future<Harness> signIn(WidgetTester tester) async {
      final h = await Harness.create(prefs: onboardedPrefs);
      await _pumpApp(tester, h);
      await _tap(tester, find.byKey(const Key('role.parent')));
      await tester.enterText(
        find.byKey(const Key('auth.email')),
        'priya@example.com',
      );
      await _tap(tester, find.text('PIN'));
      return h;
    }

    testWidgets('a wrong PIN names the PIN and leaves an empty keypad', (
      tester,
    ) async {
      final h = await signIn(tester);
      final sent = <Object?>[];
      h.backend.on('POST', _login, (request) {
        sent.add((request.data as Map)['pin']);
        return FakeReply.error(401, 'invalid_credentials', 'x');
      });
      await _pin(tester, '111222');
      await _tap(tester, find.byKey(const Key('auth.submit')));
      expect(_text(tester, 'auth.error'), 'Email or PIN is incorrect.');
      await _pin(tester, '482913');
      await _tap(tester, find.byKey(const Key('auth.submit')));
      expect(sent, ['111222', '482913']);
    });

    testWidgets('a removed digit means there is no PIN to submit', (
      tester,
    ) async {
      final h = await signIn(tester);
      await _pin(tester, '482913');
      await _tap(tester, find.byKey(const Key('pin.backspace')));
      await _tap(tester, find.byKey(const Key('auth.submit')));
      expect(h.backend.requestsTo('POST', _login), isEmpty);
      expect(_text(tester, 'auth.error'), 'Enter a six-digit PIN');
    });

    testWidgets('a lockout says how long to wait', (tester) async {
      final h = await signIn(tester);
      h.backend.on(
        'POST',
        _login,
        (_) => FakeReply.error(423, 'parent_login_locked', 'x'),
      );
      await _pin(tester, '111222');
      await _tap(tester, find.byKey(const Key('auth.submit')));
      expect(_text(tester, 'auth.error'), contains('15 minutes'));
    });

    testWidgets('a rate limit asks to wait, not "something went wrong"', (
      tester,
    ) async {
      final h = await signIn(tester);
      h.backend.on(
        'POST',
        _login,
        (_) => FakeReply.error(429, 'http_error', 'x'),
      );
      await _pin(tester, '111222');
      await _tap(tester, find.byKey(const Key('auth.submit')));
      expect(_text(tester, 'auth.error'), contains('Too many attempts'));
    });
  });

  testWidgets('a wrong PIN at the parent gate names the PIN and clears it', (
    tester,
  ) async {
    final h = await Harness.create(
      session: Fx.childSession(),
      prefs: onboardedPrefs,
    );
    h.backend
      ..reply('GET', '/api/v1/auth/me', Fx.childSession().user.toJson())
      ..on(
        'POST',
        _enter,
        (_) => FakeReply.error(403, 'parent_authentication_failed', 'x'),
      );
    await _pumpApp(tester, h);
    await _tap(tester, find.byKey(const Key('parentGate')));
    expect(find.textContaining('email and password'), findsNothing);
    await _pin(tester, '111222');
    await _tap(tester, find.byKey(const Key('parentGate.submit')));
    expect(_text(tester, 'parentGate.error'), startsWith('PIN is incorrect.'));
    await _tap(tester, find.byKey(const Key('parentGate.submit')));
    expect(_text(tester, 'parentGate.error'), 'Enter a six-digit PIN');
    expect(h.backend.requestsTo('POST', _enter), hasLength(1));
  });

  testWidgets('after a failed reset the parent can try again', (tester) async {
    final h = await Harness.create(prefs: onboardedPrefs);
    var calls = 0;
    h.backend
      ..reply('POST', '$_reset/validate', null, status: 204)
      ..on(
        'POST',
        _reset,
        (_) => switch (++calls) {
          1 => FakeReply.error(503, 'http_error', 'x'),
          2 => FakeReply.error(422, 'weak_pin', 'x'),
          _ => const FakeReply(204),
        },
      );
    final container = await _pumpApp(tester, h);
    container.read(appRouterProvider).go('/parent-pin/reset?token=bvkpin_t');
    await tester.pumpAndSettle();

    await _pin(tester, '306719');
    await _pin(tester, '306719');
    expect(find.byKey(const Key('parentPinReset.error')), findsOneWidget);
    await _pin(tester, '123456');
    await _pin(tester, '123456');
    expect(_text(tester, 'parentPinReset.error'), contains('easy to guess'));
    await _pin(tester, '306719');
    await _pin(tester, '306719');
    expect(find.text('Parent PIN reset successfully.'), findsOneWidget);
    expect(calls, 3);
  });
}
