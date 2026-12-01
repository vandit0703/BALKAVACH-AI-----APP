import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../data/companion_chat_repository.dart';
import '../data/speech_services.dart';
import 'lip_sync.dart';
import 'panda_perf.dart';

/// What Panda is doing. Exactly one at a time.
enum PandaPhase {
  idle,
  greeting,
  requestingPermission,
  initializing,
  listening,
  thinking,
  speaking,
  happy,
  curious,
  sleepy,
  error,
}

/// Child-friendly problems Panda can explain.
enum PandaProblem {
  micDenied,
  micPermanentlyDenied,
  micUnavailable,
  listenLanguageMissing,
  notHeard,
  listenTimeout,
  speechFailed,
  network,
  busy,

  /// A parent has not agreed to the microphone (or withdrew it). Typing to
  /// Panda still works.
  voiceNeedsParent,

  /// A parent turned talking to Panda off (applies to every recogniser).
  voiceTurnedOff,

  /// A parent has not approved text chat, or has since revoked it.
  chatNeedsParent,

  chatDisabled,
  textDisabled,
  voiceDisabled,
  speechRecognitionDisabled,

  /// The mic button was tapped or let go before listening began, or the hold
  /// was interrupted: press and hold it while talking.
  holdToTalk,
}

/// Allowed moves. Anything else is ignored, so a late callback can never put
/// Panda in an impossible state (for example speaking while listening).
const pandaTransitions = <PandaPhase, Set<PandaPhase>>{
  PandaPhase.idle: {
    PandaPhase.greeting,
    PandaPhase.requestingPermission,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.thinking,
    PandaPhase.error,
  },
  PandaPhase.greeting: {
    PandaPhase.idle,
    PandaPhase.requestingPermission,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.thinking,
    PandaPhase.happy,
    PandaPhase.curious,
    PandaPhase.sleepy,
    PandaPhase.error,
  },
  PandaPhase.requestingPermission: {
    PandaPhase.idle,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.error,
  },
  PandaPhase.initializing: {
    PandaPhase.idle,
    PandaPhase.listening,
    PandaPhase.error,
  },
  PandaPhase.listening: {
    PandaPhase.idle,
    PandaPhase.thinking,
    PandaPhase.error,
  },
  PandaPhase.thinking: {PandaPhase.idle, PandaPhase.speaking, PandaPhase.error},
  PandaPhase.speaking: {
    PandaPhase.idle,
    PandaPhase.requestingPermission,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.thinking,
    PandaPhase.happy,
    PandaPhase.curious,
    PandaPhase.sleepy,
  },
  PandaPhase.happy: {
    PandaPhase.idle,
    PandaPhase.requestingPermission,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.thinking,
    PandaPhase.error,
  },
  PandaPhase.curious: {
    PandaPhase.idle,
    PandaPhase.requestingPermission,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.thinking,
    PandaPhase.error,
  },
  PandaPhase.sleepy: {
    PandaPhase.idle,
    PandaPhase.requestingPermission,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.thinking,
    PandaPhase.error,
  },
  PandaPhase.error: {
    PandaPhase.idle,
    PandaPhase.requestingPermission,
    PandaPhase.initializing,
    PandaPhase.listening,
    PandaPhase.thinking,
  },
};

@immutable
class PandaTalkState {
  const PandaTalkState({
    this.phase = PandaPhase.idle,
    this.mood = PandaReplyMood.talking,
    this.heard = '',
    this.childText = '',
    this.pandaText = '',
    this.suggestions = const [],
    this.problem,
    this.voiceMissing = false,
    this.typing = false,
    this.spokenWords = 0,
    this.voiceAllowed,
    this.onDeviceSpeech,
  });

  final PandaPhase phase;
  final PandaReplyMood mood;

  /// Live words while listening.
  final String heard;

  /// The last thing the child said or typed. Only kept on screen.
  final String childText;
  final String pandaText;
  final List<PandaSuggestion> suggestions;
  final PandaProblem? problem;

  /// The device has no voice for this language: Panda's line is shown only.
  final bool voiceMissing;

  /// Show the text box (chosen, or because speech is not possible).
  final bool typing;

  /// Words the voice engine has started saying in the current line. Each
  /// increment is a real word boundary and moves Panda's mouth once.
  final int spokenWords;

  /// Whether voice may be used, as last checked: null while unknown.
  /// Anything but true keeps the mic closed. True when no parent turned voice
  /// off and either the phone recognises speech on the device (audio never
  /// leaves it) or a parent agreed to the cloud recogniser.
  final bool? voiceAllowed;

  /// The phone has an on-device recogniser, which is then the one used.
  /// Null while unknown.
  final bool? onDeviceSpeech;

  bool get busy =>
      phase == PandaPhase.requestingPermission ||
      phase == PandaPhase.initializing ||
      phase == PandaPhase.listening ||
      phase == PandaPhase.thinking;

  bool get talking =>
      phase == PandaPhase.speaking || phase == PandaPhase.greeting;

  PandaTalkState copyWith({
    PandaPhase? phase,
    PandaReplyMood? mood,
    String? heard,
    String? childText,
    String? pandaText,
    List<PandaSuggestion>? suggestions,
    PandaProblem? problem,
    bool clearProblem = false,
    bool? voiceMissing,
    bool? typing,
    int? spokenWords,
    bool? voiceAllowed,
    bool clearVoiceAllowed = false,
    bool? onDeviceSpeech,
  }) => PandaTalkState(
    phase: phase ?? this.phase,
    mood: mood ?? this.mood,
    heard: heard ?? this.heard,
    childText: childText ?? this.childText,
    pandaText: pandaText ?? this.pandaText,
    suggestions: suggestions ?? this.suggestions,
    problem: clearProblem ? null : (problem ?? this.problem),
    voiceMissing: voiceMissing ?? this.voiceMissing,
    typing: typing ?? this.typing,
    spokenWords: spokenWords ?? this.spokenWords,
    voiceAllowed: clearVoiceAllowed
        ? null
        : (voiceAllowed ?? this.voiceAllowed),
    onDeviceSpeech: onDeviceSpeech ?? this.onDeviceSpeech,
  );
}

/// Runs one conversation with Panda: listen → think → speak → rest.
///
/// * Only one turn is ever in flight. Every async step carries an epoch; any
///   stop, interrupt or new turn bumps it, so late results are dropped and
///   audio never overlaps.
/// * Every waiting state has a watchdog, so Panda cannot get stuck.
/// * The microphone is used only while the mic button is held (press and
///   hold to talk, let go to send, slide off to cancel).
class PandaTalkController extends Notifier<PandaTalkState> {
  static const listenWatchdog = Duration(seconds: 18);
  static const thinkWatchdog = Duration(seconds: 12);
  static const happyRest = Duration(milliseconds: 2500);

  /// After the button is let go, how long the recogniser may take to hand
  /// back its final words before Panda uses what it heard (or says it heard
  /// nothing). The plugin itself promotes the last partial after 2 s.
  static const releaseWatchdog = Duration(seconds: 4);

  late SpeechInput _input;
  late SpeechOutput _output;
  late CompanionChatRepository _chat;

  /// Panda's mouth. It follows the voice engine's own callbacks and is put at
  /// rest the moment speech stops, for any reason, so audio and animation end
  /// together.
  late final LipSyncController lipSync;

  int _epoch = 0;
  Timer? _watchdog;
  Timer? _rest;
  String _language = 'en';
  String? _followUp;
  final Set<String> _recentContentIds = <String>{};
  bool _speechPrepared = false;
  bool _permanentlyDenied = false;

  /// Hold-to-talk: the mic button is held down right now.
  bool _held = false;

  /// The hold ended by sliding off the button: discard, no hint.
  bool _holdCancelled = false;

  /// A press is between "finger down" and "listening" (consent, permission,
  /// set-up). A second press is ignored meanwhile.
  bool _starting = false;

  /// Final words the recogniser produced on its own while the button was
  /// still held. Sent on release; dropped on cancel.
  String? _pendingFinal;

  /// Which recogniser the current hold listens with.
  bool _listenOnDevice = false;

  /// The panel closed: late async work must not act.
  bool _disposed = false;

  /// The recogniser set-up started ahead of the first press, if running.
  Future<void>? _warming;

  /// Times each voice turn (step names and milliseconds only).
  final _perf = PandaPerf();

  /// Whether microphone permission was permanently denied in this session.
  bool get isMicPermanentlyDenied => _permanentlyDenied;

  @override
  PandaTalkState build() {
    _input = ref.watch(speechInputProvider);
    _output = ref.watch(speechOutputProvider);
    _chat = ref.watch(companionChatRepositoryProvider);
    lipSync = LipSyncController();
    ref.onDispose(() {
      _disposed = true;
      _epoch++;
      _held = false;
      _watchdog?.cancel();
      _rest?.cancel();
      lipSync.dispose();
      unawaited(_input.cancel().catchError((_) {}));
      unawaited(_output.stop());
    });
    return const PandaTalkState();
  }

  /// The app language. Replies, voice and recognition all follow it.
  void setLanguage(String code) =>
      _language = const {'en', 'hi', 'gu'}.contains(code) ? code : 'en';

  bool _go(PandaPhase next) {
    final from = state.phase;
    if (from == next) return true;
    if (!(pandaTransitions[from]?.contains(next) ?? false)) {
      debugPrint('Panda: ignored $from -> $next');
      return false;
    }
    state = state.copyWith(phase: next);
    return true;
  }

  void _arm(Duration after, int epoch, void Function() onTimeout) {
    _watchdog?.cancel();
    _watchdog = Timer(after, () {
      if (epoch == _epoch) onTimeout();
    });
  }

  /// Says the opening line (authored on the device, chosen from real state).
  Future<void> greet(
    String line, {
    PandaReplyMood mood = PandaReplyMood.happy,
  }) async {
    if (state.phase != PandaPhase.idle) return;
    final epoch = ++_epoch;
    state = state.copyWith(pandaText: line, mood: mood);
    _go(PandaPhase.greeting);
    await _say(line, mood, epoch);
  }

  /// Asks the phone which recogniser it has and the server what the parent
  /// decided. Voice is allowed unless a parent turned it off, when either the
  /// recogniser is on-device (no audio leaves the phone, so no grown-up step)
  /// or a parent agreed to the cloud recogniser. Throws [ApiException].
  Future<PandaVoiceConsent> _evaluateVoice() async {
    // Both answers are fresh on every call; asking them side by side saves
    // a platform round trip before the server request leaves.
    final onDeviceAsk = _input.onDeviceAvailable();
    final consent = await _chat.voiceConsentStatus();
    final onDevice = await onDeviceAsk;
    final allowed = !consent.refused && (onDevice || consent.granted);
    debugPrint(
      'Panda[trace]: voiceEval onDevice=$onDevice granted=${consent.granted} refused=${consent.refused} allowed=$allowed',
    );
    state = state.copyWith(onDeviceSpeech: onDevice, voiceAllowed: allowed);
    return consent;
  }

  /// Updates [PandaTalkState.voiceAllowed] quietly (panel opened, app
  /// resumed): no message, never touches the microphone.
  Future<void> refreshVoiceConsent() async {
    try {
      await _evaluateVoice();
    } on ApiException {
      // Unknown stays unknown; the mic tap checks again.
    }
  }

  /// Checks, right before the microphone could open, that voice is allowed
  /// ([_evaluateVoice]). False (with a message, typing shown) when not, or
  /// when the server cannot be asked: the microphone stays closed either way.
  Future<bool> checkVoiceConsent() async {
    if (state.busy) return false;
    final PandaVoiceConsent consent;
    try {
      consent = await _evaluateVoice();
    } on ApiException {
      _fail(PandaProblem.network, typing: true);
      return false;
    }
    final allowed = state.voiceAllowed == true;
    if (!allowed) {
      _fail(
        consent.refused
            ? PandaProblem.voiceTurnedOff
            : PandaProblem.voiceNeedsParent,
        typing: true,
      );
    }
    return allowed;
  }

  /// The child tapped the mic (or Panda). Interrupts Panda if talking.
  /// Voice must be allowed ([checkVoiceConsent]): always re-checked from the
  /// authoritative server source for cloud speech, and checked if unknown or
  /// changed for on-device speech.
  Future<void> startListening({
    bool hold = false,
    bool consentChecked = false,
  }) async {
    if (state.busy) return; // a turn is already in flight
    if (_permanentlyDenied) {
      _fail(PandaProblem.micPermanentlyDenied, typing: true);
      return;
    }
    _rest?.cancel();
    lipSync.cancel(); // the mouth stops with the voice, before anything awaits
    final epoch = ++_epoch;
    await _output.stop();
    if (epoch != _epoch) return;

    // A server answer that passed in this same set-up, with no prompt or
    // dialog shown since. Only then may the check right before the mic opens
    // be skipped: one check per press, never a remembered answer.
    var consentFresh = false;
    if (!consentChecked && state.voiceAllowed != true) {
      // Not known to be allowed: ask before the recogniser is even set up.
      if (!await _consentNow(epoch)) return;
      consentFresh = true;
    }

    // A warm-up started when the panel opened: wait for it rather than set
    // the recogniser up a second time.
    final warming = _warming;
    if (warming != null) {
      await warming;
      if (epoch != _epoch) return;
    }

    if (!_speechPrepared) {
      final hasPerm = await _input.hasPermission();
      if (epoch != _epoch) return;
      if (!hasPerm) {
        // Android may now show its permission prompt: never before voice is
        // known to be allowed, and the answer is stale once a prompt shows.
        if (!consentChecked && !consentFresh && !await _consentNow(epoch)) {
          return;
        }
        consentFresh = false;
      }
      if (!_go(
        hasPerm ? PandaPhase.initializing : PandaPhase.requestingPermission,
      )) {
        return;
      }
      final availability = await _input.prepare();
      if (epoch != _epoch) return;
      if (availability != SpeechAvailability.ready) {
        _speechPrepared = false;
        if (availability == SpeechAvailability.permanentlyDenied) {
          _permanentlyDenied = true;
          _fail(PandaProblem.micPermanentlyDenied, typing: true);
        } else {
          _fail(
            availability == SpeechAvailability.denied
                ? PandaProblem.micDenied
                : PandaProblem.micUnavailable,
            typing: true,
          );
        }
        return;
      }
      _speechPrepared = true;
      _perf.mark(
        hasPerm ? PandaPerfEvent.recognizerReady : PandaPerfEvent.permission,
      );
    } else if (!_go(PandaPhase.initializing)) {
      return;
    }

    final localeId = await _input.localeFor(_language);
    if (epoch != _epoch) return;
    _perf.mark(PandaPerfEvent.locale);
    if (localeId == null) {
      _fail(PandaProblem.listenLanguageMissing, typing: true);
      return;
    }

    // Hold-to-talk: the microphone opens only while the finger is still on
    // the button. Let go (or interrupted) during set-up: nothing is recorded.
    if (hold && !_held) {
      _endUnheldStart();
      return;
    }

    // The check that gates the microphone: fresh from the server, right
    // before it opens, never a remembered answer. It also re-reads whether
    // the recogniser is on-device, so a phone that lost its on-device
    // recogniser never falls back to the cloud one without consent.
    if (!consentFresh && !await _consentNow(epoch)) return;
    final onDevice = state.onDeviceSpeech == true;
    _perf.mark(PandaPerfEvent.consent, onDevice: onDevice);
    if (hold && !_held) {
      _endUnheldStart(); // let go while consent was being checked
      return;
    }

    if (!_go(PandaPhase.listening)) return;
    debugPrint(
      'Panda[trace]: enterListening locale=$localeId onDevice=$onDevice',
    );
    _pendingFinal = null;
    _listenOnDevice = onDevice;
    state = state.copyWith(heard: '', clearProblem: true, spokenWords: 0);
    _arm(listenWatchdog, epoch, () {
      unawaited(_input.cancel().catchError((_) {}));
      _fail(PandaProblem.listenTimeout, typing: true);
    });
    await _input.listen(
      localeId: localeId,
      onPartial: (words) {
        if (epoch == _epoch && state.phase == PandaPhase.listening) {
          _perf.mark(PandaPerfEvent.firstPartial);
          state = state.copyWith(heard: words);
        }
      },
      onFinal: (words) {
        if (epoch != _epoch || state.phase != PandaPhase.listening) return;
        _perf.mark(PandaPerfEvent.finalResult);
        if (hold && _held) {
          // The recogniser ended on its own while the button is still held:
          // keep the words until the child lets go (or slides off).
          _watchdog?.cancel();
          _pendingFinal = words;
          state = state.copyWith(heard: words);
          return;
        }
        unawaited(_respond(words, epoch, voice: true, onDevice: onDevice));
      },
      onError: (error) {
        if (epoch != _epoch || state.phase != PandaPhase.listening) return;
        switch (error) {
          case SpeechInputError.denied:
            _speechPrepared = false;
            _fail(PandaProblem.micDenied, typing: true);
          case SpeechInputError.permanentlyDenied:
            _speechPrepared = false;
            _permanentlyDenied = true;
            _fail(PandaProblem.micPermanentlyDenied, typing: true);
          case SpeechInputError.engineUnavailable:
            _speechPrepared = false;
            _fail(PandaProblem.micUnavailable, typing: true);
          case SpeechInputError.unsupportedLanguage:
            _fail(PandaProblem.listenLanguageMissing, typing: true);
          case SpeechInputError.timeout:
            _fail(PandaProblem.listenTimeout, typing: true);
          case SpeechInputError.network:
            _fail(PandaProblem.network, typing: true);
          case SpeechInputError.notHeard:
            _fail(PandaProblem.notHeard);
          case SpeechInputError.failed:
            _speechPrepared = false;
            _fail(PandaProblem.speechFailed, typing: true);
        }
      },
      // Never retried through the cloud recogniser if this fails: the child
      // is offered typing instead.
      onDevice: onDevice,
    );
    if (epoch == _epoch && state.phase == PandaPhase.listening) {
      _perf.mark(PandaPerfEvent.listening);
    }
    if (!hold) return;
    if (epoch != _epoch) {
      // Cancelled or stopped while the platform was still starting: make
      // sure the recogniser is closed (a cancel sent earlier may have been
      // a no-op on the native side).
      await _input.cancel().catchError((_) {});
      return;
    }
    if (!_held && state.phase == PandaPhase.listening) {
      // Let go while the platform was still starting: stop now.
      await _finishHold(epoch);
    }
  }

  /// The child finished talking early: keep what was heard.
  Future<void> finishListening() async {
    if (state.phase == PandaPhase.listening) await _input.stop();
  }

  /// Hold-to-talk: the finger went down on the mic button.
  ///
  /// Checks voice is allowed, lets [confirmMic] explain the microphone before
  /// the system permission prompt (return false to stay closed), then opens
  /// the microphone only if the button is still held. Repeated or concurrent
  /// presses are ignored while one is in flight.
  Future<void> pressMic({Future<bool> Function()? confirmMic}) async {
    if (_starting || state.busy) return;
    _starting = true;
    _held = true;
    _holdCancelled = false;
    _perf.start(language: _language);
    try {
      if (_permanentlyDenied && await _input.hasPermission()) {
        // Granted in the phone's settings since.
        _permanentlyDenied = false;
        _speechPrepared = false;
      }
      var consentChecked = false;
      if (!_permanentlyDenied) {
        // The consent check that gates the microphone runs in
        // startListening, right before it opens. This earlier one is only
        // needed when a prompt could be shown first (the explanation or
        // Android's permission dialog: never before voice is allowed), or
        // when the last answer was not "allowed" (to say why at once).
        final permitted = await _input.hasPermission();
        if (!permitted || state.voiceAllowed != true) {
          if (!await checkVoiceConsent()) {
            _held = false;
            return;
          }
          consentChecked = true;
          _perf.mark(PandaPerfEvent.consentPrecheck);
        }
        if (confirmMic != null && !await confirmMic()) {
          _held = false;
          if (!state.typing) toggleTyping();
          return;
        }
      }
      await startListening(hold: true, consentChecked: consentChecked);
    } finally {
      _starting = false;
    }
  }

  /// Sets the recogniser up ahead of the first press, so that press does not
  /// wait for it. Only when voice is allowed and the microphone permission is
  /// already granted, so no prompt can appear. Never listens and never opens
  /// the microphone. Shares one set-up with a press that comes meanwhile.
  Future<void> warmUp() =>
      _warming ??= _warmUp().whenComplete(() => _warming = null);

  Future<void> _warmUp() async {
    if (_disposed || _speechPrepared || _permanentlyDenied) return;
    if (_starting || state.busy || state.voiceAllowed != true) return;
    if (!await _input.hasPermission() || _disposed) return;
    final clock = Stopwatch()..start();
    final availability = await _input.prepare();
    if (_disposed || availability != SpeechAvailability.ready) {
      debugPrint('Panda[perf]: warmup notReady ${clock.elapsedMilliseconds}ms');
      return;
    }
    _speechPrepared = true;
    await _input.localeFor(_language);
    debugPrint('Panda[perf]: warmup ready ${clock.elapsedMilliseconds}ms');
  }

  /// Asks the server now whether voice is allowed, for a turn started at
  /// [epoch]. False (with the reason shown) when not, or when it cannot be
  /// asked: the microphone then stays closed.
  Future<bool> _consentNow(int epoch) async {
    final PandaVoiceConsent consent;
    try {
      consent = await _evaluateVoice();
    } on ApiException {
      if (epoch == _epoch) _fail(PandaProblem.network, typing: true);
      return false;
    }
    if (epoch != _epoch) return false;
    if (state.voiceAllowed == true) return true;
    _fail(
      consent.refused
          ? PandaProblem.voiceTurnedOff
          : PandaProblem.voiceNeedsParent,
      typing: true,
    );
    return false;
  }

  /// Hold-to-talk: the finger was lifted from the mic button. Ends the
  /// recording and sends what was heard.
  Future<void> releaseMic() async {
    if (!_held) return;
    _held = false;
    _perf.mark(PandaPerfEvent.release);
    if (state.phase == PandaPhase.listening) await _finishHold(_epoch);
  }

  /// Hold-to-talk: the finger slid off the mic button ([interrupted] false),
  /// or the system took the touch away ([interrupted] true). Whatever was
  /// recorded is discarded and never sent.
  Future<void> cancelMic({bool interrupted = false}) async {
    if (!_held) return;
    _held = false;
    _holdCancelled = !interrupted;
    if (state.phase != PandaPhase.listening) return; // set-up sees the flags
    _perf.end(PandaPerfEvent.cancelled);
    _epoch++;
    _watchdog?.cancel();
    _pendingFinal = null;
    await _input.cancel().catchError((_) {});
    if (interrupted) {
      _fail(PandaProblem.holdToTalk);
    } else {
      _go(PandaPhase.idle);
      state = state.copyWith(heard: '', clearProblem: true);
    }
  }

  /// Shows how to talk (Panda was tapped, or the mic was only tapped).
  void showHoldHint() {
    if (state.busy) return;
    state = state.copyWith(problem: PandaProblem.holdToTalk);
  }

  /// Ends a hold that never reached listening.
  void _endUnheldStart() {
    _watchdog?.cancel();
    final cancelled = _holdCancelled;
    _holdCancelled = false;
    _perf.end(PandaPerfEvent.cancelled);
    if (cancelled) {
      _go(PandaPhase.idle);
      state = state.copyWith(heard: '', clearProblem: true);
    } else {
      _fail(PandaProblem.holdToTalk);
    }
  }

  /// Stops the recogniser after the button was let go and sends its words.
  /// A watchdog makes sure Panda never stays listening if the recogniser
  /// goes quiet after the stop.
  Future<void> _finishHold(int epoch) async {
    final pending = _pendingFinal;
    if (pending != null) {
      _pendingFinal = null;
      // The reply (and Panda speaking it) runs on its own: letting go never
      // waits for Panda to finish talking.
      unawaited(
        _respond(pending, epoch, voice: true, onDevice: _listenOnDevice),
      );
      return;
    }
    _arm(releaseWatchdog, epoch, () {
      if (state.phase != PandaPhase.listening) return;
      final words = state.heard.trim();
      unawaited(_input.cancel().catchError((_) {}));
      if (words.isNotEmpty) _perf.mark(PandaPerfEvent.finalResult);
      if (words.isEmpty) {
        _fail(PandaProblem.notHeard);
      } else {
        unawaited(
          _respond(words, epoch, voice: true, onDevice: _listenOnDevice),
        );
      }
    });
    await _input.stop();
  }

  /// Typed text or a suggestion chip.
  Future<void> send(String text) async {
    if (state.busy) return; // no duplicate turns
    final epoch = ++_epoch;
    _rest?.cancel();
    lipSync.cancel();
    if (state.talking) await _output.stop();
    if (epoch != _epoch) return;
    await _respond(text, epoch);
  }

  Future<void> _respond(
    String raw,
    int epoch, {
    bool voice = false,
    bool onDevice = false,
  }) async {
    final text = raw.trim();
    if (text.isEmpty) {
      _fail(PandaProblem.notHeard);
      return;
    }
    if (!_go(PandaPhase.thinking)) return;
    state = state.copyWith(childText: text, heard: '', clearProblem: true);
    _arm(thinkWatchdog, epoch, () => _fail(PandaProblem.network));
    try {
      final reply = await _chat.chat(
        text: text,
        locale: _language,
        turnId: newTurnId(),
        contextIntent: _followUp,
        voice: voice,
        onDevice: onDevice,
        recentContentIds: _recentContentIds.toList(growable: false),
      );
      if (epoch != _epoch || state.phase != PandaPhase.thinking) return;
      _perf.mark(PandaPerfEvent.reply);
      _watchdog?.cancel();
      _followUp = reply.followUp;
      if (reply.contentId != null) {
        _recentContentIds.add(reply.contentId!);
        if (_recentContentIds.length > 50) {
          _recentContentIds.remove(_recentContentIds.first);
        }
      }
      state = state.copyWith(
        pandaText: reply.text,
        mood: reply.mood,
        suggestions: reply.suggestions,
      );
      _go(PandaPhase.speaking);
      await _say(reply.text, reply.mood, epoch, languageCode: reply.locale);
    } on ApiException catch (error) {
      if (epoch != _epoch) return;
      if (error.code == kPandaVoiceConsentRequired) {
        // Consent was withdrawn: no more listening or speaking this turn.
        state = state.copyWith(voiceAllowed: false);
        lipSync.cancel();
        await _input.cancel().catchError((_) {});
        await _output.stop();
        _fail(PandaProblem.voiceNeedsParent, typing: true);
        return;
      }
      if (error.code == kPandaChatAccessRequired) {
        _fail(PandaProblem.chatNeedsParent);
        return;
      }
      switch (error.code) {
        case 'panda_chat_disabled':
          _fail(PandaProblem.chatDisabled);
          return;
        case 'panda_text_disabled':
          _fail(PandaProblem.textDisabled);
          return;
        case 'panda_voice_disabled':
          _fail(PandaProblem.voiceDisabled);
          return;
        case 'panda_speech_recognition_disabled':
          _fail(PandaProblem.speechRecognitionDisabled);
          return;
      }
      _fail(error.statusCode == 429 ? PandaProblem.busy : PandaProblem.network);
    }
  }

  Future<void> _say(
    String text,
    PandaReplyMood mood,
    int epoch, {
    String? languageCode,
  }) async {
    state = state.copyWith(spokenWords: 0);
    // Longest a line may take before Panda is considered stuck.
    final limit = Duration(
      milliseconds: (4000 + text.length * 120).clamp(4000, 30000),
    );
    _arm(limit, epoch, () {
      lipSync.cancel();
      unawaited(_output.stop());
    });
    lipSync.begin(text);
    _perf.mark(PandaPerfEvent.speakRequested);
    final outcome = await _output.speak(
      text,
      languageCode: languageCode ?? _language,
      onStart: () {
        if (epoch == _epoch && state.talking) {
          _perf.end(PandaPerfEvent.firstSpoken);
          lipSync.audioStarted();
        }
      },
      onWord: (word) {
        if (epoch == _epoch && state.talking) {
          lipSync.wordStarted(word);
          state = state.copyWith(spokenWords: state.spokenWords + 1);
        }
      },
    );
    if (epoch != _epoch) return; // stop() already ended the mouth
    // Only a line that really played to the end closes the mouth gently; a
    // failed, unsupported or interrupted line never moved it (or stops it now).
    outcome == SpeakOutcome.completed ? lipSync.finish() : lipSync.cancel();
    _watchdog?.cancel();
    state = state.copyWith(voiceMissing: outcome == SpeakOutcome.unsupported);
    _restAfter(mood, epoch);
  }

  void _restAfter(PandaReplyMood mood, int epoch) {
    final next = switch (mood) {
      PandaReplyMood.happy => PandaPhase.happy,
      PandaReplyMood.curious => PandaPhase.curious,
      PandaReplyMood.sleepy => PandaPhase.sleepy,
      PandaReplyMood.talking || PandaReplyMood.concerned => PandaPhase.idle,
    };
    _go(next);
    if (next == PandaPhase.happy) {
      _rest?.cancel();
      _rest = Timer(happyRest, () {
        if (epoch == _epoch && state.phase == PandaPhase.happy) {
          _go(PandaPhase.idle);
        }
      });
    }
  }

  void _fail(PandaProblem problem, {bool typing = false}) {
    _perf.end(PandaPerfEvent.failed);
    _watchdog?.cancel();
    _pendingFinal = null;
    lipSync.cancel();
    if (state.phase == PandaPhase.speaking) _go(PandaPhase.idle);
    _go(PandaPhase.error);
    state = state.copyWith(
      problem: problem,
      heard: '',
      typing: typing || state.typing,
    );
  }

  /// Shows or hides the text box.
  void toggleTyping() => state = state.copyWith(typing: !state.typing);

  /// Stops everything at once (Stop button, closing the panel, app paused).
  Future<void> stop() async {
    _perf.end(PandaPerfEvent.cancelled);
    _epoch++;
    _held = false;
    _pendingFinal = null;
    lipSync
        .cancel(); // synchronous: the mouth stops before the voice call returns
    _watchdog?.cancel();
    _rest?.cancel();
    await _input.cancel().catchError((_) {});
    await _output.stop();
    state = state.copyWith(phase: PandaPhase.idle, heard: '', spokenWords: 0);
  }
}

/// One conversation per open panel: closing it disposes the controller,
/// which cancels listening and silences Panda.
final pandaTalkControllerProvider =
    NotifierProvider.autoDispose<PandaTalkController, PandaTalkState>(
      PandaTalkController.new,
    );
