// Guards the parental-consent and marketing copy against claims the product
// cannot honour: child sessions play YouTube's embedded player, which may show
// ads and lets YouTube/Google process data. BALKAVACH itself ships no ad or
// analytics SDK (checked against pubspec.lock when this test was written).
import 'dart:convert';
import 'dart:io';

import 'package:balkavach_app/features/onboarding/presentation/consent_screen.dart';
import 'package:balkavach_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/harness.dart';

const _locales = ['en', 'hi', 'gu'];

/// Claims that were removed and must not come back, in any language.
const _forbidden = [
  'ad-free',
  'ad free',
  'zero advertisements',
  'no commercial trackers',
  'shows no ads',
  'विज्ञापन-मुक्त', // hi: "ad-free"
  'कोई विज्ञापन नहीं', // hi: "no ads"
  'ट्रैकर', // hi: "tracker"
  'જાહેરાત-મુક્ત', // gu: "ad-free"
  'કોઈ જાહેરાત નહીં', // gu: "no ads"
  'જાહેરાત બતાવતું નથી', // gu: "shows no ads"
  'ટ્રેકર', // gu: "tracker"
];

Map<String, Object?> _arb(String locale) =>
    jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
        as Map<String, Object?>;

void main() {
  for (final locale in _locales) {
    test('$locale: no user-facing string makes a removed ad/tracker claim', () {
      final offending = <String>[];
      _arb(locale).forEach((key, value) {
        if (key.startsWith('@') || value is! String) return;
        final lower = value.toLowerCase();
        for (final phrase in _forbidden) {
          if (lower.contains(phrase)) offending.add('$key: "$phrase"');
        }
      });
      expect(offending, isEmpty);
    });

    test('$locale: consent discloses YouTube ads, Google processing and the '
        'Privacy Policy without claiming BALKAVACH controls YouTube', () {
      final l10n = lookupAppLocalizations(Locale(locale));
      final body = l10n.consentAdsBody;
      expect(body, contains('BALKAVACH'));
      expect(body, contains('YouTube'));
      expect(body, contains('Google'));
      expect(l10n.consentAdsTitle, contains('YouTube'));
      // Every surface that mentions ads keeps the YouTube caveat.
      expect(l10n.safetyPointNoAds, contains('YouTube'));
      expect(l10n.videoFeedAdsNotice, contains('YouTube'));
    });
  }

  test('en consent wording is the version prepared for legal review', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(l10n.consentAdsTitle, 'About Ads & YouTube');
    expect(
      l10n.consentAdsBody,
      "BALKAVACH does not add its own ads or third-party advertising "
      "services. Educational videos play in YouTube's embedded player, which "
      "may show ads, and YouTube and Google may process data under their own "
      "terms and policies. Our Privacy Policy explains how BALKAVACH handles "
      "your family's data.",
    );
    expect(l10n.welcomeFooter, isNot(contains('Ad-Free')));
  });

  test('share messages are equivalent in all languages (no ad claim)', () {
    for (final locale in _locales) {
      final l10n = lookupAppLocalizations(Locale(locale));
      final share = l10n.rewardsShareText('Aarav', 10, 3, 2).toLowerCase();
      final badge = l10n.rewardsShareBadgeText('Helper').toLowerCase();
      for (final phrase in _forbidden) {
        expect(share, isNot(contains(phrase)), reason: '$locale share');
        expect(badge, isNot(contains(phrase)), reason: '$locale badge');
      }
    }
  });

  for (final locale in _locales) {
    testWidgets('$locale: the consent screen shows the disclosure, not a '
        '"blocked ads" symbol', (tester) async {
      final h = await Harness.create();
      await pumpScreen(
        tester,
        const ConsentScreen(),
        overrides: h.overrides,
        locale: Locale(locale),
      );
      final l10n = lookupAppLocalizations(Locale(locale));
      expect(find.text(l10n.consentAdsTitle), findsOneWidget);
      expect(find.text(l10n.consentAdsBody), findsOneWidget);
      expect(find.byIcon(Icons.block_rounded), findsNothing);
    });
  }
}
