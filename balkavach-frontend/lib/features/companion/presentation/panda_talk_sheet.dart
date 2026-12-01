import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/models/app_assets.dart';
import '../../authentication/presentation/session_controller.dart';
import '../../learning/data/video_feed_repository.dart';
import '../data/companion_chat_repository.dart';
import '../data/panda_access_repository.dart';
import '../data/panda_chat_access_repository.dart';
import '../data/speech_services.dart';
import '../domain/companion_director.dart';
import '../domain/panda_interaction.dart';
import 'panda_character.dart';

/// Small Panda button for the child app bar. Opens the talk panel; takes no
/// room on the screens themselves.
class PandaTalkButton extends ConsumerWidget {
  const PandaTalkButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).value;
    if (session?.isChild != true || session?.childId == null) {
      return const SizedBox.shrink();
    }
    final access = ref.watch(childPandaAccessSettingsProvider);
    if (access.value?.chatEnabled != true) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return Tooltip(
      message: l10n.pandaTalkOpen,
      child: Semantics(
        button: true,
        label: l10n.pandaTalkOpen,
        child: InkResponse(
          key: const Key('panda.talk.open'),
          radius: 28,
          onTap: () => showPandaTalk(context),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.primaryContainer,
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      AppImages.pandaHoodie,
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.mic_rounded,
                      size: 12,
                      color: colors.onPrimary,
                    ),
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

/// Opens Panda's talk panel. Closing it stops listening and speaking.
Future<void> showPandaTalk(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const PandaTalkSheet(),
);

/// Permission explanation is shown once per app run before the system prompt.
bool _micExplainedThisRun = false;

@visibleForTesting
void resetPandaMicExplanation() => _micExplainedThisRun = false;

class PandaTalkSheet extends ConsumerStatefulWidget {
  const PandaTalkSheet({super.key});

  @override
  ConsumerState<PandaTalkSheet> createState() => _PandaTalkSheetState();
}

class _PandaTalkSheetState extends ConsumerState<PandaTalkSheet>
    with WidgetsBindingObserver {
  final _text = TextEditingController();

  /// Keeps the hold-to-talk button's state (which finger is down) across the
  /// re-layout that happens when Panda starts listening.
  final _micHoldKey = GlobalKey(debugLabel: 'panda.talk.micHold');
  bool _greeted = false;
  PandaChatAccessStatus? _chatAccess;
  PandaAccessSettings? _accessSettings;
  bool _accessSettingsLoading = true;
  bool _chatAccessLoading = true;
  bool _requestingChatAccess = false;
  bool _chatAccessFailed = false;

  PandaTalkController get _controller =>
      ref.read(pandaTalkControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.setLanguage(Localizations.localeOf(context).languageCode);
    if (!_greeted) {
      _greeted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_greet());
        // Greys the mic when no parent has agreed; typing always works.
        unawaited(_refreshChatAccess());
        unawaited(_refreshAccessSettings());
      });
    }
  }

  /// The opening line, authored on the device and picked from real state:
  /// sleepy when video time is over, otherwise a hello by name.
  Future<void> _greet() async {
    VideoAllowance? allowance;
    try {
      allowance = await ref
          .read(videoAllowanceProvider.future)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      allowance = null; // unknown: a plain hello, never a guess
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final fullName = ref.read(sessionControllerProvider).value?.user.fullName;
    final name = (fullName ?? '').trim().split(RegExp(r'\s+')).first;
    final event = allowance?.isExhausted == true
        ? CompanionEvent.videoUp
        : name.isNotEmpty
        ? CompanionEvent.greetingNamed
        : CompanionEvent.greeting;
    final director = ref.read(companionDirectorProvider);
    final variant = director.next(event) ?? director.current(event);
    await _controller.greet(
      pandaLine(l10n, event, variant, name: name),
      mood: event == CompanionEvent.videoUp
          ? PandaReplyMood.sleepy
          : PandaReplyMood.happy,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Never listen or talk in the background.
    if (state != AppLifecycleState.resumed) {
      // Android's own microphone prompt makes the app "inactive" while it is
      // shown; stopping then would throw away the answer to that prompt.
      if (state == AppLifecycleState.inactive &&
          ref.read(pandaTalkControllerProvider).phase ==
              PandaPhase.requestingPermission) {
        return;
      }
      unawaited(_controller.stop());
    } else {
      // A parent may have changed the microphone consent meanwhile.
      unawaited(_refreshChatAccess());
      unawaited(_refreshAccessSettings());
    }
  }

  /// Re-reads whether voice is allowed (greys the mic when not), then sets
  /// the recogniser up ahead of the first press. The controller does that
  /// only when voice is allowed and the microphone permission is already
  /// granted: no prompt, no listening.
  Future<void> _refreshVoice() async {
    await _controller.refreshVoiceConsent();
    if (mounted &&
        _chatAccess?.approved == true &&
        _accessSettings?.chatEnabled == true &&
        _accessSettings?.voiceEnabled == true &&
        _accessSettings?.speechRecognitionEnabled == true) {
      unawaited(_controller.warmUp());
    }
  }

  Future<void> _refreshChatAccess() async {
    try {
      final status = await ref
          .read(pandaChatAccessRepositoryProvider)
          .childStatus();
      if (!mounted) return;
      setState(() {
        _chatAccess = status;
        _chatAccessFailed = false;
        _chatAccessLoading = false;
      });
      if (status.approved &&
          _accessSettings?.chatEnabled == true &&
          _accessSettings?.voiceEnabled == true &&
          _accessSettings?.speechRecognitionEnabled == true) {
        unawaited(_refreshVoice());
      }
    } on ApiException {
      if (!mounted) return;
      setState(() {
        _chatAccessFailed = true;
        _chatAccessLoading = false;
      });
    }
  }

  Future<void> _refreshAccessSettings() async {
    try {
      final settings = await ref
          .read(pandaAccessRepositoryProvider)
          .childSettings();
      if (!mounted) return;
      setState(() {
        _accessSettings = settings;
        _accessSettingsLoading = false;
      });
      if (settings.chatEnabled &&
          settings.voiceEnabled &&
          settings.speechRecognitionEnabled &&
          _chatAccess?.approved == true) {
        unawaited(_refreshVoice());
      }
    } on ApiException {
      if (!mounted) return;
      setState(() => _accessSettingsLoading = false);
    }
  }

  Future<void> _requestChatAccess() async {
    setState(() => _requestingChatAccess = true);
    try {
      final status = await ref
          .read(pandaChatAccessRepositoryProvider)
          .requestAccess();
      if (!mounted) return;
      setState(() {
        _chatAccess = status;
        _chatAccessFailed = false;
      });
    } on ApiException {
      if (mounted) setState(() => _chatAccessFailed = true);
    } finally {
      if (mounted) setState(() => _requestingChatAccess = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    super.dispose();
  }

  /// Finger down on the mic button: press and hold to talk.
  ///
  /// Voice must be allowed first (on-device recogniser, or a parent's consent
  /// for the cloud one, and not turned off by a parent): otherwise the child
  /// is never asked for the permission and the mic never opens. The
  /// controller checks that, then [_confirmMic], then opens the mic only if
  /// the button is still held.
  Future<void> _micDown() async {
    final state = ref.read(pandaTalkControllerProvider);
    debugPrint(
      'Panda[trace]: micDown phase=${state.phase.name} busy=${state.busy} chatApproved=${_chatAccess?.approved} voiceAllowed=${state.voiceAllowed}',
    );
    if (_chatAccess?.approved != true ||
        _accessSettings?.chatEnabled != true ||
        _accessSettings?.voiceEnabled != true ||
        _accessSettings?.speechRecognitionEnabled != true) {
      return;
    }
    await _controller.pressMic(confirmMic: _confirmMic);
  }

  /// Explains the microphone once per run, before Android's own prompt.
  Future<bool> _confirmMic() async {
    if (_micExplainedThisRun) return true;
    final granted = await ref.read(speechInputProvider).hasPermission();
    if (!mounted) return false;
    if (!granted) {
      final allow = await _explainMic();
      if (!mounted || allow != true) return false;
    }
    _micExplainedThisRun = true;
    return true;
  }

  /// "Retry" after a refused permission: asks again, without recording.
  Future<void> _retryMicPermission() async {
    final press = _micDown();
    unawaited(_controller.releaseMic());
    await press;
  }

  Future<bool?> _explainMic() {
    final l10n = AppLocalizations.of(context);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('panda.talk.micExplain'),
        icon: const Icon(Icons.mic_rounded),
        title: Text(l10n.pandaMicExplainTitle),
        // On-device recognition keeps the audio on the phone; otherwise the
        // platform service may be Google's and use the internet.
        content: Text(
          ref.read(pandaTalkControllerProvider).onDeviceSpeech == true
              ? l10n.pandaMicExplainBodyOnDevice
              : l10n.pandaMicExplainBody,
        ),
        actions: [
          TextButton(
            key: const Key('panda.talk.micNotNow'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.pandaMicNotNow),
          ),
          FilledButton(
            key: const Key('panda.talk.micAllow'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.pandaMicAllow),
          ),
        ],
      ),
    );
  }

  void _send([String? value]) {
    if (_chatAccess?.approved != true ||
        _accessSettings?.chatEnabled != true ||
        _accessSettings?.textEnabled != true) {
      return;
    }
    final text = (value ?? _text.text).trim();
    if (text.isEmpty) return;
    _text.clear();
    unawaited(_controller.send(text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final state = ref.watch(pandaTalkControllerProvider);
    ref.listen(pandaTalkControllerProvider.select((value) => value.problem), (
      previous,
      next,
    ) {
      if (next == PandaProblem.chatNeedsParent) {
        unawaited(_refreshChatAccess());
      }
    });
    // Keeps the real allowance loaded for the opening line.
    ref.watch(videoAllowanceProvider);
    final media = MediaQuery.of(context);
    final stageWidth = (media.size.height * 0.28 * 512 / 279).clamp(
      200.0,
      560.0,
    );

    final status = switch (state.phase) {
      PandaPhase.idle || PandaPhase.error => l10n.pandaStateIdle,
      PandaPhase.requestingPermission => l10n.pandaStateRequestingPermission,
      PandaPhase.initializing => l10n.pandaStateInitializing,
      PandaPhase.greeting || PandaPhase.speaking => l10n.pandaStateSpeaking,
      PandaPhase.listening => l10n.pandaListeningReleaseToSend,
      PandaPhase.thinking => l10n.pandaStateThinking,
      PandaPhase.happy => l10n.pandaStateHappy,
      PandaPhase.curious => l10n.pandaStateCurious,
      PandaPhase.sleepy => l10n.pandaStateSleepy,
    };
    final problem = switch (state.problem) {
      null => null,
      PandaProblem.micDenied => l10n.pandaErrorMicDenied,
      PandaProblem.micPermanentlyDenied => l10n.pandaErrorMicPermanentlyDenied,
      PandaProblem.micUnavailable => l10n.pandaErrorMicUnavailable,
      PandaProblem.listenLanguageMissing => l10n.pandaListenLanguageMissing,
      PandaProblem.notHeard => l10n.pandaErrorNotHeard,
      PandaProblem.listenTimeout => l10n.pandaErrorListenTimeout,
      PandaProblem.speechFailed => l10n.pandaErrorSpeechFailed,
      PandaProblem.network => l10n.pandaErrorNetwork,
      PandaProblem.busy => l10n.pandaErrorBusy,
      PandaProblem.voiceNeedsParent => l10n.pandaVoiceNeedsParent,
      PandaProblem.voiceTurnedOff => l10n.pandaVoiceTurnedOff,
      PandaProblem.chatNeedsParent => l10n.pandaChatAccessAskChild,
      PandaProblem.chatDisabled => l10n.pandaChatDisabledMessage,
      PandaProblem.textDisabled => l10n.pandaTextDisabledMessage,
      PandaProblem.voiceDisabled => l10n.pandaVoiceDisabledMessage,
      PandaProblem.speechRecognitionDisabled => l10n.pandaSpeechDisabledMessage,
      PandaProblem.holdToTalk => l10n.pandaHoldToTalkHint,
    };
    final chatFeatureEnabled = _accessSettings?.chatEnabled == true;
    final textEnabled = _accessSettings?.textEnabled == true;
    final conversationEnabled = _accessSettings?.voiceEnabled == true;
    final speechRecognitionEnabled =
        _accessSettings?.speechRecognitionEnabled == true;
    final voiceEnabled = conversationEnabled && speechRecognitionEnabled;
    final chatAllowed = _chatAccess?.approved == true && chatFeatureEnabled;
    final childSaid = state.phase == PandaPhase.listening
        ? state.heard
        : state.childText;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          key: const Key('panda.talk.sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.pandaTalkOpen,
                    style: context.text.titleLarge,
                  ),
                ),
                IconButton(
                  key: const Key('panda.talk.close'),
                  tooltip: l10n.pandaTalkClose,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: SizedBox(
                width: stageWidth,
                child: Semantics(
                  button: true,
                  label: '${l10n.pandaName}. ${l10n.pandaMicButton}',
                  child: PandaCharacter(
                    phase: state.phase,
                    lipSync: _controller.lipSync,
                    // Talking is hold-to-talk on the mic button only.
                    onTap: state.busy || !chatAllowed || !voiceEnabled
                        ? null
                        : _controller.showHoldHint,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (state.phase == PandaPhase.listening)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: Icon(Icons.hearing_rounded, color: colors.primary),
                    ),
                  if (state.talking)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: Icon(
                        Icons.volume_up_rounded,
                        color: colors.primary,
                      ),
                    ),
                  Flexible(
                    child: Text(
                      status,
                      key: Key('panda.talk.status.${state.phase.name}'),
                      textAlign: TextAlign.center,
                      style: context.text.titleMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (state.pandaText.isNotEmpty)
              _Bubble(
                key: const Key('panda.talk.reply'),
                label: l10n.pandaName,
                text: state.pandaText,
                fromPanda: true,
              ),
            if (childSaid.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              _Bubble(
                key: const Key('panda.talk.child'),
                label: l10n.pandaYou,
                text: childSaid,
                fromPanda: false,
              ),
            ],
            if (problem != null) ...[
              const SizedBox(height: AppSpacing.sm),
              _Notice(
                key: const Key('panda.talk.problem'),
                text: problem,
                actionLabel: state.problem == PandaProblem.micPermanentlyDenied
                    ? l10n.pandaOpenSettings
                    : _isRetryableSpeechProblem(state.problem)
                    ? l10n.retry
                    : null,
                actionKey: state.problem == PandaProblem.micPermanentlyDenied
                    ? const Key('panda.talk.openSettings')
                    : const Key('panda.talk.retry'),
                onAction: state.problem == PandaProblem.micPermanentlyDenied
                    ? () => unawaited(ref.read(openAppSettingsProvider)())
                    : _isRetryableSpeechProblem(state.problem)
                    ? () => unawaited(_retryMicPermission())
                    : null,
              ),
            ],
            if (state.voiceMissing) ...[
              const SizedBox(height: AppSpacing.sm),
              _Notice(
                key: const Key('panda.talk.voiceMissing'),
                text: l10n.pandaVoiceMissing,
              ),
            ],
            if (!chatAllowed) ...[
              const SizedBox(height: AppSpacing.md),
              if (!chatFeatureEnabled)
                _Notice(text: l10n.pandaChatDisabledMessage)
              else if (_accessSettingsLoading)
                const Center(child: CircularProgressIndicator())
              else
                _ChatAccessPrompt(
                  status: _chatAccess?.status,
                  loading: _chatAccessLoading,
                  requesting: _requestingChatAccess,
                  failed: _chatAccessFailed,
                  onRequest: _requestChatAccess,
                  onRefresh: _refreshChatAccess,
                ),
            ],
            if (chatAllowed && !textEnabled) ...[
              const SizedBox(height: AppSpacing.sm),
              _Notice(text: l10n.pandaTextDisabledMessage),
            ],
            if (chatAllowed && !conversationEnabled) ...[
              const SizedBox(height: AppSpacing.sm),
              _Notice(text: l10n.pandaVoiceDisabledMessage),
            ],
            if (chatAllowed &&
                conversationEnabled &&
                !speechRecognitionEnabled) ...[
              const SizedBox(height: AppSpacing.sm),
              _Notice(text: l10n.pandaSpeechDisabledMessage),
            ],
            if (chatAllowed && textEnabled && !state.busy) ...[
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  for (final s
                      in state.suggestions.isEmpty
                          ? const [
                              PandaSuggestion.mission,
                              PandaSuggestion.joke,
                              PandaSuggestion.fact,
                            ]
                          : state.suggestions)
                    ActionChip(
                      key: Key('panda.talk.suggest.${s.name}'),
                      label: Text(_suggestion(l10n, s)),
                      onPressed: () => _send(_suggestion(l10n, s)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (chatAllowed && textEnabled && state.typing)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('panda.talk.input'),
                        controller: _text,
                        maxLength: 300,
                        enabled: !state.busy,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: InputDecoration(
                          hintText: l10n.pandaTypeHint,
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    IconButton.filled(
                      key: const Key('panda.talk.send'),
                      tooltip: l10n.pandaSend,
                      onPressed: state.busy ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            if (chatAllowed && (textEnabled || voiceEnabled))
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (state.talking || state.busy)
                    OutlinedButton.icon(
                      key: const Key('panda.talk.stop'),
                      onPressed: () => unawaited(_controller.stop()),
                      icon: const Icon(Icons.stop_rounded),
                      label: Text(l10n.pandaStopButton),
                    ),
                  if (voiceEnabled && state.phase != PandaPhase.thinking)
                    HoldToTalkButton(
                      key: _micHoldKey,
                      // While listening the finger is on it; otherwise only
                      // when no turn is in flight.
                      enabled:
                          state.phase == PandaPhase.listening || !state.busy,
                      onHoldStart: () => unawaited(_micDown()),
                      onHoldEnd: () => unawaited(_controller.releaseMic()),
                      onHoldCancel: () => unawaited(_controller.cancelMic()),
                      onHoldInterrupted: () =>
                          unawaited(_controller.cancelMic(interrupted: true)),
                      // Screen readers: the label says what it does and the
                      // hint says how (TalkBack's double-tap-and-hold passes a
                      // real held touch through). A plain double-tap cannot
                      // record; it shows the how-to-talk hint instead.
                      child: Semantics(
                        container: true,
                        button: true,
                        enabled:
                            state.phase == PandaPhase.listening || !state.busy,
                        label: state.phase == PandaPhase.listening
                            ? l10n.pandaSlideToCancel
                            : l10n.pandaHoldToTalk,
                        hint: l10n.pandaHoldToTalkA11yHint,
                        onTap: _controller.showHoldHint,
                        child: ExcludeSemantics(
                          child: FilledButton.icon(
                            key: const Key('panda.talk.mic'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(140, 56),
                              backgroundColor:
                                  state.phase == PandaPhase.listening
                                  ? colors.error
                                  : null,
                            ),
                            // The hold is handled by HoldToTalkButton; a plain tap
                            // does nothing more than the ripple.
                            onPressed:
                                state.phase == PandaPhase.listening ||
                                    !state.busy
                                ? () {}
                                : null,
                            icon: Icon(
                              state.phase == PandaPhase.listening
                                  ? Icons.graphic_eq_rounded
                                  : state.voiceAllowed == false
                                  ? Icons.mic_off_rounded
                                  : Icons.mic_rounded,
                            ),
                            label: Text(
                              state.phase == PandaPhase.listening
                                  ? l10n.pandaSlideToCancel
                                  : l10n.pandaHoldToTalk,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (textEnabled)
                    TextButton.icon(
                      key: const Key('panda.talk.type'),
                      onPressed: _controller.toggleTyping,
                      icon: const Icon(Icons.keyboard_rounded),
                      label: Text(l10n.pandaTypeButton),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

String _suggestion(AppLocalizations l10n, PandaSuggestion s) => switch (s) {
  PandaSuggestion.mission => l10n.pandaSuggestMission,
  PandaSuggestion.video => l10n.pandaSuggestVideo,
  PandaSuggestion.joke => l10n.pandaSuggestJoke,
  PandaSuggestion.fact => l10n.pandaSuggestFact,
  PandaSuggestion.draw => l10n.pandaSuggestDraw,
  PandaSuggestion.stars => l10n.pandaSuggestStars,
  PandaSuggestion.riddle => l10n.pandaSuggestRiddle,
  PandaSuggestion.story => l10n.pandaSuggestStory,
  PandaSuggestion.game => l10n.pandaSuggestGame,
  PandaSuggestion.quiz => l10n.pandaSuggestQuiz,
};

class _ChatAccessPrompt extends StatelessWidget {
  const _ChatAccessPrompt({
    required this.status,
    required this.loading,
    required this.requesting,
    required this.failed,
    required this.onRequest,
    required this.onRefresh,
  });

  final String? status;
  final bool loading;
  final bool requesting;
  final bool failed;
  final VoidCallback onRequest;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final message = loading
        ? l10n.pandaChatAccessChecking
        : failed
        ? l10n.pandaChatAccessRequestFailed
        : switch (status) {
            'pending' => l10n.pandaChatAccessPendingChild,
            'rejected' => l10n.pandaChatAccessRejectedChild,
            'revoked' => l10n.pandaChatAccessRevokedChild,
            _ => l10n.pandaChatAccessAskChild,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.sm),
        if (loading)
          const Center(child: CircularProgressIndicator())
        else if (status == 'pending' && !failed)
          Align(
            alignment: AlignmentDirectional.center,
            child: TextButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.pandaChatAccessCheckAgain),
            ),
          )
        else
          Align(
            alignment: AlignmentDirectional.center,
            child: FilledButton.icon(
              key: const Key('panda.talk.requestAccess'),
              onPressed: requesting
                  ? null
                  : failed
                  ? onRefresh
                  : onRequest,
              icon: requesting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      failed
                          ? Icons.refresh_rounded
                          : Icons.person_add_alt_1_rounded,
                    ),
              label: Text(
                failed
                    ? l10n.pandaChatAccessCheckAgain
                    : l10n.pandaChatAccessRequestButton,
              ),
            ),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.label,
    required this.text,
    required this.fromPanda,
    super.key,
  });

  final String label;
  final String text;
  final bool fromPanda;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: fromPanda ? Alignment.centerLeft : Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fromPanda
                ? colors.primaryContainer.withValues(alpha: 0.35)
                : colors.surfaceContainerHigh,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(fromPanda ? 4 : AppRadius.md),
              topRight: Radius.circular(fromPanda ? AppRadius.md : 4),
              bottomLeft: const Radius.circular(AppRadius.md),
              bottomRight: const Radius.circular(AppRadius.md),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm + 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: context.text.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(text, style: context.text.bodyLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Only a refused permission has a Retry (it asks again). Other speech
/// problems are retried by holding the mic button again: a Retry that opened
/// the mic would be tap-to-talk.
bool _isRetryableSpeechProblem(PandaProblem? problem) =>
    problem == PandaProblem.micDenied;

/// Press and hold to talk.
///
/// Uses raw pointer events (not the gesture arena), so the sheet's scrolling
/// or dragging cannot steal the hold. Calls [onHoldStart] on finger down,
/// [onHoldEnd] when it is lifted, [onHoldCancel] when it slides off the
/// button (beyond a small margin), and [onHoldInterrupted] when the system
/// takes the touch away. Only the first finger counts; the button's area is
/// taken at finger down, so a re-layout under the finger is not a slide-off.
@visibleForTesting
class HoldToTalkButton extends StatefulWidget {
  const HoldToTalkButton({
    required this.enabled,
    required this.onHoldStart,
    required this.onHoldEnd,
    required this.onHoldCancel,
    required this.onHoldInterrupted,
    required this.child,
    super.key,
  });

  /// How far outside the button the finger may drift before it cancels.
  static const slop = 24.0;

  final bool enabled;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;
  final VoidCallback onHoldCancel;
  final VoidCallback onHoldInterrupted;
  final Widget child;

  @override
  State<HoldToTalkButton> createState() => _HoldToTalkButtonState();
}

class _HoldToTalkButtonState extends State<HoldToTalkButton> {
  int? _pointer;
  Rect? _area;

  void _down(PointerDownEvent event) {
    if (!widget.enabled || _pointer != null) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    _pointer = event.pointer;
    _area = (box.localToGlobal(Offset.zero) & box.size).inflate(
      HoldToTalkButton.slop,
    );
    widget.onHoldStart();
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    if (!(_area?.contains(event.position) ?? false)) {
      _reset();
      widget.onHoldCancel();
    }
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _reset();
    widget.onHoldEnd();
  }

  void _cancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _reset();
    widget.onHoldInterrupted();
  }

  void _reset() {
    _pointer = null;
    _area = null;
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _cancel,
    child: widget.child,
  );
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.text,
    this.actionLabel,
    this.actionKey,
    this.onAction,
    super.key,
  });

  final String text;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.tertiaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm + 4),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, color: colors.onTertiaryContainer),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text, style: context.text.bodyMedium)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: AppSpacing.xs),
              TextButton(
                key: actionKey,
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
