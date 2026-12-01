import 'package:balkavach_app/app.dart';
import 'package:balkavach_app/core/routing/app_router.dart';
import 'package:balkavach_app/core/routing/app_routes.dart';
import 'package:balkavach_app/features/authentication/domain/session.dart';
import 'package:balkavach_app/features/authentication/presentation/session_controller.dart';
import 'package:balkavach_app/features/learning/data/learning_repository.dart';
import 'package:balkavach_app/features/learning/data/playable_video.dart';
import 'package:balkavach_app/features/learning/data/video_feed_repository.dart';
import 'package:balkavach_app/features/learning/presentation/shorts_feed.dart';
import 'package:balkavach_app/features/learning/presentation/video_detail_player_screen.dart';
import 'package:balkavach_app/features/learning/presentation/youtube_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

FeedVideo _feedVideo() => FeedVideo.fromJson({
  'id': 'v-yt-1',
  'title': 'Counting Stars',
  'category': 'math',
  'video_source': 'youtube',
  'youtube_video_id': 'abcdefghi01',
  'duration_seconds': 120,
});

LearningItem _curatedItem() => const LearningItem(
  id: 'learn-yt-1',
  title: 'Solar System',
  contentType: 'video',
  requiresEntitlement: false,
  description: 'Planets',
  contentUrl: 'https://www.youtube.com/watch?v=abcdefghi01',
  meteredVideoId: 'v-yt-1',
);

PlayableVideo _playableVideo() => const PlayableVideo(
  key: 'v-yt-1',
  title: 'Counting Stars',
  reportVideoId: 'v-yt-1',
  source: YouTubeVideoSource('abcdefghi01'),
);

void main() {
  testWidgets('child requests parent permission and sees pending status', (
    tester,
  ) async {
    final h = await Harness.create(
      session: Fx.childSession(),
      prefs: onboardedPrefs,
    );
    final pending = <Object?>[];
    h.backend
      ..on('GET', '/api/v1/video-requests/me', (_) => FakeReply(200, pending))
      ..on('POST', '/api/v1/video-requests/me', (request) {
        expect(request.data, {
          'youtube_video_id': 'abcdefghi01',
          'title': 'Counting Stars',
          'thumbnail_url': 'https://i.ytimg.com/vi/abcdefghi01/hqdefault.jpg',
        });
        final row = {
          'id': 'request-1',
          'child_id': Fx.childId,
          'video_id': 'video-1',
          'youtube_video_id': 'abcdefghi01',
          'title': 'Counting Stars',
          'thumbnail_url': 'https://i.ytimg.com/vi/abcdefghi01/hqdefault.jpg',
          'status': 'pending',
          'requested_at': '2026-12-01T10:00:00Z',
          'decided_at': null,
          'decided_by': null,
        };
        pending.add(row);
        return FakeReply(200, row);
      });
    await pumpScreen(
      tester,
      YouTubePlayerScreen(video: _feedVideo()),
      overrides: h.overrides,
    );
    expect(
      find.byKey(const Key('child.youtube.requestPermission')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('child.youtube.requestPermission')));
    await tester.pumpAndSettle();
    expect(find.text('Pending'), findsOneWidget);
    expect(
      h.backend.requestsTo('POST', '/api/v1/video-requests/me'),
      hasLength(1),
    );
  });

  testWidgets(
    'child session disables YouTube embeds across direct player screens',
    (tester) async {
      final h = await Harness.create(
        session: Fx.childSession(),
        prefs: onboardedPrefs,
      );
      h.backend
        ..reply('GET', '/api/v1/video-access/allowance', Fx.allowance())
        ..reply('GET', '/api/v1/videos/v-yt-1/next', const <Object?>[]);

      for (final screen in <Widget>[
        YouTubePlayerScreen(video: _feedVideo()),
        YouTubePlayerScreen.curated(item: _curatedItem()),
        VideoDetailPlayerScreen(
          launch: VideoLaunch(video: _playableVideo(), related: const []),
        ),
        ShortsFeedScreen(
          launch: ShortsLaunch(initialVideos: [_feedVideo()], initialIndex: 0),
        ),
      ]) {
        await pumpScreen(tester, screen, overrides: h.overrides);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byKey(const Key('child.youtube.disabled')), findsOneWidget);
        expect(find.byType(OfficialYouTubeEmbed), findsNothing);
      }
    },
  );

  testWidgets(
    'direct GoRouter navigation to child YouTube routes cannot bypass guard',
    (tester) async {
      final h = await Harness.create(
        session: Fx.childSession(),
        prefs: onboardedPrefs,
      );
      h.backend
        ..reply('GET', '/api/v1/video-access/allowance', Fx.allowance())
        ..reply('GET', '/api/v1/videos/shorts', <Object?>[
          {
            'id': 'v-yt-1',
            'title': 'Counting Stars',
            'category': 'math',
            'video_source': 'youtube',
            'youtube_video_id': 'abcdefghi01',
            'duration_seconds': 45,
          },
        ])
        ..reply('GET', '/api/v1/videos/feed', const <Object?>[])
        ..reply('GET', '/api/v1/videos/v-yt-1/next', const <Object?>[])
        ..reply('GET', '/api/v1/missions', const <Object?>[]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: h.overrides,
          retry: (_, _) => null,
          child: const BalKavachApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BalKavachApp)),
      );
      final router = container.read(appRouterProvider);

      for (final (path, extra) in <(String, Object)>[
        (AppRoutes.childVideoPlay, _feedVideo()),
        (
          AppRoutes.childWatch,
          VideoLaunch(video: _playableVideo(), related: const []),
        ),
        (
          AppRoutes.childShorts,
          ShortsLaunch(initialVideos: [_feedVideo()], initialIndex: 0),
        ),
        ('/child/learn/learn-yt-1/play', _curatedItem()),
      ]) {
        router.go(path, extra: extra);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.byKey(const Key('child.youtube.disabled')),
          findsOneWidget,
          reason: 'Expected YouTube embed to be disabled at $path',
        );
        expect(find.byType(OfficialYouTubeEmbed), findsNothing);
      }
    },
  );

  group('embed builder contract', () {
    final config = YouTubeEmbedConfig(
      videoId: 'abcdefghi01',
      onLeaveRequested: (_) {},
      onForeignVideo: () {},
      onError: () {},
    );

    Future<Widget> built(
      Session session, {
      List<Override> extra = const [],
    }) async {
      final h = await Harness.create(session: session);
      final container = ProviderContainer(
        overrides: [...h.overrides, ...extra],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);
      return container.read(youtubeEmbedBuilderProvider)(config);
    }

    test('a parent session still gets the official embed', () async {
      expect(await built(Fx.parentSession()), isA<OfficialYouTubeEmbed>());
    });

    test('a child session gets the disabled view by default', () async {
      expect(await built(Fx.childSession()), isA<ChildYouTubeDisabledView>());
    });

    test('only the explicit switch re-enables the embed for a child', () async {
      expect(
        await built(
          Fx.childSession(),
          extra: [childYouTubeEmbedEnabledProvider.overrideWithValue(true)],
        ),
        isA<OfficialYouTubeEmbed>(),
      );
    });
  });

  testWidgets('disabled view renders in Hindi and Gujarati', (tester) async {
    for (final lang in ['hi', 'gu']) {
      final h = await Harness.create(
        session: Fx.childSession(),
        prefs: {...onboardedPrefs, 'app.language_code': lang},
      );
      await pumpScreen(
        tester,
        YouTubePlayerScreen(video: _feedVideo()),
        overrides: h.overrides,
      );
      await tester.pump();
      expect(find.byKey(const Key('child.youtube.disabled')), findsOneWidget);
    }
  });
}
