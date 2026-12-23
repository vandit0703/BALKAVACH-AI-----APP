// Phase 5 guided tours: per-identity state, welcome-first flow, tours on the
// real Parent Hub and Child shell, App Guide replay, lifecycle and layout.
//
// Mock/fake tests: the app runs against `FakeBackend` (no server, no device).
import 'dart:async';

import 'package:balkavach_app/app.dart';
import 'package:balkavach_app/core/routing/app_router.dart';
import 'package:balkavach_app/core/routing/app_routes.dart';
import 'package:balkavach_app/features/authentication/presentation/session_controller.dart';
import 'package:balkavach_app/features/guide/data/guide_store.dart';
import 'package:balkavach_app/features/guide/domain/guide_models.dart';
import 'package:balkavach_app/features/guide/presentation/guide_controller.dart';
import 'package:balkavach_app/features/guide/presentation/guide_tours.dart';
import 'package:balkavach_app/shared/celebration/activity_completion.dart';
import 'package:balkavach_app/shared/celebration/panda_celebration.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _parentId = GuideIdentity(GuideMode.parent, Fx.parentUserId);
const _childId = GuideIdentity(GuideMode.child, Fx.childId);
const _otherChild = GuideIdentity(GuideMode.child, 'child-2');
const _otherParent = GuideIdentity(GuideMode.parent, 'parent-2');

const _phone = Size(393, 852);
const _tablet = Size(834, 1194);
const _wide = Size(1280, 800);

String _key(GuideIdentity i) => 'guide.${i.storageKey}';

Future<Harness> _parent({Map<String, Object> prefs = const {}}) async {
  final h = await Harness.create(
    session: Fx.parentSession(),
    prefs: {...onboardedPrefs, ...prefs},
  );
  return h..guideAutoOffer = true;
}

Future<Harness> _child({
  String language = 'en',
  bool allowance = true,
  Map<String, Object> prefs = const {},
}) async {
  final h = await Harness.create(
    session: Fx.childSession(language: language),
    prefs: {...onboardedPrefs, ...prefs},
  );
  h.guideAutoOffer = true;
  h.backend
    ..reply(
      'GET',
      '/api/v1/auth/me',
      Fx.childSession(language: language).user.toJson(),
    )
    ..reply('GET', '/api/v1/videos/shorts', <Object?>[])
    ..reply('GET', '/api/v1/videos/feed', <Object?>[])
    ..reply('GET', '/api/v1/videos/watch-history/continue-watching', [])
    ..reply('GET', '/api/v1/daily-missions/today', {
      'local_date': '2026-11-21',
      'timezone': 'UTC',
      'age_band': '4_6',
      'selected_assignment_id': null,
      'choices': <Object?>[],
    })
    ..reply('GET', '/api/v1/daily-missions/unfinished', <Object?>[])
    ..reply('GET', '/api/v1/tasks/submissions/mine', <Object?>[])
    ..reply('GET', '/api/v1/companion/voice-consent', {'allowed': false});
  if (allowance) {
    h.backend.reply('GET', '/api/v1/video-access/allowance', Fx.allowance());
  }
  return h;
}

Future<ProviderContainer> _pumpApp(
  WidgetTester tester,
  Harness h, {
  Size size = _phone,
  double scale = 1,
}) async {
  setWindow(tester, size);
  await tester.pumpWidget(
    ProviderScope(
      overrides: h.overrides,
      retry: (_, _) => null,
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: const BalKavachApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(BalKavachApp)));
}

final _anyStep = find.byWidgetPredicate((w) {
  final key = w.key;
  return key is ValueKey<String> && key.value.startsWith('guide.step.');
});

/// The id (`p1`, `c3`…) of the step on screen, or null.
String? _currentStep(WidgetTester tester) {
  final found = _anyStep.evaluate();
  if (found.isEmpty) return null;
  final key = found.first.widget.key! as ValueKey<String>;
  return key.value.substring('guide.step.'.length);
}

/// Taps Next until Done shows, then Done. Returns the step ids shown.
Future<List<String>> _walkTour(WidgetTester tester) async {
  final seen = <String>[];
  for (var i = 0; i < 20; i++) {
    final step = _currentStep(tester);
    expect(step, isNotNull, reason: 'a step card is shown');
    seen.add(step!);
    final done = find.byKey(const Key('guide.done'));
    if (done.evaluate().isNotEmpty) {
      await _tapVisible(tester, done);
      return seen;
    }
    await _tapVisible(tester, find.byKey(const Key('guide.next')));
  }
  fail('tour never reached Done: $seen');
}

/// With large text the welcome and step cards scroll: bring the button into
/// view first, as a user would, and require the tap to land on it.
Future<void> _tapVisible(WidgetTester tester, Finder button) async {
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  final box = tester.getRect(button);
  final screen = Offset.zero & tester.view.physicalSize;
  expect(screen.contains(box.center), isTrue, reason: '$button on screen');
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _startTour(WidgetTester tester) async {
  expect(find.byKey(const Key('guide.welcome')), findsOneWidget);
  await _tapVisible(tester, find.byKey(const Key('guide.welcome.start')));
}

/// The real Panda celebration (a see-through page route on the root
/// navigator), opened from the child shell.
Future<CelebrationAction> _celebrate(WidgetTester tester) =>
    showPandaCelebration(
      tester.element(find.byKey(const Key('parentGate'))),
      const ActivityCompletion(
        kind: ActivityKind.mission,
        title: 'Brush teeth',
        stars: 10,
        xp: 15,
      ),
    );

/// Whether a tap at the centre of [key] would reach it (nothing on top).
bool _hits(WidgetTester tester, Key key) {
  final finder = find.byKey(key);
  if (finder.evaluate().isEmpty) return false;
  final box = tester.renderObject<RenderBox>(finder);
  final center = box.localToGlobal(box.size.center(Offset.zero));
  return tester.hitTestOnBinding(center).path.any((e) => e.target == box);
}

/// Every node in the semantics tree TalkBack would see.
List<SemanticsNode> _semanticsNodes(WidgetTester tester) {
  final nodes = <SemanticsNode>[];
  void visit(SemanticsNode node) {
    nodes.add(node);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return nodes;
}

/// Records what is announced to TalkBack.
List<String> _recordAnnouncements(WidgetTester tester) {
  final announced = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockDecodedMessageHandler<dynamic>(
    SystemChannels.accessibility,
    (message) async {
      final map = message as Map<Object?, Object?>;
      if (map['type'] == 'announce') {
        final data = map['data']! as Map<Object?, Object?>;
        announced.add(data['message']! as String);
      }
      return null;
    },
  );
  addTearDown(
    () => messenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility,
      null,
    ),
  );
  return announced;
}

/// Tabs [count] times and requires keyboard focus to stay inside [card].
Future<void> _expectFocusTrappedIn(
  WidgetTester tester,
  Finder card,
  int count,
) async {
  for (var i = 0; i < count; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    final inside = find.descendant(
      of: card,
      matching: find.byElementPredicate((e) => e == focused),
    );
    expect(inside, findsOneWidget, reason: 'Tab $i left the guide card');
  }
}

Future<void> _systemBack(WidgetTester tester) async {
  // ignore: invalid_use_of_protected_member
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  group('GuideStore and GuideController', () {
    late Harness h;
    late ProviderContainer c;
    late GuideController guide;
    late GuideStore store;

    setUp(() async {
      h = await Harness.create(prefs: onboardedPrefs);
      h.guideAutoOffer = true;
      c = h.container();
      guide = c.read(guideControllerProvider.notifier);
      store = c.read(guideStoreProvider);
    });

    test('keys hold only the mode, version and id', () {
      expect(_parentId.storageKey, 'parent.v1.${Fx.parentUserId}');
      expect(_childId.storageKey, 'child.v1.${Fx.childId}');
    });

    test('parent, child and mode progress are independent', () async {
      await store.write(_parentId, GuideProgress.completed);
      expect(store.read(_parentId), GuideProgress.completed);
      expect(store.read(_otherParent), GuideProgress.unseen);
      expect(store.read(_childId), GuideProgress.unseen);
      // The same id in the other mode is a different identity.
      const sameIdChild = GuideIdentity(GuideMode.child, Fx.parentUserId);
      expect(store.read(sameIdChild), GuideProgress.unseen);

      await store.write(_childId, GuideProgress.skipped);
      expect(store.read(_childId), GuideProgress.skipped);
      expect(store.read(_otherChild), GuideProgress.unseen);
      expect(store.read(_parentId), GuideProgress.completed);
    });

    test('an interrupted tour reads back as dismissed', () async {
      await store.write(_childId, GuideProgress.inProgress);
      expect(store.read(_childId), GuideProgress.dismissed);
    });

    test('Maybe Later persists and the welcome never returns', () {
      guide.offerWelcome(_parentId, parentTourSteps);
      expect(c.read(guideControllerProvider)?.phase, GuidePhase.welcome);
      guide.dismissWelcome();
      expect(c.read(guideControllerProvider), isNull);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'dismissed');
      guide.offerWelcome(_parentId, parentTourSteps);
      expect(c.read(guideControllerProvider), isNull);
    });

    test('finishing and skipping are stored', () {
      guide
        ..offerWelcome(_parentId, parentTourSteps)
        ..startTour();
      expect(h.prefs.guideProgress(_parentId.storageKey), 'inProgress');
      guide.complete();
      expect(h.prefs.guideProgress(_parentId.storageKey), 'completed');

      guide
        ..offerWelcome(_childId, childTourSteps)
        ..startTour()
        ..skip();
      expect(h.prefs.guideProgress(_childId.storageKey), 'skipped');
    });

    test('Next skips unavailable steps and finishes at the end', () {
      guide
        ..offerWelcome(_childId, childTourSteps)
        ..startTour();
      bool onlyEven(GuideStep s) => childTourSteps.indexOf(s).isEven;
      guide.next(onlyEven);
      expect(c.read(guideControllerProvider)!.index, 2);
      guide.back(onlyEven);
      expect(c.read(guideControllerProvider)!.index, 0);
      guide.next((_) => false);
      expect(c.read(guideControllerProvider), isNull);
      expect(h.prefs.guideProgress(_childId.storageKey), 'completed');
    });

    test('replay after Maybe Later starts the same identity\'s tour', () {
      guide
        ..offerWelcome(_parentId, parentTourSteps)
        ..dismissWelcome()
        ..requestReplay(_parentId);
      expect(guide.startPendingReplay(_parentId, parentTourSteps), isTrue);
      expect(c.read(guideControllerProvider)?.phase, GuidePhase.touring);
      guide.complete();
      expect(h.prefs.guideProgress(_parentId.storageKey), 'completed');
    });

    test('a pending replay never starts for another mode or child', () {
      guide.requestReplay(_childId);
      // Another child, then the parent, reach their home first: the request
      // is dropped, not kept for later.
      expect(guide.startPendingReplay(_otherChild, childTourSteps), isFalse);
      expect(guide.pendingReplay, isNull);
      expect(c.read(guideControllerProvider), isNull);

      guide.requestReplay(_childId);
      expect(guide.startPendingReplay(_parentId, parentTourSteps), isFalse);
      expect(guide.startPendingReplay(_childId, childTourSteps), isFalse);
      expect(h.prefs.guideProgress(_otherChild.storageKey), isNull);
      expect(h.prefs.guideProgress(_parentId.storageKey), isNull);
    });

    test('switching account or child ends the other identity\'s guide', () {
      guide
        ..offerWelcome(_parentId, parentTourSteps)
        ..startTour();
      // Another parent signs in on this phone.
      guide.offerWelcome(_otherParent, parentTourSteps);
      final session = c.read(guideControllerProvider)!;
      expect(session.identity, _otherParent);
      expect(session.phase, GuidePhase.welcome);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'skipped');

      // Child switch: the open welcome of one child is never shown to the
      // other, and stays unseen for the first.
      guide
        ..dismissWelcome()
        ..offerWelcome(_childId, childTourSteps)
        ..offerWelcome(_otherChild, childTourSteps);
      expect(c.read(guideControllerProvider)!.identity, _otherChild);
      expect(store.read(_childId), GuideProgress.unseen);
    });

    test('abort keeps an unanswered welcome unseen and skips a tour', () {
      guide
        ..offerWelcome(_childId, childTourSteps)
        ..abort(_childId);
      expect(store.read(_childId), GuideProgress.unseen);
      guide
        ..offerWelcome(_childId, childTourSteps)
        ..startTour()
        ..abort(_otherChild);
      expect(c.read(guideControllerProvider), isNotNull, reason: 'not theirs');
      guide.abort(_childId);
      expect(store.read(_childId), GuideProgress.skipped);
    });

    test('auto-offer off: no welcome, replay still works', () async {
      final off = await Harness.create(prefs: onboardedPrefs);
      final container = off.container();
      final controller = container.read(guideControllerProvider.notifier)
        ..offerWelcome(_parentId, parentTourSteps);
      expect(container.read(guideControllerProvider), isNull);
      controller.requestReplay(_parentId);
      expect(controller.startPendingReplay(_parentId, parentTourSteps), isTrue);
    });
  });

  group('Parent Mode', () {
    testWidgets('welcome shows once; Maybe Later persists', (tester) async {
      final h = await _parent();
      await _pumpApp(tester, h);
      expect(find.byKey(const Key('guide.welcome')), findsOneWidget);
      expect(find.text('Welcome to BALKAVACH! 👋'), findsOneWidget);
      expect(
        find.text('Learn about navigation, notifications, missions and Panda.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('guide.welcome.later')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
      expect(find.byKey(const Key('parent.approvals')), findsOneWidget);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'dismissed');

      // A later start of the app does not offer it again.
      await tester.pumpWidget(const SizedBox());
      await _pumpApp(tester, h);
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
    });

    testWidgets('tour covers the real hub and skips Create family', (
      tester,
    ) async {
      final h = await _parent();
      await _pumpApp(tester, h);
      await _startTour(tester);
      expect(find.text('Step 1 of 12'), findsOneWidget);
      final seen = await _walkTour(tester);
      expect(seen, [
        'p1',
        'p2',
        'p3',
        'p5',
        'p6',
        'p7',
        'p7b',
        'p8',
        'p8b',
        'p9',
        'p10',
        'p11',
      ]);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'completed');
      expect(_currentStep(tester), isNull);
      // The highlighted Sign out button kept its stable key.
      expect(find.byKey(const Key('parent.signOut')), findsOneWidget);
    });

    testWidgets('without a family only the account steps run', (tester) async {
      final h = await _parent();
      h.backend.reply('GET', '/api/v1/families', <Object?>[]);
      await _pumpApp(tester, h);
      await _startTour(tester);
      expect(await _walkTour(tester), ['p1', 'p2', 'p3', 'p4', 'p11']);
    });

    testWidgets('tapping the highlighted control does not trigger it', (
      tester,
    ) async {
      final h = await _parent();
      final c = await _pumpApp(tester, h);
      await _startTour(tester);
      expect(_currentStep(tester), 'p1');
      await tester.tap(
        find.byKey(const Key('notifications.bell')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(_currentStep(tester), 'p1', reason: 'neither opened nor advanced');
      expect(
        c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path,
        AppRoutes.parentHome,
      );
    });

    testWidgets('TalkBack reaches only the step card and its controls', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final h = await _parent();
      await _pumpApp(tester, h);
      await _startTour(tester);
      final nodes = _semanticsNodes(tester);
      // Icon buttons expose their name as a tooltip, other nodes as a label.
      final labels = [
        for (final n in nodes) ...[n.label, n.tooltip],
      ];
      // The card: progress, title (a heading), explanation and its buttons.
      expect(labels, contains('Step 1 of 12'));
      expect(labels, contains('Guided tour'));
      final title = nodes.singleWhere((n) => n.label == 'Notifications');
      expect(title.getSemanticsData().flagsCollection.isHeader, isTrue);
      for (final button in ['Next', 'Skip tour']) {
        final node = nodes.singleWhere((n) => n.label == button);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      }
      // The covered hub is out of the TalkBack order...
      for (final hidden in [
        'Parent Settings',
        'Sign out',
        'Mission Approvals',
      ]) {
        expect(labels, isNot(contains(hidden)), reason: hidden);
      }
      // ...and the dimmed backdrop is not offered as a do-nothing control.
      final size = tester.view.physicalSize;
      final fullScreenTaps = nodes.where(
        (n) =>
            n.getSemanticsData().hasAction(SemanticsAction.tap) &&
            n.rect.width >= size.width - 1 &&
            n.rect.height >= size.height / 2,
      );
      expect(fullScreenTaps, isEmpty);

      // After the tour everything is reachable again.
      await _walkTour(tester);
      final after = [
        for (final n in _semanticsNodes(tester)) ...[n.label, n.tooltip],
      ];
      expect(after, contains('Parent Settings'));
      expect(after, contains('Sign out'));
      semantics.dispose();
    });

    testWidgets('TalkBack hears the welcome and every step with progress', (
      tester,
    ) async {
      final announced = _recordAnnouncements(tester);
      final h = await _parent();
      await _pumpApp(tester, h);
      expect(announced, contains('Welcome to BALKAVACH! 👋'));
      await _startTour(tester);
      expect(announced, contains('Step 1 of 12. Notifications'));
      await _tapVisible(tester, find.byKey(const Key('guide.next')));
      expect(announced, contains('Step 2 of 12. Settings'));
      await _tapVisible(tester, find.byKey(const Key('guide.back')));
      expect(announced.last, 'Step 1 of 12. Notifications');
    });

    testWidgets('keyboard focus never leaves the welcome or step card', (
      tester,
    ) async {
      final h = await _parent();
      await _pumpApp(tester, h);
      await _expectFocusTrappedIn(
        tester,
        find.byKey(const Key('guide.welcome')),
        6,
      );
      await _startTour(tester);
      await _expectFocusTrappedIn(
        tester,
        find.byKey(const Key('guide.step.p1')),
        8,
      );
      // Enter on a focused card button acts on the guide, never the hub.
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('parent.approvals')), findsOneWidget);
    });

    testWidgets('taps outside the welcome card reach nothing below', (
      tester,
    ) async {
      final h = await _parent();
      final c = await _pumpApp(tester, h);
      expect(_hits(tester, const Key('parent.settings')), isFalse);
      await tester.tap(
        find.byKey(const Key('parent.settings')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guide.welcome')), findsOneWidget);
      expect(
        c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path,
        AppRoutes.parentHome,
      );
    });

    testWidgets('system Back skips the tour and closes the welcome', (
      tester,
    ) async {
      final h = await _parent();
      await _pumpApp(tester, h);
      await _startTour(tester);
      await _systemBack(tester);
      expect(_currentStep(tester), isNull);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'skipped');
      expect(find.byKey(const Key('parent.approvals')), findsOneWidget);

      final h2 = await _parent();
      await tester.pumpWidget(const SizedBox());
      await _pumpApp(tester, h2);
      await _systemBack(tester);
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
      expect(h2.prefs.guideProgress(_parentId.storageKey), 'dismissed');
    });

    testWidgets('a route change ends the tour; it never re-interrupts', (
      tester,
    ) async {
      final h = await _parent();
      final c = await _pumpApp(tester, h);
      await _startTour(tester);
      final router = c.read(appRouterProvider);
      // A push open or deep link lands on another screen.
      unawaited(router.push(AppRoutes.parentSettings));
      await tester.pumpAndSettle();
      expect(_currentStep(tester), isNull);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'skipped');
      router.pop();
      await tester.pumpAndSettle();
      expect(_currentStep(tester), isNull);
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
    });

    testWidgets('a covering screen defers an unanswered welcome', (
      tester,
    ) async {
      final h = await _parent();
      final c = await _pumpApp(tester, h);
      final router = c.read(appRouterProvider);
      unawaited(router.push(AppRoutes.parentSettings));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
      expect(h.prefs.guideProgress(_parentId.storageKey), isNull);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guide.welcome')), findsOneWidget);
    });

    testWidgets('a dialog opened over the tour stays on top and usable', (
      tester,
    ) async {
      final h = await _parent();
      await _pumpApp(tester, h);
      await _startTour(tester);
      final context = tester.element(find.byKey(const Key('parent.settings')));
      var closed = false;
      final shown = showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          content: const Text('Blocking dialog'),
          actions: [
            TextButton(
              key: const Key('dialog.ok'),
              onPressed: () {
                closed = true;
                Navigator.pop(dialog);
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dialog.ok')));
      await tester.pumpAndSettle();
      await shown;
      expect(closed, isTrue, reason: 'the guide never covers a dialog');
      expect(_currentStep(tester), 'p1', reason: 'the tour resumes');
    });

    testWidgets('signing out ends the parent tour', (tester) async {
      final h = await _parent();
      final c = await _pumpApp(tester, h);
      await _startTour(tester);
      await c.read(sessionControllerProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(_currentStep(tester), isNull);
      expect(c.read(guideControllerProvider), isNull);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'skipped');
    });

    testWidgets('Help App Guide replays only the Parent tour', (tester) async {
      final h = await _parent(
        prefs: {_key(_parentId): 'dismissed', _key(_childId): 'completed'},
      );
      final c = await _pumpApp(tester, h);
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
      c.read(appRouterProvider).go(AppRoutes.parentHelpSupport);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('help.appGuide')), findsOneWidget);
      expect(find.text('Replay Parent tour'), findsOneWidget);
      await tester.tap(find.byKey(const Key('help.appGuide.parentTour')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('parent.approvals')), findsOneWidget);
      expect(_currentStep(tester), 'p1');
      await _walkTour(tester);
      expect(h.prefs.guideProgress(_parentId.storageKey), 'completed');
      expect(h.prefs.guideProgress(_childId.storageKey), 'completed');
    });
  });

  group('Child Mode', () {
    testWidgets('welcome is child-specific and Maybe Later persists', (
      tester,
    ) async {
      // The parent already finished their own tour on this phone.
      final h = await _child(prefs: {_key(_parentId): 'completed'});
      await _pumpApp(tester, h);
      expect(
        find.text('See where your missions, rewards, videos and Panda live.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('guide.welcome.later')));
      await tester.pumpAndSettle();
      expect(h.prefs.guideProgress(_childId.storageKey), 'dismissed');
      expect(find.byKey(const Key('watch.allowance.card')), findsOneWidget);
    });

    for (final (name, size) in [('phone', _phone), ('wide rail', _wide)]) {
      testWidgets('tour visits every child target ($name)', (tester) async {
        final h = await _child();
        await _pumpApp(tester, h, size: size);
        for (final id in GuideTargets.childNav) {
          expect(find.byKey(Key(id)), findsOneWidget, reason: id);
        }
        expect(
          find.byType(size == _wide ? NavigationRail : NavigationBar),
          findsOneWidget,
        );
        await _startTour(tester);
        expect(await _walkTour(tester), [for (var i = 1; i <= 11; i++) 'c$i']);
        expect(h.prefs.guideProgress(_childId.storageKey), 'completed');
      });
    }

    testWidgets('a missing allowance card is skipped, never spotlit empty', (
      tester,
    ) async {
      final h = await _child(allowance: false);
      await _pumpApp(tester, h);
      expect(find.byKey(const Key('watch.allowance.card')), findsNothing);
      await _startTour(tester);
      final seen = await _walkTour(tester);
      expect(seen, isNot(contains('c2')));
      expect(seen.length, 10);
    });

    testWidgets('switching tab ends the tour', (tester) async {
      final h = await _child();
      final c = await _pumpApp(tester, h);
      await _startTour(tester);
      c.read(appRouterProvider).go(AppRoutes.childMissions);
      await tester.pumpAndSettle();
      expect(_currentStep(tester), isNull);
      expect(h.prefs.guideProgress(_childId.storageKey), 'skipped');
      c.read(appRouterProvider).go(AppRoutes.childHome);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
    });

    testWidgets('system Back in the shell skips the tour', (tester) async {
      final h = await _child();
      await _pumpApp(tester, h);
      await _startTour(tester);
      await _systemBack(tester);
      expect(_currentStep(tester), isNull);
      expect(h.prefs.guideProgress(_childId.storageKey), 'skipped');
    });

    testWidgets('a celebration over the welcome pauses it, never covered', (
      tester,
    ) async {
      final h = await _child();
      await _pumpApp(tester, h);
      expect(find.byKey(const Key('guide.welcome')), findsOneWidget);
      final celebration = _celebrate(tester);
      await tester.pumpAndSettle();
      // The celebration is on top and usable; the welcome waits beneath it.
      expect(_hits(tester, const Key('celebration.continue')), isTrue);
      expect(_hits(tester, const Key('guide.welcome.start')), isFalse);
      await tester.tap(find.byKey(const Key('celebration.continue')));
      await tester.pumpAndSettle();
      expect(await celebration, CelebrationAction.continueOn);
      // Still unanswered, still on screen once the child is back on Home.
      expect(_hits(tester, const Key('guide.welcome.start')), isTrue);
      expect(h.prefs.guideProgress(_childId.storageKey), isNull);
    });

    testWidgets('a celebration during the tour pauses it at the same step', (
      tester,
    ) async {
      final h = await _child();
      await _pumpApp(tester, h);
      await _startTour(tester);
      await _tapVisible(tester, find.byKey(const Key('guide.next')));
      await _tapVisible(tester, find.byKey(const Key('guide.next')));
      expect(_currentStep(tester), 'c3');

      final celebration = _celebrate(tester);
      await tester.pumpAndSettle();
      expect(_hits(tester, const Key('celebration.continue')), isTrue);
      expect(_hits(tester, const Key('guide.next')), isFalse);
      expect(h.prefs.guideProgress(_childId.storageKey), 'inProgress');
      // System Back closes the celebration first, not the tour.
      await _systemBack(tester);
      expect(await celebration, CelebrationAction.continueOn);

      expect(_currentStep(tester), 'c3', reason: 'resumes where it was');
      expect(_hits(tester, const Key('guide.next')), isTrue);
      final seen = await _walkTour(tester);
      expect(seen.first, 'c3');
      expect(h.prefs.guideProgress(_childId.storageKey), 'completed');
    });

    testWidgets('leaving child mode under a celebration ends the tour', (
      tester,
    ) async {
      final h = await _child();
      final c = await _pumpApp(tester, h);
      await _startTour(tester);
      unawaited(_celebrate(tester));
      await tester.pumpAndSettle();
      await c.read(sessionControllerProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(c.read(guideControllerProvider), isNull);
      expect(_currentStep(tester), isNull);
      expect(h.prefs.guideProgress(_childId.storageKey), 'skipped');
    });

    testWidgets('Parent Gate over the tour ends it (full screen)', (
      tester,
    ) async {
      final h = await _child();
      final c = await _pumpApp(tester, h);
      await _startTour(tester);
      unawaited(c.read(appRouterProvider).push(AppRoutes.childParentGate));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('parentGate.email')), findsNothing);
      expect(find.byKey(const Key('parentGate.pinPad')), findsOneWidget);
      expect(c.read(guideControllerProvider), isNull);
      expect(h.prefs.guideProgress(_childId.storageKey), 'skipped');
      c.read(appRouterProvider).pop();
      await tester.pumpAndSettle();
      expect(_currentStep(tester), isNull);
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
    });

    testWidgets('Profile App Guide replays only this child\'s tour', (
      tester,
    ) async {
      final h = await _child(
        prefs: {
          _key(_childId): 'dismissed',
          _key(_otherChild): 'dismissed',
          _key(_parentId): 'dismissed',
        },
      );
      final c = await _pumpApp(tester, h);
      expect(find.byKey(const Key('guide.welcome')), findsNothing);
      c.read(appRouterProvider).go(AppRoutes.childProfile);
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('profile.appGuide.start'));
      await tester.scrollUntilVisible(button, 200);
      await tester.pumpAndSettle();
      expect(find.text('Watch the tour again'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(_currentStep(tester), 'c1');
      await _walkTour(tester);
      expect(h.prefs.guideProgress(_childId.storageKey), 'completed');
      expect(h.prefs.guideProgress(_otherChild.storageKey), 'dismissed');
      expect(h.prefs.guideProgress(_parentId.storageKey), 'dismissed');
    });

    testWidgets('the Parent Help card is not offered in Child Mode', (
      tester,
    ) async {
      final h = await _child(prefs: {_key(_childId): 'dismissed'});
      final c = await _pumpApp(tester, h);
      c.read(appRouterProvider).go(AppRoutes.childProfile);
      await tester.pumpAndSettle();
      expect(find.text('Replay Parent tour'), findsNothing);
    });
  });

  testWidgets('normal text size is never reduced in the welcome', (
    tester,
  ) async {
    final h = await _parent();
    await _pumpApp(tester, h);
    await _expectWelcomeFits(tester, _phone);
    expect(_welcomeTextScale(tester), 1.0);
  });

  testWidgets('a tablet keeps the full 2.0 text size', (tester) async {
    final h = await _child(language: 'gu');
    await _pumpApp(tester, h, size: _tablet, scale: 2);
    await _expectWelcomeFits(tester, _tablet);
    expect(_welcomeTextScale(tester), 2.0);
  });

  testWidgets('rotating re-fits the welcome for the new space', (tester) async {
    final h = await _parent();
    await _pumpApp(tester, h, size: _phone, scale: 2);
    final portrait = _welcomeTextScale(tester);
    await tester.tap(find.byKey(const Key('guide.welcome.later')));
    await tester.pumpAndSettle();
    // A second identity on the same phone, now on a tablet-sized window.
    final h2 = await _child();
    await tester.pumpWidget(const SizedBox());
    await _pumpApp(tester, h2, size: _tablet, scale: 2);
    expect(_welcomeTextScale(tester), greaterThan(portrait));
  });

  group('Layout and languages at text scale 2.0', () {
    for (final language in ['en', 'hi', 'gu']) {
      for (final (name, size) in [
        ('phone', _phone),
        ('tablet', _tablet),
        ('wide', _wide),
      ]) {
        testWidgets('child welcome and tour, $language, $name', (tester) async {
          final h = await _child(language: language);
          await _pumpApp(tester, h, size: size, scale: 2);
          await _startTour(tester);
          final seen = await _walkTour(tester);
          expect(seen.first, 'c1');
          expect(tester.takeException(), isNull);
        });

        testWidgets('parent welcome and tour, $language, $name', (
          tester,
        ) async {
          final h = await _parent(prefs: {'app.language_code': language});
          await _pumpApp(tester, h, size: size, scale: 2);
          await _startTour(tester);
          final seen = await _walkTour(tester);
          expect(seen.first, 'p1');
          expect(seen.last, 'p11');
          expect(tester.takeException(), isNull);
        });

        for (final mode in GuideMode.values) {
          testWidgets(
            '${mode.name} welcome fits unscrolled, $language, $name',
            (tester) async {
              final h = mode == GuideMode.parent
                  ? await _parent(prefs: {'app.language_code': language})
                  : await _child(language: language);
              await _pumpApp(tester, h, size: size, scale: 2);
              await _expectWelcomeFits(tester, size);
            },
          );
        }
      }
    }
  });
}

/// The whole welcome card, both buttons included, is on screen at once with
/// nothing to scroll.
Future<void> _expectWelcomeFits(WidgetTester tester, Size size) async {
  final scrollable = find.descendant(
    of: find.byKey(const Key('guide.welcome')),
    matching: find.byType(Scrollable),
  );
  final position = tester.state<ScrollableState>(scrollable).position;
  expect(
    position.maxScrollExtent,
    0,
    reason:
        'welcome overflows by ${position.maxScrollExtent.toStringAsFixed(0)} '
        'px at $size',
  );
  final screen = Offset.zero & size;
  for (final key in const ['guide.welcome.start', 'guide.welcome.later']) {
    final rect = tester.getRect(find.byKey(Key(key)));
    expect(screen.contains(rect.topLeft), isTrue, reason: '$key top');
    expect(screen.contains(rect.bottomRight - const Offset(1, 1)), isTrue);
    expect(rect.height, greaterThanOrEqualTo(48), reason: '$key touch size');
  }
  final scale = _welcomeTextScale(tester);
  expect(scale, greaterThanOrEqualTo(1.0), reason: 'never below normal size');
  debugPrint('welcome text scale ${scale.toStringAsFixed(2)} at $size');
  expect(tester.takeException(), isNull);
}

double _welcomeTextScale(WidgetTester tester) =>
    MediaQuery.textScalerOf(
      tester.element(find.byKey(const Key('guide.welcome.title'))),
    ).scale(14) /
    14;
