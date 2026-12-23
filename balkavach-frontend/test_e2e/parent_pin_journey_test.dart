// Parent PIN journey: the real app widgets, router, providers and Dio client
// against a real running backend. Nothing is mocked except the phone's secure
// storage and preferences, which do not exist in a desktop test process.
//
// Not part of `flutter test` (it is outside test/). Run it against a disposable
// backend whose SMTP server stores each message as an .eml file:
//
//   flutter test test_e2e/parent_pin_journey_test.dart \
//     --dart-define=E2E_API=http://127.0.0.1:8099 \
//     --dart-define=E2E_MAIL_DIR=C:/path/to/mail
import 'dart:convert';
import 'dart:io';

import 'package:balkavach_app/app.dart';
import 'package:balkavach_app/core/config/app_config.dart';
import 'package:balkavach_app/core/storage/app_preferences.dart';
import 'package:balkavach_app/features/authentication/data/session_storage.dart';
import 'package:balkavach_app/features/authentication/presentation/session_controller.dart';
import 'package:balkavach_app/features/guide/data/guide_store.dart';
import 'package:balkavach_app/shared/widgets/parent_pin_setup.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/helpers/harness.dart' show onboardedPrefs;

const _api = String.fromEnvironment('E2E_API');
const _mailDir = String.fromEnvironment('E2E_MAIL_DIR');
const _password = 'a-long-integration-password';

Future<void> _until(
  WidgetTester tester,
  bool Function() done,
  String what,
) async {
  final end = DateTime.now().add(const Duration(seconds: 15));
  while (!done()) {
    if (DateTime.now().isAfter(end)) {
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .nonNulls
          .take(40)
          .join(' | ');
      fail('timed out waiting for $what. On screen: $texts');
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _see(WidgetTester tester, Finder finder) => _until(
  tester,
  () => finder.evaluate().isNotEmpty,
  finder.describeMatch(Plurality.one),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _see(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.tap(finder.first);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _pin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await _tap(tester, find.byKey(Key('pin.digit.$digit')));
  }
}

/// Newest stored message to [address] containing [marker], after [seen] others.
Future<String> _mail(
  WidgetTester tester,
  String address,
  String marker, {
  int seen = 0,
}) async {
  List<String> matching() => [
    for (final f
        in Directory(_mailDir).listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      if (f.path.endsWith('.eml')) f.readAsStringSync(),
  ].where((m) => m.contains(address) && m.contains(marker)).toList();
  await _until(tester, () => matching().length > seen, 'mail "$marker"');
  // Undo quoted-printable soft breaks so links are whole again.
  return matching().last.replaceAll('=\r\n', '').replaceAll('=3D', '=');
}

/// What Android's engine sends when a link opens the app.
Future<void> _openLink(WidgetTester tester, String link) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': link, 'state': null}),
    ),
    (_) {},
  );
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // real network, not the test stub

  testWidgets(
    'register, set PIN, sign out, PIN sign-in, parent mode, forgot, reset',
    (tester) async {
      tester.view
        ..physicalSize = const Size(393, 852)
        ..devicePixelRatio = 1;
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues(onboardedPrefs);
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final storage = InMemorySessionStorage();
      late ProviderContainer container;

      Future<void> launch() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              appConfigProvider.overrideWithValue(
                const AppConfig(apiBaseUrl: _api),
              ),
              appPreferencesProvider.overrideWithValue(prefs),
              sessionStorageProvider.overrideWithValue(storage),
              guideAutoOfferProvider.overrideWithValue(false),
            ],
            retry: (_, _) => null,
            child: const BalKavachApp(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));
        container = ProviderScope.containerOf(
          tester.element(find.byType(BalKavachApp)),
        );
      }

      void step(String name) => stdout.writeln('E2E OK  $name');
      final email = 'app-${DateTime.now().microsecondsSinceEpoch}@example.com';
      final settings = find.byKey(const Key('parent.settings'));
      final dialog = find.byType(ParentPinSetupDialog);
      final gateError = find.byKey(const Key('parentGate.error'));

      // Registration with the emailed code.
      await launch();
      await _tap(tester, find.byKey(const Key('role.parent')));
      await _tap(tester, find.text('Create account'));
      await tester.enterText(find.byKey(const Key('auth.name')), 'App Parent');
      await tester.enterText(find.byKey(const Key('auth.email')), email);
      await tester.enterText(find.byKey(const Key('auth.password')), _password);
      await _tap(tester, find.byKey(const Key('auth.submit')));
      final welcome = await _mail(tester, email, 'verification code is');
      final code = RegExp(r'code is (\d{6})').firstMatch(welcome)!.group(1)!;
      await _see(tester, find.byKey(const Key('verify.otp')));
      await tester.enterText(find.byKey(const Key('verify.otp')), code);
      await _tap(tester, find.byKey(const Key('verify.submit')));
      step('registered with the emailed code');

      // First PIN: a mismatch is refused, then a matching pair is saved.
      await _see(tester, dialog);
      await _pin(tester, '482913');
      await _see(tester, find.text('Confirm Parent PIN'));
      await _pin(tester, '482914');
      await _see(tester, find.text('PINs do not match. Try again.'));
      step('mismatched PIN refused');
      await _pin(tester, '482913');
      await _pin(tester, '482913');
      await _until(tester, () => dialog.evaluate().isEmpty, 'PIN saved');
      step('PIN created');

      // Creating a family must not ask for a second "first" PIN.
      await _see(tester, find.byKey(const Key('family.name')));
      await tester.enterText(find.byKey(const Key('family.name')), 'E2E');
      await _tap(tester, find.byKey(const Key('family.create')));
      await _until(
        tester,
        () => find.byKey(const Key('family.name')).evaluate().isEmpty,
        'family created',
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(dialog, findsNothing, reason: 'asked for a PIN that exists');
      step('family created, no second PIN prompt');

      // Sign out, then sign in: wrong PIN, right PIN.
      Future<void> signOut() async {
        await _tap(tester, find.byKey(const Key('parent.signOut')));
        await _see(tester, find.byKey(const Key('role.parent')));
        await _tap(tester, find.byKey(const Key('role.parent')));
        await _see(tester, find.byKey(const Key('auth.email')));
        await tester.enterText(find.byKey(const Key('auth.email')), email);
      }

      Future<void> pinSignIn(String pin) async {
        await _tap(tester, find.text('PIN'));
        await _tap(tester, find.byKey(const Key('pin.clear')));
        await _pin(tester, pin);
        await _tap(tester, find.byKey(const Key('auth.submit')));
      }

      await signOut();
      await pinSignIn('111222');
      await _see(tester, find.byKey(const Key('auth.error')));
      step(
        'wrong PIN: "'
        '${tester.widget<Text>(find.byKey(const Key('auth.error'))).data}"',
      );
      await pinSignIn('482913');
      await _see(tester, settings);
      expect(dialog, findsNothing);
      step('signed in with the PIN');
      await signOut();
      await tester.enterText(find.byKey(const Key('auth.password')), _password);
      await _tap(tester, find.byKey(const Key('auth.submit')));
      await _see(tester, settings);
      step('signed in with the password');

      // A child to hand the phone to (made through the API, not the UI).
      final token = (await storage.read())!.accessToken;
      final http = Dio(
        BaseOptions(
          baseUrl: '$_api/api/v1',
          headers: {'Authorization': 'Bearer $token'},
        ),
      );
      final family =
          (await http.get<List<dynamic>>('/families')).data!.single as Map;
      final config = (await http.get<Map<String, dynamic>>(
        '/app-config',
      )).data!;
      await http.post<void>(
        '/settings/families/${family['id']}/consents',
        data: {
          'consent_type': 'parent_guardian_terms',
          'document_version':
              (config['consent_versions'] as Map)['parent_guardian_terms'],
          'accepted': true,
        },
      );
      final child = (await http.post<Map<String, dynamic>>(
        '/families/${family['id']}/children',
        data: {
          'display_name': 'Aarav',
          'username': 'kid${DateTime.now().microsecondsSinceEpoch}',
          'password': '$_password-kid',
          'date_of_birth': '${DateTime.now().year - 8}-01-01',
          'preferred_language': 'en',
        },
      )).data!;

      Future<void> childMode() async {
        await container
            .read(sessionControllerProvider.notifier)
            .startChildMode(child['id'] as String);
        await _see(tester, find.byKey(const Key('parentGate')));
      }

      Future<void> openGate() async {
        await _tap(tester, find.byKey(const Key('parentGate')));
        await _see(tester, find.byKey(const Key('parentGate.pinPad')));
      }

      Future<void> gatePin(String pin) async {
        await _tap(tester, find.byKey(const Key('pin.clear')));
        await _pin(tester, pin);
        await _tap(tester, find.byKey(const Key('parentGate.submit')));
      }

      await childMode();
      await openGate();
      await gatePin('111222');
      await _see(tester, gateError);
      expect((await storage.read())!.isChild, isTrue);
      step('gate, wrong PIN: "${tester.widget<Text>(gateError).data}"');
      await _tap(tester, find.byKey(const Key('parentGate.back')));
      await _see(tester, find.byKey(const Key('parentGate')));
      await launch(); // app restart
      await _see(tester, find.byKey(const Key('parentGate')));
      expect((await storage.read())!.isChild, isTrue);
      step('back and app restart both stay in child mode');
      await openGate();
      await gatePin('482913');
      await _see(tester, settings);
      expect((await storage.read())!.isParent, isTrue);
      step('parent mode by PIN');
      await launch();
      await _see(tester, settings);
      step('parent session restored after restart');
      await childMode();
      await openGate();
      await _tap(tester, find.text('Password'));
      await tester.enterText(
        find.byKey(const Key('parentGate.password')),
        _password,
      );
      await _tap(tester, find.byKey(const Key('parentGate.submit')));
      await _see(tester, settings);
      step('parent mode by password');

      // Forgot PIN: real email, its link opens the reset screen, new PIN set.
      await childMode();
      await openGate();
      await _tap(tester, find.byKey(const Key('parentGate.forgotPin')));
      final recovery = await _mail(tester, email, 'reset your BalKavach');
      final link = RegExp(r'https://\S+').firstMatch(recovery)!.group(0)!;
      await _openLink(tester, link);
      await _see(tester, find.text('Create new Parent PIN'));
      step('recovery link opened the reset screen');
      await _pin(tester, '306719');
      await _see(tester, find.text('Confirm new Parent PIN'));
      await _pin(tester, '306719');
      await _see(tester, find.text('Parent PIN reset successfully.'));
      await _tap(tester, find.text('Continue to sign in'));
      await _see(tester, find.byKey(const Key('parentGate')));
      step('PIN reset; phone is still in child mode');
      await openGate();
      await gatePin('482913');
      await _see(tester, gateError);
      step('old PIN refused');
      await gatePin('306719');
      await _see(tester, settings);
      step('new PIN enters parent mode');
      await signOut();
      await pinSignIn('306719');
      await _see(tester, settings);
      step('new PIN signs in');

      // A used link explains itself.
      await _openLink(tester, link);
      await _see(tester, find.byKey(const Key('parentPinReset.error')));
      step(
        'used link: "'
        '${tester.widget<Text>(find.byKey(const Key('parentPinReset.error'))).data}"',
      );
      expect(jsonEncode(prefs.toString()).contains('306719'), isFalse);
    },
    skip: _api.isEmpty || _mailDir.isEmpty,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
