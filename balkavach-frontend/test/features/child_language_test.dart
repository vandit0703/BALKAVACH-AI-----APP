import 'package:balkavach_app/core/network/api_client.dart';
import 'package:balkavach_app/features/authentication/presentation/session_controller.dart';
import 'package:balkavach_app/features/child_profile/presentation/child_home_profile_screen.dart';
import 'package:balkavach_app/features/onboarding/presentation/onboarding_controller.dart';
import 'package:balkavach_app/features/quizzes/data/quiz_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _sessionPath = '/api/v1/auth/children/${Fx.childId}/session';
const _settingsPath = '/api/v1/settings/me';
const _titles = {'en': 'Fruit quiz', 'hi': 'फल प्रश्नोत्तरी', 'gu': 'ફળ ક્વિઝ'};

Map<String, Object?> _quiz(String language) => {
  'id': 'quiz-$language',
  'title': _titles[language],
  'question_count': 10,
  'pass_percent': 60,
};

/// A backend that remembers the child's saved language and, like the real one,
/// lists quizzes in that language whatever the request headers say.
class _Server {
  _Server(this.h, this.saved) {
    h.backend
      ..on(
        'GET',
        '/api/v1/auth/me',
        (_) => FakeReply(200, Fx.childSession(language: saved).user.toJson()),
      )
      ..on(
        'GET',
        _settingsPath,
        (_) => FakeReply(200, Fx.userSettings(language: saved)),
      )
      ..on('PATCH', _settingsPath, (options) {
        saved = (options.data as Map)['language_code'] as String;
        return FakeReply(200, Fx.userSettings(language: saved));
      })
      ..on('GET', '/api/v1/quizzes', (_) => FakeReply(200, [_quiz(saved)]));
  }

  final Harness h;
  String saved;
}

Future<Harness> _device({required String device, String? child}) =>
    Harness.create(
      session: child == null
          ? Fx.parentSession()
          : Fx.childSession(language: child),
      prefs: {...onboardedPrefs, 'app.language_code': device},
    );

String _language(ProviderContainer c) => c.read(appLocaleProvider).languageCode;

void main() {
  test('child mode uses the language saved for that child, and leaving it '
      "brings the parent's back", () async {
    final h = await _device(device: 'en');
    h.backend
      ..reply('POST', _sessionPath, Fx.childToken(language: 'hi'))
      ..reply('POST', '/api/v1/auth/parent-mode/enter', Fx.token());
    final c = h.container();
    await c.read(sessionControllerProvider.future);
    expect(_language(c), 'en');

    final session = c.read(sessionControllerProvider.notifier);
    await session.startChildMode(Fx.childId);
    expect(_language(c), 'hi');
    expect(h.prefs.languageCode, 'en', reason: "the parent's choice is kept");

    await session.enterParentMode(email: 'priya@example.com', password: 'pw');
    expect(_language(c), 'en');
  });

  test('two children on one phone each get their own language', () async {
    final h = await _device(device: 'en');
    h.backend
      ..reply('POST', _sessionPath, Fx.childToken(language: 'hi'))
      ..reply('POST', '/api/v1/auth/parent-mode/enter', Fx.token())
      ..reply(
        'POST',
        '/api/v1/auth/children/sibling/session',
        Fx.childToken(language: 'gu'),
      );
    final c = h.container();
    await c.read(sessionControllerProvider.future);
    final session = c.read(sessionControllerProvider.notifier);

    await session.startChildMode(Fx.childId);
    expect(_language(c), 'hi');
    await session.enterParentMode(email: 'priya@example.com', password: 'pw');
    await session.startChildMode('sibling');
    expect(_language(c), 'gu');
  });

  test('requests made in child mode ask for the same language', () async {
    final h = await _device(device: 'en', child: 'hi');
    _Server(h, 'hi');
    final c = h.container();
    await c.read(sessionControllerProvider.future);
    await c.read(quizzesProvider.future);
    expect(
      h.backend
          .requestsTo('GET', '/api/v1/quizzes')
          .single
          .headers['X-App-Language'],
      'hi',
    );
  });

  test('the real client also follows the child', () async {
    final h = await _device(device: 'en', child: 'gu');
    _Server(h, 'gu');
    final c = ProviderContainer(
      // All but the last override, which replaces the real client.
      overrides: h.overrides.take(h.overrides.length - 1).toList(),
      retry: (_, _) => null,
    );
    addTearDown(c.dispose);
    c.read(apiDioProvider).httpClientAdapter = h.backend;
    await c.read(sessionControllerProvider.future);
    await c.read(quizzesProvider.future);
    expect(
      h.backend
          .requestsTo('GET', '/api/v1/quizzes')
          .single
          .headers['X-App-Language'],
      'gu',
    );
  });

  test('a language the app does not have falls back to the phone', () async {
    final h = await _device(device: 'gu', child: 'fr');
    h.backend.reply(
      'GET',
      '/api/v1/auth/me',
      Fx.childSession(language: 'fr').user.toJson(),
    );
    final c = h.container();
    await c.read(sessionControllerProvider.future);
    expect(_language(c), 'gu');
  });

  test("a parent changing the app language leaves the child's alone", () async {
    final h = await _device(device: 'en');
    h.backend.reply('POST', _sessionPath, Fx.childToken(language: 'hi'));
    final c = h.container();
    await c.read(sessionControllerProvider.future);
    await c.read(onboardingControllerProvider.notifier).chooseLanguage('gu');
    expect(_language(c), 'gu');

    await c.read(sessionControllerProvider.notifier).startChildMode(Fx.childId);
    expect(_language(c), 'hi');
  });

  group('choosing a language in the child profile', () {
    Future<ProviderContainer> open(WidgetTester tester, Harness h) async {
      // Tall enough that the language card needs no scrolling.
      await pumpScreen(
        tester,
        const Scaffold(body: ChildHomeProfileScreen()),
        overrides: h.overrides,
        size: const Size(500, 3000),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(ChildHomeProfileScreen)),
      );
      c.listen(quizzesProvider, (_, _) {});
      await tester.pumpAndSettle();
      return c;
    }

    List<String> titles(ProviderContainer c) => [
      for (final quiz in c.read(quizzesProvider).requireValue) quiz.title,
    ];

    for (final code in ['hi', 'gu']) {
      testWidgets(
        '$code is saved, reloads the quizzes and survives a restart',
        (tester) async {
          final h = await _device(device: 'en', child: 'en');
          final server = _Server(h, 'en');
          final c = await open(tester, h);
          expect(titles(c), [_titles['en']]);

          await tester.tap(find.byKey(Key('profile.language.$code')));
          await tester.pumpAndSettle();

          expect(server.saved, code);
          expect(_language(c), code);
          expect(titles(c), [_titles[code]]);
          expect(h.prefs.languageCode, 'en', reason: 'the phone is unchanged');

          Future<String?> restart() => tester.runAsync(() async {
            final restarted = h.container();
            await restarted.read(sessionControllerProvider.future);
            return _language(restarted);
          });

          // Without a connection the stored session still says English.
          h.backend.on(
            'GET',
            '/api/v1/auth/me',
            (_) => const FakeReply.fail(DioExceptionType.connectionError),
          );
          expect(await restart(), code);

          // Online, the server's answer wins, also when it changed elsewhere.
          for (final saved in [code, 'en']) {
            h.backend.reply(
              'GET',
              '/api/v1/auth/me',
              Fx.childSession(language: saved).user.toJson(),
            );
            expect(await restart(), saved);
          }
        },
      );
    }

    testWidgets('a change the server refuses is reported and not applied', (
      tester,
    ) async {
      final h = await _device(device: 'en', child: 'en');
      _Server(h, 'en');
      h.backend.on(
        'PATCH',
        _settingsPath,
        (_) => FakeReply.error(500, 'internal_error', 'boom'),
      );
      final c = await open(tester, h);

      await tester.tap(find.byKey(const Key('profile.language.hi')));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(_language(c), 'en');
      expect(titles(c), [_titles['en']]);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('profile.language.en')))
            .selected,
        isTrue,
      );
    });
  });
}
