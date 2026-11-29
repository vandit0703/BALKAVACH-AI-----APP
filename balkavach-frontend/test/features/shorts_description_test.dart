// Show more / Show less on a Short's details, and how the details share
// vertical drags with the Shorts pager. Players are mocks (see
// test/helpers/fake_video_players.dart); this proves layout and gestures,
// not real playback.

import 'package:balkavach_app/features/learning/data/playable_video.dart';
import 'package:balkavach_app/features/learning/data/video_playback_controller.dart';
import 'package:balkavach_app/features/learning/presentation/shorts_feed.dart';
import 'package:balkavach_app/features/learning/presentation/youtube_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_video_players.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _a = 'https://cdn.example.org/a.mp4';
const _b = 'https://cdn.example.org/b.mp4';
const _c = 'https://cdn.example.org/c.mp4';

const _long =
    'Rainbows appear when sunlight passes through raindrops. Each drop bends '
    'the light and splits it into colours, from red on the outside to violet '
    'on the inside. You can make your own rainbow with a glass of water and a '
    'sunny window, or with a garden hose on a bright afternoon. Try it with a '
    'grown-up and see how many colours you can count!';

const _longHi =
    'इंद्रधनुष तब बनता है जब सूरज की रोशनी बारिश की बूंदों से होकर गुजरती है। '
    'हर बूंद रोशनी को मोड़ती है और उसे रंगों में बांट देती है। तुम पानी के '
    'गिलास और धूप वाली खिड़की से अपना इंद्रधनुष बना सकते हो। किसी बड़े के साथ '
    'कोशिश करो और देखो कि तुम कितने रंग गिन सकते हो!';

const _longGu =
    'જ્યારે સૂર્યપ્રકાશ વરસાદના ટીપાંમાંથી પસાર થાય છે ત્યારે મેઘધનુષ્ય બને છે. '
    'દરેક ટીપું પ્રકાશને વાળે છે અને તેને રંગોમાં વહેંચે છે. તમે પાણીના ગ્લાસ '
    'અને તડકાવાળી બારી વડે તમારું પોતાનું મેઘધનુષ્ય બનાવી શકો છો. કોઈ મોટા '
    'સાથે પ્રયત્ન કરો અને જુઓ કે તમે કેટલા રંગ ગણી શકો છો!';

PlayableVideo _stream(
  String key,
  String url, {
  String? description,
  String title = 'A short about rainbows',
}) => PlayableVideo(
  key: key,
  title: title,
  description: description,
  channelName: 'Kids Science Club',
  duration: const Duration(seconds: 45),
  source: DirectStreamSource(Uri.parse(url)),
);

PlayableVideo _youTube(String key, String id, {String? description}) =>
    PlayableVideo(
      key: key,
      title: 'YouTube $key',
      description: description,
      channelName: 'Kids Science Club',
      source: YouTubeVideoSource(id),
    );

Future<(EmbedRecorder, PlaybackRegistry)> _pump(
  WidgetTester tester,
  List<PlayableVideo> videos, {
  Size size = const Size(393, 852),
  double textScale = 1,
  Locale locale = const Locale('en'),
}) async {
  final h = await Harness.create(
    session: Fx.childSession(),
    prefs: onboardedPrefs,
  );
  final embeds = EmbedRecorder();
  final players = PlaybackRegistry();
  await pumpScreen(
    tester,
    Scaffold(
      body: ShortsPlayerPager(videos: videos, onToggleMute: () {}),
    ),
    overrides: [
      ...h.overrides,
      youtubeEmbedBuilderProvider.overrideWithValue(embeds.build),
      videoPlaybackControllerFactoryProvider.overrideWithValue(players.create),
    ],
    size: size,
    textScale: textScale,
    locale: locale,
  );
  return (embeds, players);
}

Finder get _toggle => find.byKey(const Key('videos.shorts.more'));
Finder get _description => find.byKey(const Key('videos.shorts.description'));
Finder get _pager => find.byKey(const Key('videos.shorts.pager'));

int? _maxLines(WidgetTester tester) =>
    tester.widget<Text>(_description).maxLines;

double _page(WidgetTester tester) =>
    tester.widget<PageView>(_pager).controller!.page!;

ScrollPosition _detailsPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('videos.shorts.details')),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

void main() {
  group('Show more / Show less', () {
    testWidgets('1. a description that fits offers no toggle', (tester) async {
      await _pump(tester, [
        _stream('a', _a, description: 'Light bends in raindrops.'),
      ]);
      expect(find.text('Light bends in raindrops.'), findsOneWidget);
      expect(_toggle, findsNothing);
      expect(find.text('Show more'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('2. a long description starts collapsed to two lines', (
      tester,
    ) async {
      await _pump(tester, [_stream('a', _a, description: _long)]);
      expect(_maxLines(tester), kShortsCollapsedDescriptionLines);
      expect(find.text('Show more'), findsOneWidget);
      final description = tester.getSize(_description);
      // Two lines of body text, not the whole paragraph.
      expect(description.height, lessThan(60));
      // A finger-sized target.
      expect(tester.getSize(_toggle).height, greaterThanOrEqualTo(48));
    });

    testWidgets('3. Show more shows the whole description', (tester) async {
      await _pump(tester, [_stream('a', _a, description: _long)]);
      final collapsed = tester.getSize(_description).height;
      await tester.tap(_toggle);
      await tester.pumpAndSettle();
      expect(_maxLines(tester), isNull);
      expect(tester.getSize(_description).height, greaterThan(collapsed));
      expect(find.text('Show less'), findsOneWidget);
      expect(find.text('Show more'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('4. Show less collapses it again', (tester) async {
      await _pump(tester, [_stream('a', _a, description: _long)]);
      await tester.tap(_toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(_maxLines(tester), kShortsCollapsedDescriptionLines);
      expect(find.text('Show more'), findsOneWidget);
    });

    testWidgets('5. each Short has its own state; leaving one collapses it', (
      tester,
    ) async {
      await _pump(tester, [
        _stream('a', _a, description: _long, title: 'First'),
        _stream('b', _b, description: _long, title: 'Second'),
      ]);
      await tester.tap(_toggle);
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);

      // From the video above the open details (a drag on the open, scrolling
      // details scrolls them instead; see test 8).
      await tester.dragFrom(const Offset(200, 150), const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.text('Second'), findsOneWidget);
      // Opening the first did not open the next one.
      expect(_maxLines(tester), kShortsCollapsedDescriptionLines);
      expect(find.text('Show more'), findsOneWidget);

      await tester.drag(_pager, const Offset(0, 700));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      // Coming back, the first starts collapsed again.
      expect(_maxLines(tester), kShortsCollapsedDescriptionLines);
      expect(find.text('Show more'), findsOneWidget);
    });

    testWidgets('6. tapping the toggle never pauses or changes the video', (
      tester,
    ) async {
      final (_, players) = await _pump(tester, [
        _stream('a', _a, description: _long, title: 'First'),
        _stream('b', _b, description: _long, title: 'Second'),
      ]);
      final first = players.forUrl(_a).single;
      expect(first.isPlaying, isTrue);
      for (var i = 0; i < 3; i++) {
        await tester.tap(_toggle);
        await tester.pumpAndSettle();
      }
      expect(_page(tester), 0);
      expect(first.isPlaying, isTrue);
      expect(find.byKey(const Key('videos.shorts.paused')), findsNothing);
      expect(find.text('First'), findsOneWidget);
    });
  });

  group('Scrolling with the details', () {
    testWidgets('7. a swipe still pages, from the video or the details', (
      tester,
    ) async {
      await _pump(tester, [
        _stream('a', _a, description: _long, title: 'First'),
        _stream('b', _b, description: _long, title: 'Second'),
        _stream('c', _c, description: _long, title: 'Third'),
      ]);
      // Collapsed details never scroll, so a drag that starts on them pages.
      await tester.dragFrom(
        tester.getCenter(_description),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      expect(_page(tester), 1);
      expect(find.text('Second'), findsOneWidget);

      // With the details open, a swipe on the video above them still pages.
      await tester.tap(_toggle);
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(200, 200), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(_page(tester), 2);
      expect(find.text('Third'), findsOneWidget);
    });

    testWidgets(
      '8. open details that overflow scroll on their own, never paging',
      (tester) async {
        await _pump(tester, [
          _stream('a', _a, description: '$_long\n\n$_long\n\n$_long'),
          _stream('b', _b, description: _long, title: 'Second'),
        ], size: const Size(320, 640));
        await tester.tap(_toggle);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final position = _detailsPosition(tester);
        expect(position.maxScrollExtent, greaterThan(0));
        // The open details leave the top half of the video clear.
        final details = tester.getRect(
          find.byKey(const Key('videos.shorts.details')),
        );
        expect(details.top, greaterThan(640 * 0.4));
        // The toggle stays on screen, below the scrolling text.
        final toggle = tester.getRect(_toggle);
        expect(toggle.top, greaterThanOrEqualTo(details.bottom - 0.5));
        expect(toggle.bottom, lessThanOrEqualTo(640));

        await tester.dragFrom(details.center, const Offset(0, -150));
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(0));
        expect(_page(tester), 0);

        // Collapsing scrolls the details back to the top.
        await tester.tap(_toggle);
        await tester.pumpAndSettle();
        expect(_detailsPosition(tester).pixels, 0);
        expect(_page(tester), 0);
      },
    );

    testWidgets('a swipe on a YouTube Short\'s details pages the feed', (
      tester,
    ) async {
      final (embeds, _) = await _pump(tester, [
        _youTube('y1', 'abcdefghi01', description: _long),
        _youTube('y2', 'abcdefghi02', description: _long),
      ]);
      // The details are drawn above the embed's own swipe catcher, so they
      // carry one too.
      expect(
        find.ancestor(
          of: find.byKey(const Key('videos.shorts.title')),
          matching: find.byKey(const Key('videos.shorts.overlaySwipe')),
        ),
        findsOneWidget,
      );
      await tester.flingFrom(
        tester.getCenter(find.byKey(const Key('videos.shorts.title'))),
        const Offset(0, -300),
        1500,
      );
      await tester.pumpAndSettle();
      expect(_page(tester), 1);
      expect(embeds.only().videoId, 'abcdefghi02');
    });

    testWidgets('a hosted stream needs no extra swipe catcher', (tester) async {
      await _pump(tester, [_stream('a', _a, description: _long)]);
      expect(find.byKey(const Key('videos.shorts.overlaySwipe')), findsNothing);
    });
  });

  group('9. English, Hindi and Gujarati', () {
    for (final (code, text, more, less) in [
      ('en', _long, 'Show more', 'Show less'),
      ('hi', _longHi, 'और देखें', 'कम देखें'),
      ('gu', _longGu, 'વધુ જુઓ', 'ઓછું જુઓ'),
    ]) {
      testWidgets('$code: collapses, expands and collapses cleanly', (
        tester,
      ) async {
        await _pump(
          tester,
          [_stream('a', _a, description: text)],
          locale: Locale(code),
          size: const Size(360, 800),
        );
        expect(find.text(text), findsOneWidget);
        expect(find.text(more), findsOneWidget);
        expect(_maxLines(tester), kShortsCollapsedDescriptionLines);
        await tester.tap(_toggle);
        await tester.pumpAndSettle();
        expect(find.text(less), findsOneWidget);
        expect(_maxLines(tester), isNull);
        await tester.tap(_toggle);
        await tester.pumpAndSettle();
        expect(find.text(more), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a single unbroken word never overflows', (tester) async {
      await _pump(tester, [
        _stream(
          'a',
          _a,
          title: 'Supercalifragilistic' * 6,
          description: 'x' * 400,
        ),
      ], size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      expect(find.text('Show more'), findsOneWidget);
      await tester.tap(_toggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('10. Responsive layouts and text scaling', () {
    const sizes = {
      '320x640': Size(320, 640),
      '360x800': Size(360, 800),
      '412x915': Size(412, 915),
      'tablet 800x1280': Size(800, 1280),
      'landscape 740x360': Size(740, 360),
    };
    for (final MapEntry(key: name, value: size) in sizes.entries) {
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final code in ['en', 'hi', 'gu']) {
          testWidgets('$name · ${scale}x · $code', (tester) async {
            final text = switch (code) {
              'hi' => _longHi,
              'gu' => _longGu,
              _ => _long,
            };
            await _pump(
              tester,
              [
                _stream('a', _a, description: '$text\n\n$text'),
                _stream('b', _b, description: text, title: 'Second'),
              ],
              size: size,
              textScale: scale,
              locale: Locale(code),
            );
            expect(tester.takeException(), isNull);

            void checkLayout() {
              final toggle = tester.getRect(_toggle);
              final details = tester.getRect(
                find.byKey(const Key('videos.shorts.details')),
              );
              final progress = tester.getRect(
                find.byKey(const Key('videos.shorts.progress')),
              );
              final mute = tester.getRect(
                find.byKey(const Key('videos.shorts.mute')),
              );
              // Reachable, on screen and finger sized.
              expect(toggle.left, greaterThanOrEqualTo(0));
              expect(toggle.bottom, lessThanOrEqualTo(size.height));
              expect(toggle.height, greaterThanOrEqualTo(48));
              // Neither the details nor the toggle sit under the action
              // column or the progress line.
              for (final rect in [toggle, details]) {
                expect(rect.right, lessThanOrEqualTo(mute.left));
                expect(rect.bottom, lessThanOrEqualTo(progress.top + 0.5));
              }
              // The top of the video stays in view.
              expect(details.top, greaterThan(size.height * 0.35));
            }

            checkLayout();
            await tester.tap(_toggle);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(_toggle, findsOneWidget);
            checkLayout();
          });
        }
      }
    }
  });
}
