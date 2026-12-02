import 'package:balkavach_app/features/child_profile/domain/family_models.dart';
import 'package:balkavach_app/features/child_profile/presentation/permission_safety_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

void main() {
  const feedPath =
      '/api/v1/feed-permission/families/${Fx.familyId}/children/${Fx.childId}';

  Future<Harness> pumpSection(
    WidgetTester tester,
    Map<String, Object?> permission,
  ) async {
    final h = await Harness.create(
      session: Fx.parentSession(),
      prefs: onboardedPrefs,
    );
    h.backend.reply('GET', feedPath, permission);
    await pumpScreen(
      tester,
      Scaffold(
        // In the app the section sits in the profile screen's ListView.
        body: SingleChildScrollView(
          child: PermissionSafetySection(
            familyId: Fx.familyId,
            child: ChildProfile.fromJson(Fx.child()),
          ),
        ),
      ),
      overrides: h.overrides,
    );
    return h;
  }

  bool switchValue(WidgetTester tester, String kind) => tester
      .widget<SwitchListTile>(
        find.descendant(
          of: find.byKey(Key('permissions.feed.$kind.${Fx.childId}')),
          matching: find.byType(SwitchListTile),
        ),
      )
      .value;

  testWidgets('the parent card shows server status, not per-video requests', (
    tester,
  ) async {
    await pumpSection(
      tester,
      Fx.feedPermission(videos: 'enabled', shorts: 'disabled'),
    );
    expect(find.text('Video & Shorts access'), findsOneWidget);
    expect(find.text('Video Feed Access'), findsOneWidget);
    expect(find.text('Shorts Feed Access'), findsOneWidget);
    expect(switchValue(tester, 'videos'), isTrue);
    expect(switchValue(tester, 'shorts'), isFalse);
    expect(find.text('Enabled'), findsOneWidget);
    expect(find.text('Disabled'), findsOneWidget);
    expect(find.text('Video Requests'), findsNothing);
    expect(
      find.byKey(const Key('permissions.feed.pending.${Fx.childId}')),
      findsNothing,
    );
  });

  testWidgets('a pending request shows awaiting approval and can be approved', (
    tester,
  ) async {
    final h = await pumpSection(
      tester,
      Fx.feedPermission(
        videos: 'pending',
        shorts: 'pending',
        request: 'pending',
      ),
    );
    h.backend.on('POST', '$feedPath/decision', (request) {
      expect(request.data, {'action': 'approve'});
      h.backend.reply('GET', feedPath, Fx.feedPermission());
      return FakeReply(200, Fx.feedPermission());
    });
    expect(find.text('Awaiting approval'), findsNWidgets(2));
    expect(
      find.textContaining('asked for video and Shorts access'),
      findsOneWidget,
    );

    final approve = find.byKey(
      const Key('permissions.feed.approve.${Fx.childId}'),
    );
    await tester.ensureVisible(approve);
    await tester.tap(approve);
    await tester.pumpAndSettle();

    expect(h.backend.requestsTo('POST', '$feedPath/decision'), hasLength(1));
    expect(switchValue(tester, 'videos'), isTrue);
    expect(switchValue(tester, 'shorts'), isTrue);
    expect(
      find.byKey(const Key('permissions.feed.pending.${Fx.childId}')),
      findsNothing,
    );
  });

  testWidgets('each switch changes only its own feed', (tester) async {
    final h = await pumpSection(tester, Fx.feedPermission());
    final sent = <Map<String, Object?>>[];
    h.backend.on('PUT', feedPath, (request) {
      final body = Map<String, Object?>.from(request.data as Map);
      sent.add(body);
      final next = Fx.feedPermission(
        videos: body['videos_enabled'] == true ? 'enabled' : 'disabled',
        shorts: body['shorts_enabled'] == true ? 'enabled' : 'disabled',
      );
      h.backend.reply('GET', feedPath, next);
      return FakeReply(200, next);
    });

    final shorts = find.byKey(
      const Key('permissions.feed.shorts.${Fx.childId}'),
    );
    await tester.ensureVisible(shorts);
    await tester.tap(shorts);
    await tester.pumpAndSettle();
    expect(sent.last, {'videos_enabled': true, 'shorts_enabled': false});
    expect(switchValue(tester, 'shorts'), isFalse);
    expect(switchValue(tester, 'videos'), isTrue);

    final videos = find.byKey(
      const Key('permissions.feed.videos.${Fx.childId}'),
    );
    await tester.tap(videos);
    await tester.pumpAndSettle();
    expect(sent.last, {'videos_enabled': false, 'shorts_enabled': false});
    expect(switchValue(tester, 'videos'), isFalse);
  });

  testWidgets('a failed save shows the server state again', (tester) async {
    final h = await pumpSection(tester, Fx.feedPermission());
    h.backend.on(
      'PUT',
      feedPath,
      (_) => FakeReply.error(500, 'internal_error', 'boom'),
    );
    final videos = find.byKey(
      const Key('permissions.feed.videos.${Fx.childId}'),
    );
    await tester.ensureVisible(videos);
    await tester.tap(videos);
    await tester.pumpAndSettle();
    expect(
      find.text('Could not update video access. Please try again.'),
      findsOneWidget,
    );
    expect(switchValue(tester, 'videos'), isTrue);
  });

  testWidgets('the card renders in Hindi and Gujarati', (tester) async {
    for (final lang in ['hi', 'gu']) {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: {...onboardedPrefs, 'app.language_code': lang},
      );
      h.backend.reply(
        'GET',
        feedPath,
        Fx.feedPermission(
          videos: 'pending',
          shorts: 'pending',
          request: 'pending',
        ),
      );
      await pumpScreen(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: PermissionSafetySection(
              familyId: Fx.familyId,
              child: ChildProfile.fromJson(Fx.child()),
            ),
          ),
        ),
        overrides: h.overrides,
      );
      expect(
        find.byKey(const Key('permissions.feedAccess.${Fx.childId}')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Panda switches save independently for the selected child', (
    tester,
  ) async {
    final h = await Harness.create(
      session: Fx.parentSession(),
      prefs: onboardedPrefs,
    );
    final saved = <String, Object?>{};
    const path =
        '/api/v1/settings/families/${Fx.familyId}/children/${Fx.childId}/panda-access';
    h.backend.on('PUT', path, (request) {
      saved.addAll(request.data as Map<String, Object?>);
      return FakeReply(200, {'child_id': Fx.childId, ...saved});
    });

    await pumpScreen(
      tester,
      Scaffold(
        // In the app the section sits in the profile screen's ListView.
        body: SingleChildScrollView(
          child: PermissionSafetySection(
            familyId: Fx.familyId,
            child: ChildProfile.fromJson(Fx.child()),
          ),
        ),
      ),
      overrides: h.overrides,
    );

    final chatSwitch = tester.widget<SwitchListTile>(
      find.descendant(
        of: find.byKey(const Key('permissions.panda.chat.${Fx.childId}')),
        matching: find.byType(SwitchListTile),
      ),
    );
    expect(chatSwitch.value, isTrue);
    expect(
      find.byKey(const Key('permissions.panda.voice.${Fx.childId}')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('permissions.panda.text.${Fx.childId}')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('permissions.panda.speech.${Fx.childId}')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const Key('permissions.panda.text.${Fx.childId}')),
    );
    await tester.pumpAndSettle();
    expect(saved['text_enabled'], isFalse);
    expect(saved['chat_enabled'], isTrue);
    expect(saved['voice_enabled'], isTrue);
    expect(saved['speech_recognition_enabled'], isTrue);
  });
}
