import 'package:balkavach_app/core/routing/app_routes.dart';
import 'package:balkavach_app/core/theme/app_theme.dart';
import 'package:balkavach_app/features/onboarding/presentation/consent_screen.dart';
import 'package:balkavach_app/features/settings/presentation/parent_settings_screen.dart';
import 'package:balkavach_app/l10n/app_localizations.dart';
import 'package:balkavach_app/shared/platform/link_opener.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

class _Opener implements LinkOpener {
  _Opener({this.succeeds = true});

  final bool succeeds;
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return succeeds;
  }
}

final _privacy = Uri.parse('https://api.balkavach.tech/privacy-policy');
final _terms = Uri.parse('https://api.balkavach.tech/terms');
final _contact = Uri.parse('https://api.balkavach.tech/contact');

/// Pumps [home] under a real router so `context.go`/`push` work; every other
/// route renders a marker with its path.
Future<void> _pumpRouted(
  WidgetTester tester,
  Widget home, {
  required List<Override> overrides,
  Locale locale = const Locale('en'),
}) async {
  setWindow(tester, const Size(393, 852));
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, _) => home),
      for (final path in [
        AppRoutes.role,
        AppRoutes.welcome,
        AppRoutes.parentPandaVoiceConsent,
      ])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text('route:$path')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      retry: (_, _) => null,
      child: MaterialApp.router(
        theme: buildAppTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('onboarding consent screen', () {
    Future<(Harness, _Opener)> pump(
      WidgetTester tester, {
      Locale locale = const Locale('en'),
      bool opens = true,
    }) async {
      // A fresh device: language chosen, nothing acknowledged yet.
      final h = await Harness.create(prefs: {'app.language_code': 'en'});
      final opener = _Opener(succeeds: opens);
      await _pumpRouted(
        tester,
        const ConsentScreen(),
        locale: locale,
        overrides: [
          ...h.overrides,
          linkOpenerProvider.overrideWithValue(opener),
        ],
      );
      return (h, opener);
    }

    testWidgets('checkbox starts unchecked and blocks continuing', (
      tester,
    ) async {
      final (h, _) = await pump(tester);
      final box = tester.widget<CheckboxListTile>(
        find.byKey(const Key('consent.checkbox')),
      );
      expect(box.value, isFalse);

      await _tap(tester, find.byKey(const Key('consent.continue')));
      expect(
        find.text(
          'Please confirm you are the parent or legal guardian to continue.',
        ),
        findsOneWidget,
      );
      expect(find.text('route:${AppRoutes.role}'), findsNothing);
      expect(h.prefs.acknowledgedConsentVersion, isNull);
    });

    testWidgets('explicit tick stores the current version, then continues', (
      tester,
    ) async {
      final (h, _) = await pump(tester);
      await _tap(tester, find.byKey(const Key('consent.checkbox')));
      await _tap(tester, find.byKey(const Key('consent.continue')));
      expect(find.text('route:${AppRoutes.role}'), findsOneWidget);
      expect(h.prefs.acknowledgedConsentVersion, '2026-10-draft');
    });

    testWidgets('Privacy Policy and Terms links open the published pages', (
      tester,
    ) async {
      final (h, opener) = await pump(tester);
      await _tap(tester, find.byKey(const Key('consent.privacyPolicy')));
      await _tap(tester, find.byKey(const Key('consent.terms')));
      expect(opener.opened, [_privacy, _terms]);
      // Reading the documents never ticks the box or records anything.
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const Key('consent.checkbox')))
            .value,
        isFalse,
      );
      expect(h.prefs.acknowledgedConsentVersion, isNull);
    });

    testWidgets('says so when a link cannot be opened', (tester) async {
      await pump(tester, opens: false);
      await _tap(tester, find.byKey(const Key('consent.privacyPolicy')));
      expect(find.text("We couldn't open that link."), findsOneWidget);
    });

    testWidgets('declaration claims no identity or age verification', (
      tester,
    ) async {
      await pump(tester);
      expect(
        find.textContaining('of each child I add to BALKAVACH'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'It does not verify your identity, your age or your relationship',
        ),
        findsOneWidget,
      );
    });

    for (final (code, privacy, terms) in [
      ('gu', 'ગોપનીયતા નીતિ વાંચો', 'સેવાની શરતો વાંચો'),
      ('hi', 'गोपनीयता नीति पढ़ें', 'सेवा की शर्तें पढ़ें'),
    ]) {
      testWidgets('links are labelled and work in $code', (tester) async {
        final (_, opener) = await pump(tester, locale: Locale(code));
        expect(find.text(privacy), findsOneWidget);
        expect(find.text(terms), findsOneWidget);
        expect(
          find.byKey(const Key('consent.selfDeclaration')),
          findsOneWidget,
        );
        await _tap(tester, find.text(privacy));
        await _tap(tester, find.text(terms));
        expect(opener.opened, [_privacy, _terms]);
      });
    }
  });

  group('parent settings legal entries', () {
    Future<_Opener> pump(WidgetTester tester) async {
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
      final opener = _Opener();
      await _pumpRouted(
        tester,
        const ParentSettingsScreen(),
        overrides: [
          ...h.overrides,
          linkOpenerProvider.overrideWithValue(opener),
        ],
      );
      return opener;
    }

    testWidgets('privacy, terms and grievance contact open their pages', (
      tester,
    ) async {
      final opener = await pump(tester);
      for (final key in [
        'settings.privacyPolicy',
        'settings.termsOfService',
        'settings.contactGrievance',
      ]) {
        await _tap(tester, find.byKey(Key(key)));
      }
      expect(opener.opened, [_privacy, _terms, _contact]);
    });

    testWidgets('withdrawal explains both paths and links the microphone', (
      tester,
    ) async {
      await pump(tester);
      await tester.ensureVisible(
        find.byKey(const Key('settings.withdrawConsent')),
      );
      expect(
        find.textContaining('You can withdraw consent at any time.'),
        findsOneWidget,
      );
      await _tap(
        tester,
        find.byKey(const Key('settings.withdrawConsent.microphone')),
      );
      expect(
        find.text('route:${AppRoutes.parentPandaVoiceConsent}'),
        findsOneWidget,
      );
    });

    testWidgets('withdrawal by deletion opens the existing deletion dialog', (
      tester,
    ) async {
      await pump(tester);
      await _tap(
        tester,
        find.byKey(const Key('settings.withdrawConsent.delete')),
      );
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });
}
