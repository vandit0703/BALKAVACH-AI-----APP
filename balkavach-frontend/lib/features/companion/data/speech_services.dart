import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../domain/lip_sync.dart' show SpokenWord;

/// Whether the device can listen right now.
enum SpeechAvailability { ready, denied, permanentlyDenied, unavailable }

/// Why a listen ended without words.
enum SpeechInputError {
  notHeard,
  timeout,
  denied,
  permanentlyDenied,
  engineUnavailable,
  unsupportedLanguage,
  network,
  failed,
}

/// Hold-to-talk speech recognition. One listen at a time, never in the
/// background, and no audio is kept by the app: only the recognised words
/// come back.
abstract class SpeechInput {
  /// Initialises the recogniser. On the first call the system asks the child
  /// (or parent) for microphone permission.
  Future<SpeechAvailability> prepare();

  /// Whether microphone permission was already granted (no prompt shown).
  Future<bool> hasPermission();

  /// Whether the phone has an on-device (offline) recogniser, so audio never
  /// leaves the device. False when unknown: the stricter cloud rules apply.
  Future<bool> onDeviceAvailable();

  /// The best recogniser locale for [languageCode] (`en`, `hi`, `gu`), or
  /// `null` when the device cannot recognise that language.
  Future<String?> localeFor(String languageCode);

  /// Listens once. Exactly one of [onFinal] or [onError] is called.
  ///
  /// [onDevice] asks for the on-device recogniser. Only pass true after
  /// [onDeviceAvailable] said so: the plugin would otherwise fall back to the
  /// cloud recogniser without telling anyone.
  Future<void> listen({
    required String localeId,
    required void Function(String words) onPartial,
    required void Function(String words) onFinal,
    required void Function(SpeechInputError error) onError,
    bool onDevice = false,
  });

  /// Ends listening and keeps what was heard so far.
  Future<void> stop();

  /// Ends listening and discards everything.
  Future<void> cancel();
}

/// How one spoken line ended.
enum SpeakOutcome { completed, interrupted, unsupported, failed }

/// Panda's voice (platform text-to-speech).
abstract class SpeechOutput {
  /// Speaks [text]. Completes when speech ends for any reason.
  ///
  /// [onStart] fires when the engine reports the audio has started, and
  /// [onWord] each time it reports starting a word (with the word's text).
  /// Together they drive Panda's mouth. The platform engines give word
  /// boundaries only: no phonemes and no audio levels. Some engines send no
  /// word callbacks at all; then only [onStart] and completion are real.
  Future<SpeakOutcome> speak(
    String text, {
    required String languageCode,
    void Function()? onStart,
    void Function(SpokenWord word)? onWord,
  });

  Future<void> stop();
}

/// Preferred platform locales, most local first.
const _ttsLocales = {
  'en': ['en-IN', 'en-GB', 'en-US'],
  'hi': ['hi-IN'],
  'gu': ['gu-IN'],
};

class PlatformSpeechInput implements SpeechInput {
  PlatformSpeechInput([SpeechToText? stt]) : _stt = stt ?? SpeechToText();

  final SpeechToText _stt;
  bool _ready = false;

  /// How long the first lookup of the recogniser's languages may take before
  /// the regional default is used (some Android 13+ phones never answer).
  static const localeLookupTimeout = Duration(seconds: 2);

  /// After a lookup answered with an empty list, how long a later press
  /// waits for a fresh lookup (the service may have warmed up meanwhile).
  static const localeRetryTimeout = Duration(milliseconds: 300);

  /// How long one hold may listen, and how long a silence may last before the
  /// recogniser ends on its own. With hold-to-talk the child's release ends
  /// the turn, so a pause must not: the silence window is as long as the
  /// whole listen (it was 3 s, which cut children off mid-sentence while
  /// they were still holding). Letting go still stops at once.
  static const holdListenFor = Duration(seconds: 15);
  static const holdPauseFor = holdListenFor;

  /// The recogniser's languages, once a lookup really answered (never an
  /// empty or failed answer). Cleared whenever the recogniser is set up
  /// again or reports a language problem.
  List<LocaleName>? _knownLocales;

  /// The one lookup in flight. Presses share it instead of starting more.
  Future<List<LocaleName>>? _localesQuery;

  /// Which recogniser set-up [_knownLocales] belongs to.
  int _recognizerGeneration = 0;

  /// A press already had to use the regional default because the lookup did
  /// not answer in time.
  bool _localeFellBack = false;

  /// The one set-up in flight (warm-up and a press share it).
  Future<SpeechAvailability>? _preparing;

  /// Forgets what the previous recogniser said about its languages.
  void _invalidateRecognizer() {
    _recognizerGeneration++;
    _knownLocales = null;
    _localesQuery = null;
    _localeFellBack = false;
  }
  void Function(String)? _onFinal;
  void Function(SpeechInputError)? _onError;
  String _lastWords = '';
  SpeechInputError? _lastError;

  void _finish({String? words, SpeechInputError? error}) {
    final onFinal = _onFinal;
    final onError = _onError;
    _onFinal = null;
    _onError = null;
    _lastError = null;
    if (words != null && words.trim().isNotEmpty) {
      onFinal?.call(words);
    } else if (onFinal != null || onError != null) {
      onError?.call(error ?? SpeechInputError.notHeard);
    }
  }

  /// Bumped by every listen, so a late permission check never ends a newer
  /// listen.
  int _listenToken = 0;

  /// A permission error is being checked against the real permission state;
  /// the plugin's "done" must not end the listen first as "not heard".
  bool _classifying = false;

  void _status(String status) {
    debugPrint(
      'Panda[trace]: stt.status=$status hasWords=${_lastWords.trim().isNotEmpty} lastError=$_lastError',
    );
    if (status == SpeechToText.doneStatus && !_classifying) {
      // Ended without a final result: use what was heard, or the last error
      // reported by the engine (never mask an engine/network error as notHeard).
      _finish(words: _lastWords, error: _lastError);
    }
  }

  void _error(SpeechRecognitionError error) {
    final msg = error.errorMsg;
    debugPrint('Panda: speech error $msg (permanent=${error.permanent})');
    if (msg == 'error_permission' || msg == 'error_insufficient_permissions') {
      // speech_to_text 7.5 marks every Android error "permanent", so that
      // flag says nothing here. Ask Android instead what is really refused.
      unawaited(_reportPermissionError(_listenToken));
      return;
    }
    final kind = switch (msg) {
      'error_no_match' => SpeechInputError.notHeard,
      'error_speech_timeout' => SpeechInputError.timeout,
      'error_language_not_supported' ||
      'error_language_unavailable' => SpeechInputError.unsupportedLanguage,
      'error_network' ||
      'error_network_timeout' ||
      'error_server_disconnected' ||
      'error_server' => SpeechInputError.network,
      'error_not_available' ||
      'error_recognition_not_available' => SpeechInputError.engineUnavailable,
      _ => SpeechInputError.failed,
    };
    if (kind == SpeechInputError.denied ||
        kind == SpeechInputError.permanentlyDenied ||
        kind == SpeechInputError.engineUnavailable) {
      _ready = false;
      _invalidateRecognizer();
    } else if (kind == SpeechInputError.unsupportedLanguage) {
      _invalidateRecognizer(); // the language list was wrong: ask again
    }
    _lastError = kind;
    _finish(error: kind);
  }

  /// ERROR_INSUFFICIENT_PERMISSIONS while listening. It can mean this app's
  /// microphone permission was taken away, or that the phone's speech service
  /// itself (for example the Google app) has no microphone permission; the
  /// app's own settings page only helps in the first case.
  ///
  /// * App still has the permission: the speech service is the problem, so
  ///   the recogniser is reported unavailable (no "open settings").
  /// * App lost it and Android would no longer ask: permanently denied.
  /// * Otherwise (or unknown): denied, and Android may ask again.
  Future<void> _reportPermissionError(int token) async {
    _classifying = true;
    _lastError = SpeechInputError.denied;
    var kind = SpeechInputError.denied;
    try {
      final permitted = await hasPermission();
      if (permitted) {
        kind = SpeechInputError.engineUnavailable;
      } else if (await _micRationale() == false) {
        kind = SpeechInputError.permanentlyDenied;
      }
    } catch (_) {
      kind = SpeechInputError.denied; // unknown: never guess "permanent"
    } finally {
      _classifying = false;
    }
    debugPrint('Panda[trace]: stt.permissionError -> ${kind.name}');
    if (token != _listenToken) return; // a newer listen owns the callbacks
    _ready = false;
    _invalidateRecognizer();
    _lastError = kind;
    _finish(error: kind);
  }

  /// Sets the recogniser up. Concurrent callers (the warm-up when the panel
  /// opens and a press) share one set-up, so the plugin is never initialised
  /// twice at once. Never opens the microphone.
  @override
  Future<SpeechAvailability> prepare() =>
      _preparing ??= _prepare().whenComplete(() => _preparing = null);

  Future<SpeechAvailability> _prepare() async {
    if (!_ready) _invalidateRecognizer(); // a new set-up: old answers expire
    try {
      _ready = await _stt.initialize(onStatus: _status, onError: _error);
    } catch (error) {
      debugPrint('Panda: speech init failed (${error.runtimeType})');
      _ready = false;
    }
    if (_ready) {
      debugPrint('Panda[trace]: stt.prepare ready=true');
      return SpeechAvailability.ready;
    }
    final permitted = await _stt.hasPermission.catchError((_) => false);
    debugPrint('Panda[trace]: stt.prepare ready=false permitted=$permitted');
    if (!permitted) {
      // initialize() has just asked and been refused. If Android would no
      // longer show its prompt ("Don't ask again", or refused twice on
      // Android 11+), only the phone's settings can grant it now.
      final rationale = await _micRationale();
      debugPrint('Panda[trace]: stt.prepare rationale=$rationale');
      return rationale == false
          ? SpeechAvailability.permanentlyDenied
          : SpeechAvailability.denied;
    }
    return SpeechAvailability.unavailable;
  }

  /// Android's "should show permission rationale" for the microphone, right
  /// after a refusal: false means the system prompt will not appear again.
  /// Null when unknown (not Android, or the channel failed).
  static Future<bool?> _micRationale() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<bool>('micPermissionRationale');
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> hasPermission() => _stt.hasPermission.catchError((_) => false);

  static const _channel = MethodChannel('balkavach/speech');

  /// Opens the Android App Info settings screen so a permanently denied
  /// microphone permission can be granted.
  static Future<bool> openAppSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> onDeviceAvailable() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final available =
          await _channel.invokeMethod<bool>('onDeviceAvailable') ?? false;
      debugPrint('Panda[trace]: onDeviceAvailable=$available');
      return available;
    } on Object {
      debugPrint('Panda[trace]: onDeviceAvailable=error(false)');
      return false; // unknown: treat as cloud, which needs a parent's consent
    }
  }

  /// Starts (or joins) the lookup of the recogniser's languages. A real,
  /// non-empty answer is kept for this recogniser set-up; an empty answer,
  /// an error or no answer is never kept.
  Future<List<LocaleName>> _queryLocales() {
    final pending = _localesQuery;
    if (pending != null) return pending;
    final generation = _recognizerGeneration;
    late final Future<List<LocaleName>> query;
    query = Future<List<LocaleName>>.sync(() => _stt.locales())
        .then((list) {
          if (list.isNotEmpty && generation == _recognizerGeneration) {
            _knownLocales = list;
          }
          return list;
        })
        .catchError((_) => <LocaleName>[])
        .whenComplete(() {
          if (identical(_localesQuery, query)) _localesQuery = null;
        });
    return _localesQuery = query;
  }

  @override
  Future<String?> localeFor(String languageCode) async {
    var locales = _knownLocales;
    final cached = locales != null;
    if (locales == null) {
      final joiningStuckLookup = _localeFellBack && _localesQuery != null;
      if (joiningStuckLookup) {
        // An earlier press already waited the full time for this same lookup
        // and used the regional default. Some Android 13+ recognisers never
        // answer at all, so waiting again only delays the microphone; the
        // answer, if it ever comes, is kept for the next press.
        locales = const <LocaleName>[];
      } else {
        final wait = _localeFellBack
            ? localeRetryTimeout
            : localeLookupTimeout;
        locales = await _queryLocales().timeout(
          wait,
          onTimeout: () => <LocaleName>[],
        );
      }
    }
    debugPrint(
      'Panda[trace]: stt.localeFor($languageCode) cached=$cached',
    );
    if (locales.isEmpty) {
      _localeFellBack = true;
      // Some Android devices return an empty locale list until the service
      // warms up; pass the primary regional locale and let the engine confirm.
      final fallback = _ttsLocales[languageCode]?.firstOrNull?.replaceAll(
        '-',
        '_',
      );
      debugPrint(
        'Panda[trace]: stt.localeFor($languageCode) locales=0 fallback=$fallback',
      );
      return fallback;
    }
    String norm(String id) => id.replaceAll('-', '_').toLowerCase();
    final ids = [for (final l in locales) norm(l.localeId)];
    for (final wanted in _ttsLocales[languageCode] ?? const <String>[]) {
      final i = ids.indexOf(norm(wanted));
      if (i >= 0) {
        final chosen = locales[i].localeId;
        debugPrint(
          'Panda[trace]: stt.localeFor($languageCode) locales=${locales.length} chosen=$chosen',
        );
        return chosen;
      }
    }
    final i = ids.indexWhere(
      (id) => id.startsWith('${languageCode}_') || id == languageCode,
    );
    final chosen = i >= 0 ? locales[i].localeId : null;
    debugPrint(
      'Panda[trace]: stt.localeFor($languageCode) locales=${locales.length} chosen=$chosen',
    );
    return chosen;
  }

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String words) onPartial,
    required void Function(String words) onFinal,
    required void Function(SpeechInputError error) onError,
    bool onDevice = false,
  }) async {
    debugPrint(
      'Panda[trace]: stt.listen start locale=$localeId onDevice=$onDevice ready=$_ready wasListening=${_stt.isListening}',
    );
    if (_stt.isListening) {
      await _stt.cancel().catchError((_) {});
    }
    _listenToken++;
    _classifying = false;
    _onFinal = onFinal;
    _onError = onError;
    _lastWords = '';
    _lastError = null;
    if (!_ready) {
      _finish(error: SpeechInputError.engineUnavailable);
      return;
    }
    try {
      await _stt.listen(
        onResult: (SpeechRecognitionResult result) {
          _lastWords = result.recognizedWords;
          if (result.finalResult) {
            _finish(words: result.recognizedWords);
          } else {
            onPartial(result.recognizedWords);
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          listenFor: holdListenFor,
          pauseFor: holdPauseFor,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          onDevice: onDevice,
        ),
      );
    } catch (error) {
      debugPrint('Panda: listen failed (${error.runtimeType})');
      _finish(error: SpeechInputError.failed);
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    _listenToken++;
    _classifying = false;
    _onFinal = null;
    _onError = null;
    _lastError = null;
    try {
      await _stt.cancel();
    } catch (_) {}
  }
}

class PlatformSpeechOutput implements SpeechOutput {
  PlatformSpeechOutput([FlutterTts? tts]) : _tts = tts ?? FlutterTts() {
    _tts
      ..setCompletionHandler(() => _end(SpeakOutcome.completed))
      ..setCancelHandler(() => _end(SpeakOutcome.interrupted))
      ..setErrorHandler((_) => _end(SpeakOutcome.failed))
      ..setStartHandler(() => _onStart?.call())
      ..setProgressHandler(
        (text, start, end, word) =>
            _onWord?.call(SpokenWord(word: word, start: start, end: end)),
      );
  }

  final FlutterTts _tts;
  final _languageReady = <String, String?>{};
  Completer<SpeakOutcome>? _current;
  void Function()? _onStart;
  void Function(SpokenWord word)? _onWord;
  int _speakEpoch = 0;

  void _end(SpeakOutcome outcome) {
    _onStart = null;
    _onWord = null;
    final c = _current;
    _current = null;
    if (c != null && !c.isCompleted) c.complete(outcome);
  }

  Future<String?> _language(String code) async {
    if (_languageReady.containsKey(code)) return _languageReady[code];
    String? found;
    for (final locale in _ttsLocales[code] ?? const <String>[]) {
      try {
        if (await _tts.isLanguageAvailable(locale) == true) {
          found = locale;
          break;
        }
      } catch (_) {}
    }
    return _languageReady[code] = found;
  }

  @override
  Future<SpeakOutcome> speak(
    String text, {
    required String languageCode,
    void Function()? onStart,
    void Function(SpokenWord word)? onWord,
  }) async {
    await stop();
    final epoch = ++_speakEpoch;
    final locale = await _language(languageCode);
    if (epoch != _speakEpoch) return SpeakOutcome.interrupted;
    if (locale == null) return SpeakOutcome.unsupported;
    final completer = _current = Completer<SpeakOutcome>();
    _onStart = onStart;
    _onWord = onWord;
    try {
      await _tts.setLanguage(locale);
      if (epoch != _speakEpoch) {
        _end(SpeakOutcome.interrupted);
        return SpeakOutcome.interrupted;
      }
      await _tts.setSpeechRate(0.45);
      await _tts.setPitch(1.15);
      final started = await _tts.speak(text);
      if (epoch != _speakEpoch) {
        _end(SpeakOutcome.interrupted);
        return SpeakOutcome.interrupted;
      }
      if (started != 1) _end(SpeakOutcome.failed);
    } catch (error) {
      debugPrint('Panda: speak failed (${error.runtimeType})');
      _end(SpeakOutcome.failed);
    }
    return completer.future;
  }

  @override
  Future<void> stop() async {
    final wasActive = _current != null && !(_current!.isCompleted);
    _speakEpoch++;
    _end(SpeakOutcome.interrupted);
    try {
      await _tts.stop();
    } catch (_) {}
    if (wasActive && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // Allow Android's audio focus / TTS engine to release the mic/audio path.
      await Future<void>.delayed(const Duration(milliseconds: 180));
    }
  }
}

final speechInputProvider = Provider<SpeechInput>(
  (ref) => PlatformSpeechInput(),
);

final speechOutputProvider = Provider<SpeechOutput>((ref) {
  final output = PlatformSpeechOutput();
  ref.onDispose(output.stop);
  return output;
});

final openAppSettingsProvider = Provider<Future<bool> Function()>(
  (ref) => PlatformSpeechInput.openAppSettings,
);
