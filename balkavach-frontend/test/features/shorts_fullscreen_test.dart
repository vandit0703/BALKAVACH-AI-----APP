// Full-screen Shorts: no YouTube CC / settings row, the picture edge to edge,
// and every Shorts control kept clear of the system bars. The YouTube embed
// is a stand-in (test/helpers/fake_video_players.dart); what it proves is the
// config the Shorts page hands the official player, and the Flutter layout.

import 'package:balkavach_app/features/learning/data/playable_video.dart';
import 'package:balkavach_app/features/learning/data/video_playback_controller.dart';
import 'package:balkavach_app/features/learning/presentation/shorts_feed.dart';
import 'package:balkavach_app/features/learning/presentation/youtube_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_video_players.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

String _id(int i) => 'abcdefghi${i.toString().padLeft(2, '0')}';

const _long =
    'Rainbows appear when sunlight passes through raindrops. Each drop bends '
    'the light and splits it into colours, from red on the outside to violet '
    'on the inside. Try it with a grown-up and count the colours!';

PlayableVideo _youTube(int i, {String? description}) => PlayableVideo(
  key: 'y$i',
  title: 'YouTube $i',
  description: description,
  channelName: 'Kids Science Club',
  source: YouTubeVideoSource(_id(i)),
);

class _Rig {
  _Rig(this.embeds, this.backs, this.mutes);
  final EmbedRecorder embeds;
  final List<int> backs;
  final List<int> mutes;
}

Future<_Rig> _pump(
  WidgetTester tester, {
  List<PlayableVideo>? videos,
  Size size = const Size(393, 852),
  EdgeInsets insets = EdgeInsets.zero,
  double textScale = 1,
}) async {
  final h = await Harness.create(
    session: Fx.childSession(),
    prefs: onboardedPrefs,
  );
  final rig = _Rig(EmbedRecorder(), [], []);
  // Android system bars (devicePixelRatio is 1 in these tests).
  tester.view.padding = FakeViewPadding(top: insets.top, bottom: insets.bottom);
  tester.view.viewPadding = FakeViewPadding(
    top: insets.top,
    bottom: insets.bottom,
  );
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
  await pumpScreen(
    tester,
    // As ShortsFeedScreen hosts it: a full-bleed body, no SafeArea.
    Scaffold(
      backgroundColor: Colors.black,
      body: ShortsPlayerPager(
        videos: videos ?? [_youTube(1, description: _long), _youTube(2)],
        remainingSeconds: 900,
        onBack: () => rig.backs.add(1),
        onToggleMute: () => rig.mutes.add(1),
      ),
    ),
    overrides: [
      ...h.overrides,
      youtubeEmbedBuilderProvider.overrideWithValue(rig.embeds.build),
      videoPlaybackControllerFactoryProvider.overrideWithValue(
        PlaybackRegistry().create,
      ),
    ],
    size: size,
    textScale: textScale,
  );
  return rig;
}

Rect _player(WidgetTester tester, int i) =>
    tester.getRect(find.byKey(Key('test.youtubeEmbed.${_id(i)}')));

double _page(WidgetTester tester) => tester
    .widget<PageView>(find.byKey(const Key('videos.shorts.pager')))
    .controller!
    .page!;

void main() {
  group('No YouTube CC or settings row', () {
    testWidgets('1–2. Shorts turn off the player\'s CC and settings controls', (
      tester,
    ) async {
      final rig = await _pump(tester);
      // YouTube draws CC and the settings gear in its own control layer;
      // Shorts ask the official player to leave that layer out.
      expect(rig.embeds.only().showControls, isFalse);
      for (final config in rig.embeds.history) {
        expect(config.showControls, isFalse);
      }
      // And nothing in the Flutter layer brings them back.
      for (final icon in [
        Icons.closed_caption,
        Icons.closed_caption_outlined,
        Icons.closed_caption_rounded,
        Icons.subtitles,
        Icons.subtitles_outlined,
        Icons.settings,
        Icons.settings_outlined,
        Icons.settings_rounded,
        Icons.tune_rounded,
        Icons.graphic_eq_rounded,
      ]) {
        expect(find.byIcon(icon), findsNothing, reason: '$icon');
      }
      expect(find.byTooltip('Captions'), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
    });

    test('other screens keep YouTube\'s controls (captions included)', () {
      final config = YouTubeEmbedConfig(
        videoId: _id(1),
        onLeaveRequested: (_) {},
        onForeignVideo: () {},
        onError: () {},
      );
      expect(config.showControls, isTrue);
    });

    testWidgets('3. the top row is only back, title and time, with no gap', (
      tester,
    ) async {
      await _pump(tester, insets: const EdgeInsets.only(top: 24));
      final back = tester.getRect(find.byKey(const Key('videos.shorts.back')));
      final title = tester.getRect(find.text('Shorts'));
      final time = tester.getRect(find.text('15:00'));
      // One row, just below the status bar.
      for (final rect in [back, title, time]) {
        expect(rect.top, greaterThanOrEqualTo(24));
        expect(rect.bottom, lessThanOrEqualTo(24 + 56));
      }
      // The title takes the room between back and the time: nothing hides
      // in between, and nothing sits after the time.
      expect(title.left - back.right, lessThan(48));
      expect(393 - time.right, lessThan(AppTestSpacing.gutter));
      // The top row floats on the picture; it does not push it down.
      expect(_player(tester, 1).top, 0);
    });
  });

  group('Edge-to-edge picture', () {
    for (final size in const [
      Size(320, 640),
      Size(360, 800),
      Size(412, 915),
      Size(800, 1280),
    ]) {
      testWidgets('4. the player fills a ${size.width.toInt()}x'
          '${size.height.toInt()} screen', (tester) async {
        final rig = await _pump(
          tester,
          size: size,
          insets: const EdgeInsets.only(top: 24, bottom: 48),
        );
        expect(_player(tester, 1), Offset.zero & size);
        // Same shape as the screen, so YouTube fits the video inside
        // without stretching it.
        expect(
          rig.embeds.only().aspectRatio,
          closeTo(size.width / size.height, 0.0001),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('5. controls stay clear of the status and navigation bars', (
      tester,
    ) async {
      const size = Size(360, 800);
      await _pump(
        tester,
        size: size,
        insets: const EdgeInsets.only(top: 24, bottom: 48),
      );
      final back = tester.getRect(find.byKey(const Key('videos.shorts.back')));
      expect(back.top, greaterThanOrEqualTo(24));

      final progress = tester.getRect(
        find.byKey(const Key('videos.shorts.progress')),
      );
      expect(progress.bottom, closeTo(size.height - 48, 0.5));
      for (final key in [
        'videos.shorts.title',
        'videos.shorts.more',
        'videos.shorts.mute',
        'videos.shorts.share',
      ]) {
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(rect.bottom, lessThanOrEqualTo(size.height - 48), reason: key);
        expect(rect.top, greaterThan(24 + 56), reason: key);
      }
    });

    testWidgets('collapsed details leave most of the picture clear', (
      tester,
    ) async {
      const size = Size(360, 800);
      await _pump(tester, size: size);
      final details = tester.getRect(
        find.byKey(const Key('videos.shorts.details')),
      );
      expect(details.top, greaterThan(size.height * 0.55));
    });
  });

  group('Controls still work', () {
    testWidgets('6. back, sound and share respond', (tester) async {
      final rig = await _pump(tester);
      await tester.tap(find.byKey(const Key('videos.shorts.back')));
      await tester.tap(find.byKey(const Key('videos.shorts.mute')));
      await tester.pump();
      expect(rig.backs, [1]);
      expect(rig.mutes, [1]);
      expect(find.byKey(const Key('videos.shorts.share')), findsOneWidget);
      expect(_page(tester), 0);
    });

    testWidgets('7. Show more / Show less still work', (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
      expect(
        find.text(
          "Videos from YouTube play in YouTube's own player and may show ads.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(find.text('Show more'), findsOneWidget);
      expect(_page(tester), 0);
    });

    testWidgets('8. a vertical swipe still changes the Short', (tester) async {
      final rig = await _pump(tester);
      // The official player's swipe hook (a fling on the picture).
      rig.embeds.only().onVerticalSwipe!(-1500);
      await tester.pumpAndSettle();
      expect(_page(tester), 1);
      expect(rig.embeds.only().videoId, _id(2));

      // A fling that starts on the top row, back the other way.
      await tester.flingFrom(
        tester.getCenter(find.text('Shorts')),
        const Offset(0, 300),
        1500,
      );
      await tester.pumpAndSettle();
      expect(_page(tester), 0);
      expect(rig.embeds.only().videoId, _id(1));
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('small phone at ${scale}x text: no overflow', (tester) async {
        await _pump(
          tester,
          size: const Size(320, 640),
          insets: const EdgeInsets.only(top: 24, bottom: 48),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('videos.shorts.more')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// The Shorts top bar's side padding (AppSpacing.sm) plus a little slack.
abstract final class AppTestSpacing {
  static const gutter = 12.0;
}
