import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/diag/video_diag.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/state_views.dart';
import '../../authentication/presentation/session_controller.dart';
import '../data/learning_repository.dart';
import '../data/play_ticket_client.dart' show TicketStop;
import '../data/playback_guard.dart';
import '../data/ticketed_playback.dart';
import '../data/video_feed_repository.dart';
import '../data/youtube_embed_policy.dart';
import 'video_lock_screen.dart';
import 'widgets/ticket_notice.dart';
import 'widgets/video_actions.dart' show askGrownUpThenOpen;

/// What the embed needs from the screen hosting it.
@immutable
class YouTubeEmbedConfig {
  const YouTubeEmbedConfig({
    required this.videoId,
    this.title,
    this.thumbnailUrl,
    required this.onLeaveRequested,
    required this.onForeignVideo,
    required this.onError,
    this.autoplay = false,
    this.muted = false,
    this.onBlocked,
    this.onProgress,
    this.onPlayingChanged,
    this.onEnded,
    this.onVerticalSwipe,
    this.aspectRatio,
    this.overlay,
    this.startAtSeconds = 0,
    this.autoFullScreen = false,
    this.showControls = true,
    this.preload = false,
  });

  /// The approved video; nothing else may play in this embed.
  final String videoId;
  final String? title;
  final String? thumbnailUrl;

  /// A link in the player wants to leave the app (title, logo, related video,
  /// end screen, ad). The screen asks a grown-up first.
  final ValueChanged<Uri> onLeaveRequested;

  /// The player loaded a different video than [videoId] and was reset.
  final VoidCallback onForeignVideo;

  /// A load or playback failure that a retry may fix (offline, hiccup).
  final VoidCallback onError;
  final bool autoplay;

  /// Starts (and stays) muted while true. Changing it mutes or unmutes.
  final bool muted;

  /// YouTube refuses this video for good: the owner disabled embedding, or it
  /// was removed or made private. Retrying will not help. When null, these
  /// are reported through [onError] instead.
  final VoidCallback? onBlocked;

  /// Position and length as the player reports them, for a progress bar.
  /// This is display only and is never sent anywhere as viewing time.
  final void Function(Duration position, Duration duration)? onProgress;
  final ValueChanged<bool>? onPlayingChanged;
  final ValueChanged<Duration>? onEnded;

  /// When set, a vertical fling on the video is handed to the host (the
  /// Shorts feed uses it to change videos) instead of toggling fullscreen.
  /// Taps still reach YouTube's own controls.
  final ValueChanged<double>? onVerticalSwipe;

  /// Shape of the player box. Null keeps YouTube's 16:9. The Shorts feed
  /// passes the screen's own shape so the player fills it; YouTube then fits
  /// the video inside (a portrait Short fills it, a landscape one is
  /// letterboxed by YouTube itself, never cropped).
  final double? aspectRatio;

  /// Drawn above the video. On phones the web view sits in an overlay above
  /// the page, so this is the only way to place widgets on top of it. Empty
  /// areas of the overlay let taps through to YouTube's own controls.
  final Widget? overlay;

  /// Resume point supplied by the backend's Continue Watching history.
  final int startAtSeconds;

  /// Rotating the phone to landscape enters the player's fullscreen (and
  /// rotating back leaves it). Regular videos use it; Shorts never do, they
  /// stay portrait.
  final bool autoFullScreen;

  /// YouTube's own control layer: play bar, captions (CC), settings gear and
  /// fullscreen button. The IFrame API can only hide these together. Shorts
  /// turn it off for a full-screen picture with only the feed's own controls;
  /// every other screen keeps it, captions included. Read once, when the
  /// player is created.
  final bool showControls;

  /// Buffer the video in the background while [autoplay] is false, so it
  /// starts at once when [autoplay] turns true (the next Short in the feed).
  /// See [YouTubeEmbedWarmup]. Read once, when the player is created.
  final bool preload;
}

/// The player commands [YouTubeEmbedWarmup] needs.
abstract interface class YouTubeWarmupPlayer {
  Future<void> unMute();
  Future<void> pauseVideo();
  Future<void> seekTo({required double seconds, bool allowSeekAhead});
}

/// Background buffering for a prepared embed that is not on screen yet.
///
/// The embed loads the video muted (which starts it) and calls [begin]. On
/// the first `playing` state the player is paused, rewound to its start point
/// and given back its sound setting: the stream is buffered, nothing was
/// heard, and the video waits on its first frame. While warming, player
/// states belong to the warm-up and are not reported to the host, so a
/// prepared Short never counts as watched.
///
/// If the Short becomes active before that, [activate] ends the warm-up at
/// once and playback simply continues from the start with its sound.
@visibleForTesting
class YouTubeEmbedWarmup {
  YouTubeEmbedWarmup(this._player, {required this.startAtSeconds});

  final YouTubeWarmupPlayer _player;
  final int startAtSeconds;
  bool _warming = false;

  /// The player is buffering in the background: it must stay muted and its
  /// states must not reach the host.
  bool get warming => _warming;

  /// The muted load has been asked for.
  void begin() => _warming = true;

  /// Feeds a player state. Returns true when the state belongs to the
  /// warm-up and must not be reported.
  bool onState(PlayerState state, {required bool muted}) {
    if (!_warming) return false;
    if (state == PlayerState.playing) {
      _warming = false;
      unawaited(_player.pauseVideo());
      unawaited(
        _player.seekTo(
          seconds: startAtSeconds.toDouble(),
          allowSeekAhead: true,
        ),
      );
      if (!muted) unawaited(_player.unMute());
    }
    return true;
  }

  /// The Short is now the one on screen: stop warming and give back its
  /// sound setting before it plays.
  void activate({required bool muted}) {
    if (!_warming) return;
    _warming = false;
    if (!muted) unawaited(_player.unMute());
  }
}

class _ControllerWarmupPlayer implements YouTubeWarmupPlayer {
  _ControllerWarmupPlayer(this._controller);

  final YoutubePlayerController _controller;

  @override
  Future<void> unMute() => _controller.unMute();

  @override
  Future<void> pauseVideo() => _controller.pauseVideo();

  @override
  Future<void> seekTo({required double seconds, bool allowSeekAhead = false}) =>
      _controller.seekTo(seconds: seconds, allowSeekAhead: allowSeekAhead);
}

typedef YouTubeEmbedBuilder = Widget Function(YouTubeEmbedConfig config);

/// Whether child sessions may construct the embedded YouTube player.
final childYouTubeEmbedEnabledProvider = Provider<bool>((ref) => true);

/// Seam so widget tests can replace the web view with a stand-in.
///
/// In child sessions, unless [childYouTubeEmbedEnabledProvider] is `true`,
/// this returns [ChildYouTubeDisabledView] so [OfficialYouTubeEmbed] and
/// [YoutubePlayerController] are never constructed.
final youtubeEmbedBuilderProvider = Provider<YouTubeEmbedBuilder>((ref) {
  final session = ref.watch(sessionControllerProvider).value;
  final allowChild = ref.watch(childYouTubeEmbedEnabledProvider);
  if (session == null || (session.isChild && !allowChild)) {
    return (config) => ChildYouTubeDisabledView(config: config);
  }
  return (config) => OfficialYouTubeEmbed(config: config);
});

/// Safe explanatory view shown when a child session reaches a YouTube embed
/// while [childYouTubeEmbedEnabledProvider] is `false`.
///
/// There is no per-video request here: video access is a one-time parent
/// permission for the whole feed (`FeedAccessGate`), and YouTube stays off in
/// Child Mode whatever that permission says.
class ChildYouTubeDisabledView extends StatelessWidget {
  const ChildYouTubeDisabledView({this.config, super.key});

  /// The video the child opened (kept so callers need not change).
  final YouTubeEmbedConfig? config;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return Container(
      key: const Key('child.youtube.disabled'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.pause_circle_outline_rounded,
                  size: 32,
                  color: colors.primary,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.childYouTubeDisabledTitle,
                  textAlign: TextAlign.center,
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.childYouTubeDisabledBody,
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The official YouTube IFrame player, unmodified: YouTube's controls,
/// branding, links and ads are all left in place (Shorts hide the control
/// layer through the official `controls=0` parameter; see
/// [YouTubeEmbedConfig.showControls]).
///
/// Two things are added around it. Navigation leaving the player is routed to
/// [YouTubeEmbedConfig.onLeaveRequested] instead of the package default, which
/// would play a tapped related video inside the app. And if the player ever
/// reports a video other than the approved one, it is reset to the approved
/// one. There is no playlist and looping is off, so nothing plays next on its
/// own.
class OfficialYouTubeEmbed extends StatefulWidget {
  const OfficialYouTubeEmbed({required this.config, super.key});

  final YouTubeEmbedConfig config;

  @override
  State<OfficialYouTubeEmbed> createState() => _OfficialYouTubeEmbedState();
}

class _OfficialYouTubeEmbedState extends State<OfficialYouTubeEmbed>
    with WidgetsBindingObserver {
  late final YoutubePlayerParams _params = YoutubePlayerParams(
    showControls: widget.config.showControls,
    showFullscreenButton: widget.config.showControls,
    strictRelatedVideos: true,
    playsInline: true,
  );

  late final YoutubePlayerController _controller;
  late final YouTubeEmbedWarmup _warmup = YouTubeEmbedWarmup(
    _ControllerWarmupPlayer(_controller),
    startAtSeconds: widget.config.startAtSeconds,
  );
  StreamSubscription<YoutubePlayerValue>? _values;
  StreamSubscription<YoutubeVideoState>? _positions;
  bool _pausedByLifecycle = false;
  bool _blockedReported = false;
  bool _endedReported = false;
  bool _startedReported = false;
  bool? _lastReportedPlaying;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = YoutubePlayerController(params: _params);
    vdiag(
      'embed.initState',
      screen: 'embed',
      id: identityHashCode(_controller),
      extra:
          'webview=${identityHashCode(_controller.webViewController)} autoFullScreen=${widget.config.autoFullScreen} overlay=${widget.config.overlay != null}',
    );
    if (!kIsWeb) {
      unawaited(
        _controller.webViewController.setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: _onNavigation,
            onWebResourceError: (error) {
              if (error.isForMainFrame ?? false) widget.config.onError();
            },
          ),
        ),
      );
    }
    _values = _controller.stream.listen(_onValue);
    if (widget.config.onProgress != null) {
      _positions = _controller.videoStateStream.listen(_onPosition);
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    final config = widget.config;
    if (config.preload && !config.autoplay) {
      // Buffer in the background, silently; see YouTubeEmbedWarmup.
      _warmup.begin();
      await _controller.mute();
      if (!mounted) return;
      final start = config.startAtSeconds.toDouble();
      // Loading starts the video: warming, or made active while muting.
      // Made active and then swiped away again while muting: only cue it.
      await (_warmup.warming || widget.config.autoplay
          ? _controller.loadVideoById(
              videoId: config.videoId,
              startSeconds: start,
            )
          : _controller.cueVideoById(
              videoId: config.videoId,
              startSeconds: start,
            ));
      return;
    }
    if (config.muted) await _controller.mute();
    await (config.autoplay
        ? _controller.loadVideoById(
            videoId: config.videoId,
            startSeconds: config.startAtSeconds.toDouble(),
          )
        : _controller.cueVideoById(
            videoId: config.videoId,
            startSeconds: config.startAtSeconds.toDouble(),
          ));
  }

  @override
  void didUpdateWidget(OfficialYouTubeEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A warming player stays muted; the warm-up gives it its sound setting.
    if (oldWidget.config.muted != widget.config.muted && !_warmup.warming) {
      unawaited(
        widget.config.muted ? _controller.mute() : _controller.unMute(),
      );
    }
    if (oldWidget.config.autoplay != widget.config.autoplay) {
      if (widget.config.autoplay) {
        _warmup.activate(muted: widget.config.muted);
      }
      unawaited(
        widget.config.autoplay
            ? _controller.playVideo()
            : _controller.pauseVideo(),
      );
    }
  }

  void _onPosition(YoutubeVideoState state) {
    if (_warmup.warming ||
        _controller.value.playerState != PlayerState.playing) {
      return;
    }
    final duration = _controller.value.metaData.duration;
    widget.config.onProgress?.call(state.position, duration);
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    final decision = decidePlayerNavigation(
      request.url,
      isMainFrame: request.isMainFrame,
      baseUrl: _params.origin ?? _params.host,
    );
    switch (decision) {
      case PlayerNavigation.allow:
        return NavigationDecision.navigate;
      case PlayerNavigation.openOutsideAfterGate:
        widget.config.onLeaveRequested(Uri.parse(request.url));
        return NavigationDecision.prevent;
      case PlayerNavigation.block:
        return NavigationDecision.prevent;
    }
  }

  /// The iframe package only resizes the player to fill the screen; it no
  /// longer rotates the phone. A fullscreen the child asked for with the
  /// player's button (locked) therefore turns the phone landscape, and leaving
  /// it gives rotation back. Fullscreen entered by physically rotating is not
  /// locked, so rotating back still leaves it. Shorts stay portrait.
  bool _orientationLocked = false;

  void _syncOrientation(FullScreenOption option) {
    if (kIsWeb || !widget.config.autoFullScreen) return;
    final wantLandscape = youtubeFullscreenWantsLandscape(option);
    if (wantLandscape == _orientationLocked) return;
    _orientationLocked = wantLandscape;
    unawaited(_applyOrientation(wantLandscape));
  }

  static Future<void> _applyOrientation(bool landscape) async {
    vdiag('systemUi.apply', screen: 'embed', extra: 'landscape=$landscape');
    if (landscape) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(const []);
    }
  }

  PlayerState? _diagState;
  bool? _diagFullscreen;

  void _onValue(YoutubePlayerValue value) {
    if (_diagState != value.playerState ||
        _diagFullscreen != value.fullScreenOption.enabled) {
      _diagState = value.playerState;
      _diagFullscreen = value.fullScreenOption.enabled;
      vdiag(
        'embed.value',
        screen: 'embed',
        id: identityHashCode(_controller),
        extra:
            'player=${value.playerState.name} fullscreen=${value.fullScreenOption.enabled} locked=${value.fullScreenOption.locked} error=${value.error.name}',
      );
    }
    _syncOrientation(value.fullScreenOption);
    // Background buffering of a prepared Short is never reported as play.
    final warming = _warmup.onState(
      value.playerState,
      muted: widget.config.muted,
    );
    final isPlaying = value.playerState == PlayerState.playing;
    if (!warming && _lastReportedPlaying != isPlaying) {
      _lastReportedPlaying = isPlaying;
      widget.config.onPlayingChanged?.call(isPlaying);
    }
    if (!warming &&
        value.playerState == PlayerState.playing &&
        !_startedReported) {
      _startedReported = true;
      widget.config.onProgress?.call(Duration.zero, value.metaData.duration);
    }
    if (!warming && value.playerState == PlayerState.ended && !_endedReported) {
      _endedReported = true;
      widget.config.onEnded?.call(value.metaData.duration);
    }
    if (value.hasError) {
      final onBlocked = widget.config.onBlocked;
      if (onBlocked != null && isPermanentYouTubeError(value.error)) {
        if (!_blockedReported) onBlocked();
        _blockedReported = true;
      } else {
        widget.config.onError();
      }
    }
    final loaded = value.metaData.videoId;
    if (loaded.isNotEmpty && loaded != widget.config.videoId) {
      unawaited(_controller.cueVideoById(videoId: widget.config.videoId));
      widget.config.onForeignVideo();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Like the native player: nothing keeps playing behind another app.
    if (state == AppLifecycleState.resumed) {
      // An autoplaying player that was playing picks up where it paused; a
      // cued one (the classic player screen) waits for the child to press
      // play.
      if (_pausedByLifecycle && widget.config.autoplay) {
        unawaited(_controller.playVideo());
      }
      _pausedByLifecycle = false;
    } else if (!_pausedByLifecycle) {
      final playerState = _controller.value.playerState;
      _pausedByLifecycle =
          playerState == PlayerState.playing ||
          playerState == PlayerState.buffering;
      unawaited(_controller.pauseVideo());
    }
  }

  @override
  void dispose() {
    vdiag(
      'embed.dispose.begin',
      screen: 'embed',
      id: identityHashCode(_controller),
      extra:
          'fullscreen=${_controller.value.fullScreenOption.enabled} orientationLocked=$_orientationLocked',
    );
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_values?.cancel());
    unawaited(_positions?.cancel());
    // Never leave the phone in fullscreen/landscape behind a removed player
    // (allowance ran out, offline pause, navigation).
    if (!kIsWeb && _controller.value.fullScreenOption.enabled) {
      _controller.exitFullScreen();
    }
    if (_orientationLocked) {
      _orientationLocked = false;
      unawaited(_applyOrientation(false));
    }
    unawaited(
      _controller.close().then(
        (_) => vdiag(
          'embed.controller.closed',
          screen: 'embed',
          id: identityHashCode(_controller),
        ),
        onError: (Object e, StackTrace s) => vdiag(
          'embed.controller.closeFailed',
          screen: 'embed',
          id: identityHashCode(_controller),
          error: e,
          stack: s,
        ),
      ),
    );
    vdiag(
      'embed.dispose.end',
      screen: 'embed',
      id: identityHashCode(_controller),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      VideoDiagProbe(name: 'embed.youtubePlayer', child: _buildPlayer(context));

  Widget _buildPlayer(BuildContext context) {
    final config = widget.config;
    final onSwipe = config.onVerticalSwipe;
    final overlay = config.overlay;
    final aspectRatio = config.aspectRatio ?? 16 / 9;
    if (onSwipe == null && overlay == null) {
      return YoutubePlayer(
        controller: _controller,
        autoFullScreen: config.autoFullScreen,
        aspectRatio: aspectRatio,
      );
    }
    // On phones the web view lives in an overlay above the page, so a swipe
    // on the video would never reach the feed, and page widgets would sit
    // underneath it. Both go in the player's own controls layer instead. The
    // swipe catcher is translucent and only claims vertical drags, so taps
    // still reach YouTube's controls, ads and links.
    return YoutubePlayer(
      controller: _controller,
      autoFullScreen: config.autoFullScreen,
      aspectRatio: aspectRatio,
      backgroundColor: Colors.black,
      enableFullScreenOnVerticalDrag: onSwipe == null,
      controlsBuilder: (context, isFullscreen) => isFullscreen
          ? const SizedBox.shrink()
          : Stack(
              fit: StackFit.expand,
              children: [
                if (onSwipe != null)
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onVerticalDragEnd: (details) =>
                        onSwipe(details.primaryVelocity ?? 0),
                  ),
                ?overlay,
              ],
            ),
    );
  }
}

/// Whether a fullscreen state should turn the phone landscape: only a
/// fullscreen the child asked for with the player's button (locked). One that
/// came from physically rotating is not locked and must follow the phone.
@visibleForTesting
bool youtubeFullscreenWantsLandscape(FullScreenOption option) =>
    option.enabled && option.locked;

/// YouTube errors no retry can fix: embedding disabled by the owner, or the
/// video removed or made private.
bool isPermanentYouTubeError(YoutubeError error) => switch (error) {
  YoutubeError.notEmbeddable ||
  YoutubeError.sameAsNotEmbeddable ||
  YoutubeError.sameAsNotEmbeddable2 ||
  YoutubeError.videoNotFound ||
  YoutubeError.cannotFindVideo => true,
  _ => false,
};

/// Plays one YouTube video in the official player: either one the server
/// approved for the video feed, or one an administrator curated for Learn &
/// Watch.
class YouTubePlayerScreen extends ConsumerStatefulWidget {
  /// A feed video. It has a server-side video row, so it can be reported.
  YouTubePlayerScreen({required FeedVideo video, super.key})
    : title = video.title,
      thumbnailUrl = video.thumbnailUrl,
      youtubeVideoId = video.isYouTube ? video.youtubeVideoId : null,
      reportVideoId = video.id,
      startAtSeconds = video.resumePositionSeconds,
      isCurated = false;

  /// A curated Learn & Watch link. It is metered through the catalogue video
  /// the server matched (`metered_video_id`), exactly like a feed video:
  /// progress reports (or play tickets) charge video time and keep history.
  /// The server sends no playable link for an item it cannot meter.
  YouTubePlayerScreen.curated({required LearningItem item, super.key})
    : title = item.title,
      thumbnailUrl = item.thumbnailUrl,
      youtubeVideoId = item.isYouTubeEmbeddable ? item.youtubeVideoId : null,
      reportVideoId = item.meteredVideoId,
      startAtSeconds = 0,
      isCurated = true;

  final String title;
  final String? thumbnailUrl;

  /// Opened from Learn & Watch (titles the page accordingly).
  final bool isCurated;

  /// Null when there is nothing the embed may play; the screen says so.
  final String? youtubeVideoId;

  /// The server's video id for the report form, when there is one.
  final String? reportVideoId;
  final int startAtSeconds;

  @override
  ConsumerState<YouTubePlayerScreen> createState() =>
      _YouTubePlayerScreenState();
}

class _YouTubePlayerScreenState extends ConsumerState<YouTubePlayerScreen>
    with WidgetsBindingObserver {
  bool _failed = false;
  bool _allowanceExhausted = false;

  /// Progress reports kept failing: the embed is removed (so nothing plays)
  /// until the server answers again. Unverified playback is never free.
  bool _offline = false;

  /// The server requires play tickets and this build does not use them
  /// (409 `play_ticket_required`). Set together with [_offline] so every
  /// "stop playback" check applies; there is no retry, only an app update.
  bool _updateRequired = false;
  PlaybackGuard get _guard => ref.read(playbackGuardProvider);
  bool _leaving = false;
  DateTime _lastProgressSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _lastPosition = Duration.zero;

  /// Bumped on retry so the embed (and its web view) is built afresh.
  int _attempt = 0;

  /// Play tickets (D6), when the build enables them; otherwise legacy.
  late final TicketedPlayback _tickets = ticketedPlaybackFor(
    ref,
    metered: widget.reportVideoId != null,
    onChanged: _onTicketChanged,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _startTicket());
  }

  void _startTicket() {
    final id = widget.reportVideoId;
    if (mounted && id != null && _tickets.handles) {
      unawaited(_tickets.begin(id));
    }
  }

  void _onTicketChanged() {
    if (!mounted) return;
    if (_tickets.stopReason == TicketStop.exhausted) {
      _stopForExhaustedAllowance();
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tickets.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_tickets.handles) {
      // Ticket mode: leaving the foreground pauses the heartbeats (the embed
      // pauses itself); playing again resumes them through onPlayingChanged.
      if (state != AppLifecycleState.resumed) {
        _tickets.report(_lastPosition, isPlaying: false);
      }
      return;
    }
    // The embed pauses itself in the background. On return, ask the server
    // again (a paused report is free) so a lock that happened meanwhile shows.
    if (state == AppLifecycleState.resumed && !_allowanceExhausted) {
      _sendProgress(_lastPosition, force: true, isPlaying: false);
    }
  }

  void _retry() {
    if (_tickets.phase == TicketPhase.stopped) {
      // A fresh ticket; never a fall back to the legacy path.
      _tickets.reset();
      setState(() => _attempt++);
      _startTicket();
      return;
    }
    if (_offline) {
      unawaited(_retryOnline());
      return;
    }
    setState(() {
      _failed = false;
      _attempt++;
    });
  }

  Future<void> _retryOnline() async {
    final videoId = widget.reportVideoId;
    if (videoId == null) return;
    final report = await _guard.report(
      () => ref
          .read(videoFeedRepositoryProvider)
          .recordProgress(videoId, _lastPosition.inSeconds, isPlaying: false),
    );
    if (!mounted) return;
    if (report.verdict == PlaybackVerdict.ok) {
      setState(() {
        _offline = false;
        _attempt++;
      });
    } else {
      _apply(report);
    }
  }

  void _apply(PlaybackReport report) {
    if (!mounted) return;
    switch (report.verdict) {
      case PlaybackVerdict.ok:
        break;
      case PlaybackVerdict.exhausted:
        _stopForExhaustedAllowance();
      case PlaybackVerdict.updateRequired:
        setState(() => _offline = _updateRequired = true);
      case PlaybackVerdict.offline:
      case PlaybackVerdict.signedOut:
        if (!_offline) setState(() => _offline = true);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // Several navigation events can arrive for one tap; the shared gate asks
  // once.
  Future<void> _leave(Uri uri) => askGrownUpThenOpen(context, ref, uri);

  void _onForeignVideo() {
    if (mounted) {
      _notify(AppLocalizations.of(context).youtubeOtherVideoBlocked);
    }
  }

  void _onError() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  void _recordProgress(Duration position, Duration duration) {
    _lastPosition = position;
    _sendProgress(position, force: false);
  }

  void _sendProgress(
    Duration position, {
    required bool force,
    bool isPlaying = true,
  }) {
    _lastPosition = position;
    final videoId = widget.reportVideoId;
    if (videoId != null && _tickets.handles) {
      // Ticket mode: heartbeats meter this playback, record_progress never.
      _tickets.report(position, isPlaying: isPlaying);
      return;
    }
    final now = DateTime.now();
    if (videoId == null ||
        (!force &&
            now.difference(_lastProgressSentAt) <
                const Duration(seconds: 10))) {
      return;
    }
    _lastProgressSentAt = now;
    unawaited(
      _guard
          .report(
            () => ref
                .read(videoFeedRepositoryProvider)
                .recordProgress(
                  videoId,
                  position.inSeconds,
                  isPlaying: isPlaying,
                ),
          )
          .then(_apply),
    );
  }

  void _stopForExhaustedAllowance() {
    if (!mounted || _allowanceExhausted) return;
    setState(() => _allowanceExhausted = true);
    unawaited(showVideoLockScreen(context));
  }

  Future<void> _leaveRoute() async {
    if (_leaving) return;
    final navigator = Navigator.of(context);
    if (!navigator.canPop()) return;
    setState(() => _leaving = true);
    final videoId = widget.reportVideoId;
    if (videoId != null && _tickets.handles) {
      await _tickets.finish(_lastPosition);
    } else if (videoId != null) {
      try {
        await ref
            .read(videoFeedRepositoryProvider)
            .recordProgress(videoId, _lastPosition.inSeconds, isPlaying: false);
      } on Object {
        // The route should still close if the final heartbeat cannot be sent.
      }
    }
    if (mounted) navigator.pop();
  }

  Future<void> _report(String videoId) async {
    final sent = await showVideoReportDialog(context, videoId);
    if (!mounted || sent == null) return;
    final l10n = AppLocalizations.of(context);
    _notify(sent ? l10n.videoReportSent : l10n.videoReportFailed);
    // The reported video is now hidden from the feed; leave the player.
    if (sent) unawaited(Navigator.of(context).maybePop());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final videoId = widget.youtubeVideoId;
    final reportVideoId = widget.reportVideoId;
    final embed = ref.watch(youtubeEmbedBuilderProvider);
    final ticketMessage = ticketNotice(l10n, _tickets);

    return PopScope(
      canPop: reportVideoId == null || _leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && reportVideoId != null) unawaited(_leaveRoute());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.isCurated || reportVideoId == null
                ? l10n.learnTitle
                : l10n.videoFeedTitle,
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: ConstrainedBox(
                  // In landscape the player may use most of the height.
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.8,
                  ),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child:
                        _failed ||
                            videoId == null ||
                            _allowanceExhausted ||
                            _offline ||
                            !_tickets.mayPlay
                        ? ColoredBox(
                            color: colors.surfaceContainerHighest,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              // Scrolls rather than overflowing the 16:9 box
                              // at large text sizes.
                              child: Center(
                                child: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _allowanceExhausted
                                            ? l10n.videoAllowanceLocked
                                            : _updateRequired
                                            ? l10n.videoUpdateRequired
                                            : _offline
                                            ? l10n.videoOfflinePaused
                                            : ticketMessage ??
                                                  l10n.youtubePlayerError,
                                        key: const Key('youtube.error'),
                                        textAlign: TextAlign.center,
                                      ),
                                      // Load failures (offline, embed hiccup) may
                                      // pass; a missing id never will.
                                      if (videoId != null &&
                                          !_allowanceExhausted &&
                                          !_updateRequired &&
                                          !_tickets.waiting &&
                                          (_tickets.phase !=
                                                  TicketPhase.stopped ||
                                              ticketRetryable(_tickets))) ...[
                                        const SizedBox(height: AppSpacing.sm),
                                        SecondaryButton(
                                          key: const Key('youtube.retry'),
                                          dense: true,
                                          label: l10n.videoRetry,
                                          icon: Icons.refresh_rounded,
                                          onPressed: _retry,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        : KeyedSubtree(
                            key: ValueKey(('youtube.embed', _attempt)),
                            child: embed(
                              YouTubeEmbedConfig(
                                videoId: videoId,
                                title: widget.title,
                                thumbnailUrl: widget.thumbnailUrl,
                                onLeaveRequested: _leave,
                                onForeignVideo: _onForeignVideo,
                                onError: _onError,
                                startAtSeconds: widget.startAtSeconds,
                                autoFullScreen: true,
                                onProgress: _recordProgress,
                                onPlayingChanged: (isPlaying) => _sendProgress(
                                  _lastPosition,
                                  force: true,
                                  isPlaying: isPlaying,
                                ),
                                onEnded: (duration) {
                                  _lastPosition = duration;
                                  _tickets.handles
                                      ? unawaited(_tickets.finish(duration))
                                      : _sendProgress(
                                          duration,
                                          force: true,
                                          isPlaying: false,
                                        );
                                },
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(widget.title, style: context.text.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              InlineNotice(
                icon: Icons.info_outline_rounded,
                message: l10n.videoFeedAdsNotice,
              ),
              if (reportVideoId != null) ...[
                const SizedBox(height: AppSpacing.lg),
                SecondaryButton(
                  key: const Key('youtube.report'),
                  label: l10n.videoReport,
                  icon: Icons.flag_outlined,
                  onPressed: () => _report(reportVideoId),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the grown-up report form for a server video row. Resolves `true`
/// when the server accepted the report, `false` when it failed, and `null`
/// when cancelled.
Future<bool?> showVideoReportDialog(BuildContext context, String videoId) =>
    showDialog<bool>(
      context: context,
      builder: (_) => _ReportDialog(videoId: videoId),
    );

/// Grown-up report form. Pops `true` when the server accepted the report,
/// `false` when it failed, and `null` when cancelled.
class _ReportDialog extends ConsumerStatefulWidget {
  const _ReportDialog({required this.videoId});

  final String videoId;

  @override
  ConsumerState<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<_ReportDialog> {
  VideoReportReason? _reason;
  final _details = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(videoFeedRepositoryProvider)
          .report(widget.videoId, reason, details: _details.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException {
      if (mounted) Navigator.pop(context, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      key: const Key('youtube.reportDialog'),
      title: Text(l10n.videoReportTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.videoReportBody),
            const SizedBox(height: AppSpacing.sm),
            RadioGroup<VideoReportReason>(
              groupValue: _reason,
              onChanged: (value) => setState(() => _reason = value),
              child: Column(
                children: [
                  for (final reason in VideoReportReason.values)
                    RadioListTile<VideoReportReason>(
                      key: Key('youtube.reason.${reason.name}'),
                      value: reason,
                      contentPadding: EdgeInsets.zero,
                      title: Text(reportReasonName(l10n, reason)),
                    ),
                ],
              ),
            ),
            TextField(
              controller: _details,
              maxLength: 1000,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(labelText: l10n.videoReportDetails),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: Text(l10n.videoReportCancel),
        ),
        PrimaryButton(
          key: const Key('youtube.reportSend'),
          label: l10n.videoReportSend,
          childSized: true,
          loading: _sending,
          onPressed: _reason == null || _sending ? null : _send,
        ),
      ],
    );
  }
}

String reportReasonName(AppLocalizations l10n, VideoReportReason reason) =>
    switch (reason) {
      VideoReportReason.inappropriate => l10n.videoReportReasonInappropriate,
      VideoReportReason.scary => l10n.videoReportReasonScary,
      VideoReportReason.violent => l10n.videoReportReasonViolent,
      VideoReportReason.misleading => l10n.videoReportReasonMisleading,
      VideoReportReason.advertising => l10n.videoReportReasonAdvertising,
      VideoReportReason.other => l10n.videoReportReasonOther,
    };
