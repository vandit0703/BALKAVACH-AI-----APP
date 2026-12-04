// Background buffering of the next Short (YouTubeEmbedWarmup), verified
// against a recording player. The real web view cannot run in widget tests;
// how the feed hands the flag to the embed is covered in shorts_feed_test.

import 'package:balkavach_app/features/learning/presentation/youtube_player_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

class _RecordingPlayer implements YouTubeWarmupPlayer {
  final calls = <String>[];

  @override
  Future<void> unMute() async => calls.add('unMute');

  @override
  Future<void> pauseVideo() async => calls.add('pause');

  @override
  Future<void> seekTo({
    required double seconds,
    bool allowSeekAhead = false,
  }) async => calls.add('seek:$seconds');
}

void main() {
  late _RecordingPlayer player;

  setUp(() => player = _RecordingPlayer());

  test('not warming until begun: states pass through, nothing is sent', () {
    final warmup = YouTubeEmbedWarmup(player, startAtSeconds: 0);

    expect(warmup.warming, isFalse);
    expect(warmup.onState(PlayerState.playing, muted: false), isFalse);
    warmup.activate(muted: false);
    expect(player.calls, isEmpty);
  });

  test('buffers silently, then waits on the start frame with its sound', () {
    final warmup = YouTubeEmbedWarmup(player, startAtSeconds: 12)..begin();

    // Loading states belong to the warm-up and are not reported.
    expect(warmup.onState(PlayerState.unStarted, muted: false), isTrue);
    expect(warmup.onState(PlayerState.buffering, muted: false), isTrue);
    expect(player.calls, isEmpty);
    expect(warmup.warming, isTrue);

    // First frame: pause, rewind to the start point, give the sound back.
    expect(warmup.onState(PlayerState.playing, muted: false), isTrue);
    expect(player.calls, ['pause', 'seek:12.0', 'unMute']);
    expect(warmup.warming, isFalse);

    // Afterwards (the pause, and real play once on screen) is reported.
    expect(warmup.onState(PlayerState.paused, muted: false), isFalse);
    expect(warmup.onState(PlayerState.playing, muted: false), isFalse);
    expect(player.calls, hasLength(3));
  });

  test('a muted feed stays muted after buffering', () {
    final warmup = YouTubeEmbedWarmup(player, startAtSeconds: 0)..begin();

    warmup.onState(PlayerState.playing, muted: true);

    expect(player.calls, ['pause', 'seek:0.0']);
  });

  test('swiped to while still buffering: plays on with sound, no pause', () {
    final warmup = YouTubeEmbedWarmup(player, startAtSeconds: 0)..begin();
    warmup.onState(PlayerState.buffering, muted: false);

    warmup.activate(muted: false);
    expect(player.calls, ['unMute']);
    expect(warmup.warming, isFalse);

    // Its first frame now is real playback: reported, never paused.
    expect(warmup.onState(PlayerState.playing, muted: false), isFalse);
    expect(player.calls, ['unMute']);
  });

  test('swiped to while buffering in a muted feed stays muted', () {
    final warmup = YouTubeEmbedWarmup(player, startAtSeconds: 0)..begin();

    warmup.activate(muted: true);

    expect(player.calls, isEmpty);
    expect(warmup.warming, isFalse);
  });

  test('activating again after the warm-up sends nothing more', () {
    final warmup = YouTubeEmbedWarmup(player, startAtSeconds: 0)..begin();
    warmup.onState(PlayerState.playing, muted: false);
    player.calls.clear();

    warmup.activate(muted: false);

    expect(player.calls, isEmpty);
  });
}
