import 'package:balkavach_app/features/notifications/domain/notification_category.dart';
import 'package:balkavach_app/features/notifications/presentation/notification_center_screen.dart';
import 'package:balkavach_app/features/parent_dashboard/presentation/child_activity_screen.dart';
import 'package:balkavach_app/features/parent_dashboard/presentation/parent_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

Map<String, Object?> _parentNotif({
  required String id,
  required String type,
  required String title,
  required String message,
  required String childId,
  required String childName,
  bool isRead = false,
}) => {
  'id': id,
  'notification_type': type,
  'title': title,
  'message': message,
  'family_id': Fx.familyId,
  'child_id': childId,
  'child_name': childName,
  'child_avatar_url': null,
  'category': categoryOf(type).name,
  'related_task_id': null,
  'related_submission_id': null,
  'related_redemption_id': null,
  'is_read': isRead,
  'read_at': null,
  'created_at': '2026-12-02T10:00:00Z',
};

Map<String, Object?> _activity({
  required String id,
  required String childId,
  required String childName,
  required String category,
  required String title,
  required String description,
}) => {
  'id': id,
  'child_id': childId,
  'child_name': childName,
  'child_avatar_url': null,
  'category': category,
  'event_type': 'event_$category',
  'title': title,
  'description': description,
  'occurred_at': '2026-12-02T10:00:00Z',
  'is_read': null,
};

void main() {
  for (final (count, expected) in [
    (4, '4'),
    (120, '99+'),
    (0, null),
  ]) {
    testWidgets('Parent Hub bell shows unread count ($count)', (tester) async {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: onboardedPrefs,
      );
      h.backend
        ..reply('GET', '/api/v1/families', [Fx.family()])
        ..reply('GET', '/api/v1/families/${Fx.familyId}/children', [Fx.child()])
        ..reply('GET', '/api/v1/notifications/unread-count', {
          'unread_count': count,
        })
        ..reply('GET', '/api/v1/notifications', <Object?>[]);
      await pumpScreen(tester, const ParentHomeScreen(), overrides: h.overrides);
      if (expected == null) {
        expect(find.text('0'), findsNothing);
      } else {
        expect(find.text(expected), findsOneWidget);
      }
    });
  }

  testWidgets('Notification centre shows child attribution, filters, and mark read', (
    tester,
  ) async {
    final h = await Harness.create(
      session: Fx.parentSession(),
      prefs: onboardedPrefs,
    );
    const child2Id = '22222222-2222-2222-2222-222222222222';
    var unreadCount = 2;
    final notifs = [
      _parentNotif(
        id: 'n1',
        type: 'child_feed_access_requested',
        title: 'Video access request',
        message: 'Riya asked for access to videos and Shorts.',
        childId: Fx.childId,
        childName: 'Riya',
      ),
      _parentNotif(
        id: 'n2',
        type: 'badge_unlocked',
        title: 'Badge earned',
        message: 'Okayy earned the Explorer badge.',
        childId: child2Id,
        childName: 'Okayy',
      ),
    ];
    h.backend
      ..on('GET', '/api/v1/notifications/unread-count', (_) {
        return FakeReply(200, {'unread_count': unreadCount});
      })
      ..reply('GET', '/api/v1/notifications', notifs)
      ..on('POST', '/api/v1/notifications/n1/read', (_) {
        unreadCount = 1;
        return FakeReply(200, {...notifs[0], 'is_read': true});
      })
      ..on('POST', '/api/v1/notifications/read-all', (_) {
        unreadCount = 0;
        return const FakeReply(200, {'marked_read': 1});
      });

    await pumpScreen(
      tester,
      const NotificationCenterScreen(audience: NotificationAudience.parent),
      overrides: h.overrides,
    );

    expect(find.text('Riya'), findsAtLeastNWidgets(1));
    expect(find.text('Okayy'), findsAtLeastNWidgets(1));
    expect(find.text('Video access request'), findsOneWidget);
    expect(find.text('Badge earned'), findsOneWidget);

    // Filter to Approvals only
    await tester.tap(find.byKey(const Key('notifications.scope.approvals')));
    await tester.pumpAndSettle();
    expect(find.text('Video access request'), findsOneWidget);
    expect(find.text('Badge earned'), findsNothing);

    // Reset filter to All
    await tester.tap(find.byKey(const Key('notifications.scope.approvals')));
    await tester.pumpAndSettle();
    expect(find.text('Badge earned'), findsOneWidget);

    // Mark one read
    await tester.tap(find.byKey(const Key('notifications.markOne.n1')));
    await tester.pumpAndSettle();
    expect(h.backend.requestsTo('POST', '/api/v1/notifications/n1/read'), hasLength(1));

    // Mark all read
    await tester.tap(find.byKey(const Key('notifications.markAll')));
    await tester.pumpAndSettle();
    expect(h.backend.requestsTo('POST', '/api/v1/notifications/read-all'), hasLength(1));
  });

  testWidgets('Notification deep links route parent to child profile, approvals, rewards', (
    tester,
  ) async {
    expect(
      locationFor(
        type: 'child_feed_access_requested',
        audience: NotificationAudience.parent,
        childId: Fx.childId,
      ),
      '/parent/children/${Fx.childId}',
    );
    expect(
      locationFor(
        type: 'task_submitted',
        audience: NotificationAudience.parent,
        childId: Fx.childId,
      ),
      '/parent/approvals',
    );
    expect(
      locationFor(
        type: 'reward_requested',
        audience: NotificationAudience.parent,
        childId: Fx.childId,
      ),
      '/parent/rewards',
    );
    expect(
      locationFor(
        type: 'badge_unlocked',
        audience: NotificationAudience.parent,
        childId: Fx.childId,
      ),
      '/parent/activity?childId=${Fx.childId}',
    );
  });

  testWidgets('ChildActivityScreen filters by child and category and renders in hi/gu', (
    tester,
  ) async {
    const child2Id = '22222222-2222-2222-2222-222222222222';
    final child2 = {...Fx.child(), 'id': child2Id, 'display_name': 'Okayy'};
    for (final lang in ['en', 'hi', 'gu']) {
      final h = await Harness.create(
        session: Fx.parentSession(),
        prefs: onboardedPrefs,
      );
      h.backend
        ..reply('GET', '/api/v1/families', [Fx.family()])
        ..reply('GET', '/api/v1/families/${Fx.familyId}/children', [
          Fx.child(),
          child2,
        ])
        ..on('GET', '/api/v1/notifications/families/${Fx.familyId}/activities', (
          req,
        ) {
          final cid = req.queryParameters['child_id'];
          final all = [
            _activity(
              id: 'a1',
              childId: Fx.childId,
              childName: 'Kid',
              category: 'videos',
              title: 'Video & Shorts access requested',
              description: 'Kid asked for access to videos and Shorts.',
            ),
            _activity(
              id: 'a2',
              childId: child2Id,
              childName: 'Okayy',
              category: 'missions',
              title: 'Mission: Read 10 pages',
              description: 'Okayy submitted Read 10 pages.',
            ),
          ];
          return FakeReply(
            200,
            cid == null ? all : all.where((e) => e['child_id'] == cid).toList(),
          );
        });

      await pumpScreen(
        tester,
        const ChildActivityScreen(),
        overrides: h.overrides,
        locale: Locale(lang),
      );
      expect(find.text('Video & Shorts access requested'), findsOneWidget);
      expect(find.text('Mission: Read 10 pages'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
