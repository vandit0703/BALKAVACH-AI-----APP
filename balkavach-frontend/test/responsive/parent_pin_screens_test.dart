import 'package:balkavach_app/features/authentication/presentation/parent_auth_screen.dart';
import 'package:balkavach_app/features/authentication/presentation/parent_mode_screen.dart';
import 'package:balkavach_app/features/authentication/presentation/parent_pin_reset_screen.dart';
import 'package:balkavach_app/l10n/app_localizations.dart';
import 'package:balkavach_app/shared/widgets/parent_pin_setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

/// Every screen with the Parent PIN keypad, on small and large windows, with
/// large text and in every language: nothing overflows, every key can be
/// reached, and every control is big enough and labelled for TalkBack.
void main() {
  final screens = <String, (Widget, bool child)>{
    'setup dialog': (ParentPinSetupDialog(onSubmit: (_) async {}), false),
    'PIN sign-in': (const ParentAuthScreen(), false),
    'parent gate': (const ParentModeScreen(), true),
    'reset': (const ParentPinResetScreen(token: 'bvkpin_test'), false),
  };
  const windows = [
    (Size(320, 568), 1.0),
    (Size(320, 568), 2.0),
    (Size(393, 852), 1.3),
    (Size(852, 393), 1.0), // landscape phone
    (Size(800, 1280), 1.0), // tablet
  ];

  for (final MapEntry(key: name, value: (screen, child)) in screens.entries) {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final (size, scale) in windows) {
        testWidgets('$name ${locale.languageCode} '
            '${size.width.toInt()}x${size.height.toInt()} @ ${scale}x', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          final h = await Harness.create(
            session: child ? Fx.childSession() : null,
            prefs: onboardedPrefs,
          );
          h.backend.reply(
            'POST',
            '/api/v1/auth/parent-pin/reset/validate',
            null,
            status: 204,
          );
          await pumpScreen(
            tester,
            screen,
            overrides: h.overrides,
            size: size,
            textScale: scale,
            locale: locale,
          );
          if (name == 'PIN sign-in') {
            final tab = find.text(
              lookupAppLocalizations(locale).parentPinLabel,
            );
            await tester.ensureVisible(tab);
            await tester.pumpAndSettle();
            await tester.tap(tab);
            await tester.pumpAndSettle();
          }
          for (final key in [
            for (var d = 0; d < 10; d++) 'pin.digit.$d',
            'pin.backspace',
            'pin.clear',
          ]) {
            final button = find.byKey(Key(key));
            await tester.ensureVisible(button);
            await tester.pumpAndSettle();
            expect(button.hitTestable(), findsOneWidget, reason: key);
            // Measured, not androidTapTargetGuideline: that reports the visible
            // sliver of a key that is half scrolled under the app bar.
            final box = tester.getSize(button);
            expect(box.shortestSide, greaterThanOrEqualTo(48), reason: key);
          }
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          expect(tester.takeException(), isNull);
          handle.dispose();
        });
      }
    }
  }
}
