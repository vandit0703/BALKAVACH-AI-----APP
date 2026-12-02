import 'package:balkavach_app/features/learning/presentation/video_feed_screen.dart';
import 'package:balkavach_app/features/learning/presentation/watch_home_screen.dart';
import 'package:balkavach_app/features/learning/presentation/youtube_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _mePath = '/api/v1/feed-permission/me';
const _requestPath = '/api/v1/feed-permission/me/request';

Map<String, Object?> _item(String id, String title, int seconds) => {
  'id': id,
  'title': title,
  'description': null,
  'thumbnail_url': null,
  'duration_seconds': seconds,
  'category_id': null,
  'language_code': 'en',
  'content_rating': 'educational',
  'video_source': 'youtube',
  'youtube_video_id': 'abcdefghi${id.padLeft(2, '0').substring(0, 2)}',
  'channel_name': 'Kids',
  'last_position_seconds': 0,
};

Future<Harness> _child(Map<String, Object?> permission) async {
  final h = await Harness.create(
    session: Fx.childSession(),
    prefs: onboardedPrefs,
  );
  h.backend
    ..reply('GET', _mePath, permission)
    ..reply('GET', '/api/v1/videos/feed', [_item('v1', 'Counting', 240)])
    ..reply('GET', '/api/v1/videos/shorts', [_item('s1', 'Quick', 30)])
    ..reply(
      'GET',
      '/api/v1/videos/watch-history/continue-watching',
      <Object?>[],
    )
    ..reply('GET', '/api/v1/video-access/allowance', Fx.allowance());
  return h;
}

Future<void> _pumpVideos(
  WidgetTester tester,
  Harness h, {
  Locale locale = const Locale('en'),
}) => pumpScreen(
  tester,
  const VideoFeedScreen(),
  overrides: [
    ...h.overrides,
    youtubeEmbedBuilderProvider.overrideWithValue(
      (_) => const SizedBox(key: Key('test.embed')),
    ),
  ],
  locale: locale,
);

void main() {
  testWidgets('a child without access sees a request panel, not the feed', (
    tester,
  ) async {
    final h = await _child(
      Fx.feedPermission(
        videos: 'disabled',
        shorts: 'disabled',
        request: 'none',
        canRequest: true,
      ),
    );
    await _pumpVideos(tester, h);

    expect(find.byKey(const Key('feedAccess.panel.videos')), findsOneWidget);
    expect(find.text('Counting'), findsNothing);
    expect(find.text('Videos need your parent\'s OK'), findsOneWidget);
    expect(
      find.text(
        "Ask your parent to enable video access. Once approved, you won't "
        'need to ask every day.',
      ),
      findsOneWidget,
    );
    expect(h.backend.requestsTo('GET', '/api/v1/videos/feed'), isEmpty);
  });

  testWidgets('asking sends one request and then shows it is pending', (
    tester,
  ) async {
    final h = await _child(
      Fx.feedPermission(
        videos: 'disabled',
        shorts: 'disabled',
        request: 'none',
        canRequest: true,
      ),
    );
    final pending = Fx.feedPermission(
      videos: 'pending',
      shorts: 'pending',
      request: 'pending',
    );
    h.backend.on('POST', _requestPath, (_) {
      h.backend.reply('GET', _mePath, pending);
      return FakeReply(200, pending);
    });
    await _pumpVideos(tester, h);

    await tester.tap(find.byKey(const Key('feedAccess.request')));
    await tester.pumpAndSettle();

    expect(h.backend.requestsTo('POST', _requestPath), hasLength(1));
    expect(find.byKey(const Key('feedAccess.pending')), findsOneWidget);
    expect(find.byKey(const Key('feedAccess.request')), findsNothing);
    expect(h.backend.requestsTo('POST', '/api/v1/video-requests/me'), isEmpty);
  });

  testWidgets('videos enabled and Shorts disabled gate only the Shorts tab', (
    tester,
  ) async {
    final h = await _child(
      Fx.feedPermission(
        videos: 'enabled',
        shorts: 'disabled',
        canRequest: true,
      ),
    );
    await _pumpVideos(tester, h);
    expect(find.text('Counting'), findsOneWidget);
    expect(find.byKey(const Key('feedAccess.panel.videos')), findsNothing);

    await tester.tap(find.byKey(const Key('videos.tab.shorts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedAccess.panel.shorts')), findsOneWidget);
    expect(find.text('Shorts need your parent\'s OK'), findsOneWidget);
    expect(h.backend.requestsTo('GET', '/api/v1/videos/shorts'), isEmpty);
  });

  testWidgets('Shorts enabled and videos disabled gate only the videos tab', (
    tester,
  ) async {
    final h = await _child(
      Fx.feedPermission(
        videos: 'disabled',
        shorts: 'enabled',
        canRequest: true,
      ),
    );
    await _pumpVideos(tester, h);
    expect(find.byKey(const Key('feedAccess.panel.videos')), findsOneWidget);

    await tester.tap(find.byKey(const Key('videos.tab.shorts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedAccess.panel.shorts')), findsNothing);
    expect(find.byKey(const Key('videos.shorts.pager')), findsOneWidget);
    expect(h.backend.requestsTo('GET', '/api/v1/videos/shorts'), isNotEmpty);
    expect(h.backend.requestsTo('GET', '/api/v1/videos/feed'), isEmpty);
  });

  testWidgets('both enabled shows both feeds with no panel', (tester) async {
    final h = await _child(Fx.feedPermission());
    await _pumpVideos(tester, h);
    expect(find.text('Counting'), findsOneWidget);
    expect(find.byKey(const Key('feedAccess.panel.videos')), findsNothing);
    await tester.tap(find.byKey(const Key('videos.tab.shorts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedAccess.panel.shorts')), findsNothing);
  });

  testWidgets('after a parent turned access off the child cannot re-ask yet', (
    tester,
  ) async {
    final h = await _child(
      Fx.feedPermission(videos: 'disabled', shorts: 'disabled'),
    );
    await _pumpVideos(tester, h);
    expect(find.byKey(const Key('feedAccess.off')), findsOneWidget);
    expect(find.byKey(const Key('feedAccess.request')), findsNothing);
  });

  testWidgets('the full-screen Shorts route is gated with a way back', (
    tester,
  ) async {
    final h = await _child(
      Fx.feedPermission(
        videos: 'enabled',
        shorts: 'disabled',
        canRequest: true,
      ),
    );
    await pumpScreen(tester, const ShortsFeedScreen(), overrides: h.overrides);
    expect(find.byKey(const Key('feedAccess.panel.shorts')), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byKey(const Key('videos.shorts.pager')), findsNothing);
  });

  testWidgets('Home explains missing access instead of "nothing yet"', (
    tester,
  ) async {
    final h = await _child(
      Fx.feedPermission(
        videos: 'disabled',
        shorts: 'disabled',
        request: 'none',
        canRequest: true,
      ),
    );
    h.backend
      ..reply('GET', '/api/v1/videos/feed', <Object?>[])
      ..reply('GET', '/api/v1/videos/shorts', <Object?>[]);
    await pumpScreen(tester, const WatchHomeScreen(), overrides: h.overrides);
    expect(
      find.byKey(const Key('feedAccess.panel.videos.shorts')),
      findsOneWidget,
    );
    expect(
      find.text('Videos and Shorts need your parent\'s OK'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('watch.empty')), findsNothing);
  });

  testWidgets('Home shows no access notice once both feeds are on', (
    tester,
  ) async {
    final h = await _child(Fx.feedPermission());
    await pumpScreen(tester, const WatchHomeScreen(), overrides: h.overrides);
    expect(
      find.byKey(const Key('feedAccess.panel.videos.shorts')),
      findsNothing,
    );
    expect(find.byKey(const Key('feedAccess.panel.videos')), findsNothing);
    expect(find.text('Counting'), findsOneWidget);
  });

  testWidgets('the request panel renders in Hindi and Gujarati', (
    tester,
  ) async {
    for (final lang in ['hi', 'gu']) {
      final h = await _child(
        Fx.feedPermission(
          videos: 'disabled',
          shorts: 'disabled',
          request: 'none',
          canRequest: true,
        ),
      );
      await _pumpVideos(tester, h, locale: Locale(lang));
      expect(find.byKey(const Key('feedAccess.panel.videos')), findsOneWidget);
      expect(find.byKey(const Key('feedAccess.request')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
