import 'package:flutter/foundation.dart';

/// Steps of one voice turn, timed for diagnosing speech latency.
///
/// Only these fixed names and durations are ever logged: never words, audio,
/// names, tokens or anything a child said.
enum PandaPerfEvent {
  press,
  consentPrecheck,
  permission,
  recognizerReady,
  locale,
  consent,
  listening,
  firstPartial,
  release,
  finalResult,
  reply,
  speakRequested,
  firstSpoken,
  cancelled,
  failed,
}

/// Times one voice turn, from the finger going down to Panda's first spoken
/// word, and logs each step as `Panda[perf]: <step> +<total>ms (<step>ms)`.
/// The `press` line also carries `lang=en|hi|gu`, and the `consent` line
/// `mode=onDevice|cloud`, so device runs can be grouped (fixed values only).
///
/// Uses wall-clock [Stopwatch] time on the device. In widget tests the clock
/// is not the fake one, so the numbers there are not real latencies.
class PandaPerf {
  PandaPerf({this.log});

  /// Where lines go; [debugPrint] (looked up at each line) when not given.
  final void Function(String line)? log;
  final Stopwatch _clock = Stopwatch();
  int _lastMs = 0;
  bool _sawPartial = false;

  /// Whether a turn is being timed.
  bool get active => _clock.isRunning;

  /// Starts timing a new turn (the finger went down) in app [language].
  void start({String language = 'en'}) {
    _clock
      ..reset()
      ..start();
    _lastMs = 0;
    _sawPartial = false;
    final lang = const {'en', 'hi', 'gu'}.contains(language) ? language : 'en';
    _emit(PandaPerfEvent.press, ' lang=$lang');
  }

  /// Records a step of the current turn. Ignored when no turn is timed.
  /// [onDevice] tags the recogniser mode (only meaningful on `consent`).
  void mark(PandaPerfEvent event, {bool? onDevice}) {
    if (!_clock.isRunning) return;
    if (event == PandaPerfEvent.firstPartial) {
      if (_sawPartial) return;
      _sawPartial = true;
    }
    _emit(
      event,
      onDevice == null ? '' : ' mode=${onDevice ? 'onDevice' : 'cloud'}',
    );
  }

  /// Records the last step and stops timing.
  void end(PandaPerfEvent event) {
    if (!_clock.isRunning) return;
    _emit(event);
    _clock.stop();
  }

  void _emit(PandaPerfEvent event, [String tag = '']) {
    final total = _clock.elapsedMilliseconds;
    final step = total - _lastMs;
    _lastMs = total;
    final line = 'Panda[perf]: ${event.name} +${total}ms (${step}ms)$tag';
    final sink = log;
    sink == null ? debugPrint(line) : sink(line);
  }
}
