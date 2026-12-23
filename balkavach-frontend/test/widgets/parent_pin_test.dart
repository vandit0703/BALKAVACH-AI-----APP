import 'dart:async';

import 'package:balkavach_app/core/errors/api_exception.dart';
import 'package:balkavach_app/core/theme/app_theme.dart';
import 'package:balkavach_app/features/authentication/presentation/parent_pin_reset_screen.dart';
import 'package:balkavach_app/l10n/app_localizations.dart';
import 'package:balkavach_app/shared/widgets/parent_pin_setup.dart';
import 'package:balkavach_app/shared/widgets/shuffled_pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('en'),
}) => tester.pumpWidget(
  MaterialApp(
    theme: buildAppTheme(),
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Center(child: child)),
  ),
);

Future<void> _openSetup(
  WidgetTester tester,
  Future<void> Function(String pin) onSubmit, {
  Locale locale = const Locale('en'),
}) async {
  await _pump(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ParentPinSetupDialog(onSubmit: onSubmit),
        ),
        child: const Text('open'),
      ),
    ),
    locale: locale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    final key = find.byKey(Key('pin.digit.$digit'));
    await tester.ensureVisible(key);
    await tester.tap(key);
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('a parent can create and confirm a PIN without clearing it', (
    tester,
  ) async {
    final saved = <String>[];
    await _openSetup(tester, (pin) async => saved.add(pin));

    await _enter(tester, '135790');
    expect(find.text('Confirm Parent PIN'), findsOneWidget);
    expect(saved, isEmpty);

    await _enter(tester, '135790');
    expect(saved, ['135790']);
    expect(find.byType(ParentPinSetupDialog), findsNothing);
  });

  testWidgets('a mismatch returns to the create step with an empty keypad', (
    tester,
  ) async {
    final saved = <String>[];
    await _openSetup(tester, (pin) async => saved.add(pin));

    await _enter(tester, '135790');
    await _enter(tester, '135791');
    expect(find.text('PINs do not match. Try again.'), findsOneWidget);
    expect(find.text('Create Parent PIN'), findsOneWidget);
    expect(saved, isEmpty);

    await _enter(tester, '246802');
    await _enter(tester, '246802');
    expect(saved, ['246802']);
  });

  testWidgets('a failed save shows the localized error, not the server text', (
    tester,
  ) async {
    await _openSetup(
      tester,
      (_) async => throw const NetworkException(),
      locale: const Locale('hi'),
    );
    await _enter(tester, '135790');
    await _enter(tester, '135790');

    final l10n = lookupAppLocalizations(const Locale('hi'));
    expect(find.text(l10n.errorNetwork), findsOneWidget);
    expect(find.text('Network unavailable'), findsNothing);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('PIN setup is shown in ${locale.languageCode}', (tester) async {
      await _openSetup(tester, (_) async {}, locale: locale);
      final english = find.textContaining(RegExp('[A-Za-z]{3}'));
      final dialogText = find.descendant(
        of: find.byType(ParentPinSetupDialog),
        matching: english,
      );
      expect(
        dialogText,
        locale.languageCode == 'en' ? findsWidgets : findsNothing,
      );
      await _enter(tester, '135790');
      expect(
        dialogText,
        locale.languageCode == 'en' ? findsWidgets : findsNothing,
      );
    });
  }

  testWidgets('every keypad button has a screen-reader label', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, ShuffledPinPad(onCompleted: (_) {}));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(find.bySemanticsLabel('Backspace'), findsOneWidget);
    expect(find.bySemanticsLabel('Clear PIN'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a reset link without a token explains itself in Gujarati', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProviderScope(child: ParentPinResetScreen(token: null)),
      locale: const Locale('gu'),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('gu'));
    expect(find.text(l10n.parentPinResetTitle), findsOneWidget);
    expect(find.text(l10n.parentPinResetInvalid), findsOneWidget);
    expect(find.textContaining(RegExp('[A-Za-z]{3}')), findsNothing);
  });

  testWidgets('keys are off while saving, and a save that failed offline can '
      'be retried', (tester) async {
    final first = Completer<void>();
    var calls = 0;
    await _openSetup(tester, (_) => ++calls == 1 ? first.future : _done());
    await _enter(tester, '482913');
    await _enter(tester, '482913');
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('pin.digit.1')))
          .onPressed,
      isNull,
    );
    first.completeError(const NetworkException());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('parentPinSetup.error')), findsOneWidget);

    await _enter(tester, '482913');
    await _enter(tester, '482913');
    expect(calls, 2);
    expect(find.byType(ParentPinSetupDialog), findsNothing);
  });
}

Future<void> _done() async {}
