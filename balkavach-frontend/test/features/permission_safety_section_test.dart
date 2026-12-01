import 'package:balkavach_app/features/child_profile/domain/family_models.dart';
import 'package:balkavach_app/features/child_profile/presentation/permission_safety_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

void main() {
  testWidgets('parents can inspect and decide an individual video request', (
    tester,
  ) async {
    final h = await Harness.create(
      session: Fx.parentSession(),
      prefs: onboardedPrefs,
    );
    h.backend
      ..reply(
        'GET',
        '/api/v1/video-requests/families/${Fx.familyId}/children/${Fx.childId}',
        [
          {
            'id': 'request-1',
            'child_id': Fx.childId,
            'video_id': 'video-1',
            'youtube_video_id': 'abcdefghi01',
            'title': 'A science video',
            'thumbnail_url': 'https://i.ytimg.com/vi/abcdefghi01/hqdefault.jpg',
            'status': 'pending',
            'requested_at': '2026-12-01T10:00:00Z',
            'decided_at': null,
            'decided_by': null,
          },
        ],
      )
      ..reply(
        'POST',
        '/api/v1/video-requests/families/${Fx.familyId}/children/${Fx.childId}/request-1/decision',
        null,
      );
    await pumpScreen(
      tester,
      Scaffold(
        body: PermissionSafetySection(
          familyId: Fx.familyId,
          child: ChildProfile.fromJson(Fx.child()),
        ),
      ),
      overrides: h.overrides,
    );
    expect(find.text('A science video'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const Key('videoRequests.approve.request-1')),
    );
    await tester.tap(find.byKey(const Key('videoRequests.approve.request-1')));
    await tester.pumpAndSettle();
    expect(
      h.backend.requestsTo(
        'POST',
        '/api/v1/video-requests/families/${Fx.familyId}/children/${Fx.childId}/request-1/decision',
      ),
      hasLength(1),
    );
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
        body: PermissionSafetySection(
          familyId: Fx.familyId,
          child: ChildProfile.fromJson(Fx.child()),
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
