// Talk to Panda: the interaction state machine, speech failures, duplicate
// turns, interruptions, languages, reduced motion and the talk panel.

import 'dart:async';

import 'package:balkavach_app/core/errors/api_exception.dart';
import 'package:balkavach_app/features/companion/data/companion_chat_repository.dart';
import 'package:balkavach_app/features/companion/data/panda_access_repository.dart';
import 'package:balkavach_app/features/companion/data/panda_chat_access_repository.dart';
import 'package:balkavach_app/features/companion/data/speech_services.dart';
import 'package:balkavach_app/features/companion/domain/lip_sync.dart';
import 'package:balkavach_app/features/companion/domain/panda_interaction.dart';
import 'package:balkavach_app/features/companion/domain/panda_performer.dart';
import 'package:balkavach_app/features/companion/domain/viseme.dart';
import 'package:balkavach_app/features/companion/presentation/panda_character.dart';
import 'package:balkavach_app/features/companion/presentation/panda_talk_sheet.dart';
import 'package:balkavach_app/features/learning/data/video_feed_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../helpers/harness.dart';

class FakeInput implements SpeechInput {
  SpeechAvailability availability = SpeechAvailability.ready;
  bool permission = true;

  /// The phone has an on-device recogniser (off by default: the cloud path).
  bool onDevice = false;
  int onDeviceChecks = 0;
  bool? lastListenOnDevice;
  Map<String, String> locales = {'en': 'en_IN', 'hi': 'hi_IN', 'gu': 'gu_IN'};
  int prepares = 0;
  int listens = 0;
  int cancels = 0;
  int stops = 0;
  String? lastLocale;
  void Function(String)? partial;
  void Function(String)? done;
  void Function(SpeechInputError)? failed;

  /// When set, prepare() waits for it (a set-up still in flight).
  Completer<void>? prepareGate;

  @override
  Future<SpeechAvailability> prepare() async {
    prepares++;
    await prepareGate?.future;
    return availability;
  }

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> onDeviceAvailable() async {
    onDeviceChecks++;
    return onDevice;
  }

  @override
  Future<String?> localeFor(String languageCode) async => locales[languageCode];

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String words) onPartial,
    required void Function(String words) onFinal,
    required void Function(SpeechInputError error) onError,
    bool onDevice = false,
  }) async {
    listens++;
    lastLocale = localeId;
    lastListenOnDevice = onDevice;
    partial = onPartial;
    done = onFinal;
    failed = onError;
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> cancel() async => cancels++;
}

class FakeOutput implements SpeechOutput {
  final spoken = <(String, String)>[];
  final supported = {'en', 'hi', 'gu'};
  Completer<SpeakOutcome>? current;
  void Function()? start;
  void Function(SpokenWord word)? word;
  int stops = 0;

  /// When true, lines finish immediately.
  bool instant = false;

  @override
  Future<SpeakOutcome> speak(
    String text, {
    required String languageCode,
    void Function()? onStart,
    void Function(SpokenWord word)? onWord,
  }) {
    spoken.add((text, languageCode));
    if (!supported.contains(languageCode)) {
      return Future.value(SpeakOutcome.unsupported);
    }
    if (instant) return Future.value(SpeakOutcome.completed);
    start = onStart;
    word = onWord;
    return (current = Completer<SpeakOutcome>()).future;
  }

  void finish() {
    final c = current;
    current = null;
    if (c != null && !c.isCompleted) c.complete(SpeakOutcome.completed);
  }

  @override
  Future<void> stop() async {
    stops++;
    final c = current;
    current = null;
    if (c != null && !c.isCompleted) c.complete(SpeakOutcome.interrupted);
  }
}

class FakeChat extends CompanionChatRepository {
  FakeChat() : super(Dio());

  final calls =
      <
        ({
          String text,
          String locale,
          String? context,
          bool voice,
          bool onDevice,
        })
      >[];
  Completer<PandaChatReply>? pending;
  Object? error;
  bool hold = false;

  /// Parental microphone consent as the server reports it.
  bool consent = true;

  /// A parent turned voice off (stops on-device voice too).
  bool refused = false;
  Object? consentError;
  int consentChecks = 0;
  PandaChatReply reply = const PandaChatReply(
    text: 'Why are fish smart? They live in schools! Want another one?',
    locale: 'en',
    mood: PandaReplyMood.happy,
    intent: 'joke',
    followUp: 'joke',
    suggestions: [PandaSuggestion.fact, PandaSuggestion.draw],
  );

  @override
  Future<PandaChatReply> chat({
    required String text,
    required String locale,
    required String turnId,
    String? contextIntent,
    bool voice = false,
    bool onDevice = false,
    List<String> recentContentIds = const [],
  }) async {
    calls.add((
      text: text,
      locale: locale,
      context: contextIntent,
      voice: voice,
      onDevice: onDevice,
    ));
    if (error != null) throw error!;
    if (hold) return (pending = Completer<PandaChatReply>()).future;
    return reply;
  }

  /// Runs after each consent check (lets a test withdraw consent between
  /// two checks).
  void Function(int check)? afterConsentCheck;

  @override
  Future<PandaVoiceConsent> voiceConsentStatus() async {
    consentChecks++;
    if (consentError != null) throw consentError!;
    final result = PandaVoiceConsent(granted: consent, refused: refused);
    afterConsentCheck?.call(consentChecks);
    return result;
  }
}

class FakePandaChatAccessRepository extends PandaChatAccessRepository {
  FakePandaChatAccessRepository() : super(Dio());

  PandaChatAccessStatus access = const PandaChatAccessStatus(
    childId: 'child-1',
    status: 'approved',
  );
  int requests = 0;

  @override
  Future<PandaChatAccessStatus> childStatus() async => access;

  @override
  Future<PandaChatAccessStatus> requestAccess() async {
    requests++;
    access = const PandaChatAccessStatus(childId: 'child-1', status: 'pending');
    return access;
  }
}

class World {
  final input = FakeInput();
  final output = FakeOutput();
  final chat = FakeChat();
  final chatAccess = FakePandaChatAccessRepository();
  final access = _EnabledPandaAccessRepository();

  List<Override> get overrides => [
    speechInputProvider.overrideWithValue(input),
    speechOutputProvider.overrideWithValue(output),
    companionChatRepositoryProvider.overrideWithValue(chat),
    pandaAccessRepositoryProvider.overrideWithValue(access),
  ];

  late ProviderContainer container;

  PandaTalkController get controller =>
      container.read(pandaTalkControllerProvider.notifier);
  PandaTalkState get state => container.read(pandaTalkControllerProvider);

  void start() {
    container = ProviderContainer(overrides: overrides);
    container.listen(pandaTalkControllerProvider, (_, _) {});
  }
}

class _EnabledPandaAccessRepository implements PandaAccessRepository {
  _EnabledPandaAccessRepository();

  PandaAccessSettings settings = const PandaAccessSettings(
    childId: 'child-1',
    chatEnabled: true,
    voiceEnabled: true,
    textEnabled: true,
    speechRecognitionEnabled: true,
  );

  @override
  Future<PandaAccessSettings> childSettings() async => settings;

  @override
  Future<PandaAccessSettings> getSettings(
    String familyId,
    String childId,
  ) async => settings;

  @override
  Future<PandaAccessSettings> update(
    String familyId,
    PandaAccessSettings settings,
  ) async => settings;
}

Future<void> flush(WidgetTester tester) => tester.pump(Duration.zero);

/// Puts a finger down on the mic button and keeps it there. Call `up()` on
/// the result to let go (send), or move it away to cancel.
Future<TestGesture> holdMic(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('panda.talk.mic'))),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return gesture;
}

/// A controller test whose container is disposed (cancelling Panda's timers)
/// before the test framework checks for pending timers.
void pandaTest(
  String name,
  Future<void> Function(WidgetTester tester, World w) body,
) => testWidgets(name, (tester) async {
  final w = World()..start();
  await body(tester, w);
  w.container.dispose();
});

void main() {
  group('transition table', () {
    test('every state can always go back to idle or start over', () {
      for (final phase in PandaPhase.values) {
        if (phase == PandaPhase.idle) continue;
        expect(
          pandaTransitions[phase],
          contains(PandaPhase.idle),
          reason: '$phase',
        );
      }
    });

    test('impossible moves are not allowed', () {
      expect(
        pandaTransitions[PandaPhase.listening],
        isNot(contains(PandaPhase.speaking)),
      );
      expect(
        pandaTransitions[PandaPhase.thinking],
        isNot(contains(PandaPhase.listening)),
      );
      expect(
        pandaTransitions[PandaPhase.idle],
        isNot(contains(PandaPhase.speaking)),
      );
    });
  });

  group('PandaTalkController', () {
    pandaTest('greeting speaks, then Panda rests happy and returns to idle', (
      tester,
      w,
    ) async {
      unawaited(w.controller.greet('Hi Aarav!'));
      await flush(tester);
      expect(w.state.phase, PandaPhase.greeting);
      expect(w.output.spoken.single, ('Hi Aarav!', 'en'));
      w.output.finish();
      await flush(tester);
      expect(w.state.phase, PandaPhase.happy);
      await tester.pump(PandaTalkController.happyRest);
      expect(w.state.phase, PandaPhase.idle);
    });

    pandaTest('a full voice turn: listen, think, speak with word beats, rest', (
      tester,
      w,
    ) async {
      w.chat.reply = const PandaChatReply(
        text: 'Fun fact: an octopus has three hearts!',
        locale: 'en',
        mood: PandaReplyMood.curious,
        intent: 'fact',
        followUp: 'fact',
      );
      unawaited(w.controller.startListening());
      await flush(tester);
      expect(w.state.phase, PandaPhase.listening);
      expect(w.input.lastLocale, 'en_IN');

      w.input.partial!('tell me');
      expect(w.state.heard, 'tell me');

      w.input.done!('tell me a fact');
      await flush(tester);
      expect(w.chat.calls.single.text, 'tell me a fact');
      expect(w.state.phase, PandaPhase.speaking);
      expect(w.state.childText, 'tell me a fact');
      expect(w.state.pandaText, contains('octopus'));

      final onWord = w.output.word!;
      w.output.start!();
      onWord(const SpokenWord(word: 'Fun'));
      onWord(const SpokenWord(word: 'fact'));
      expect(w.state.spokenWords, 2);
      expect(w.controller.lipSync.wordsHeard, 2);

      w.output.finish();
      await flush(tester);
      // A word callback arriving after the line ended moves nothing.
      onWord(const SpokenWord(word: 'late'));
      expect(w.state.spokenWords, 2);
      expect(w.controller.lipSync.isSpeaking, isFalse);
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
      expect(w.state.phase, PandaPhase.curious);

      // "yes" next turn carries the follow-up topic.
      unawaited(w.controller.send('yes'));
      await flush(tester);
      expect(w.chat.calls.last.context, 'fact');
      w.output.finish();
      await flush(tester);
    });

    pandaTest('microphone permission denied: Panda explains, text box opens', (
      tester,
      w,
    ) async {
      w.input.availability = SpeechAvailability.denied;
      await w.controller.startListening();
      expect(w.state.phase, PandaPhase.error);
      expect(w.state.problem, PandaProblem.micDenied);
      expect(w.state.typing, isTrue);
      expect(w.input.listens, 0);
    });

    pandaTest('speech recognition failures', (tester, w) async {
      await w.controller.startListening();
      w.input.failed!(SpeechInputError.notHeard);
      expect(w.state.problem, PandaProblem.notHeard);
      expect(w.state.typing, isFalse);

      await w.controller.startListening();
      expect(w.state.phase, PandaPhase.listening);
      w.input.failed!(SpeechInputError.failed);
      expect(w.state.problem, PandaProblem.speechFailed);
      expect(w.state.typing, isTrue);
      expect(w.chat.calls, isEmpty);
    });

    pandaTest('a device without the language offers typing instead', (
      tester,
      w,
    ) async {
      w.input.locales.remove('gu');
      w.controller.setLanguage('gu');
      await w.controller.startListening();
      expect(w.state.problem, PandaProblem.listenLanguageMissing);
      expect(w.state.typing, isTrue);
      expect(w.input.listens, 0);
    });

    pandaTest('empty or blank input never reaches the server', (
      tester,
      w,
    ) async {
      await w.controller.startListening();
      w.input.done!('   ');
      await flush(tester);
      expect(w.state.problem, PandaProblem.notHeard);
      expect(w.chat.calls, isEmpty);
      await w.controller.send('');
      expect(w.chat.calls, isEmpty);
    });

    pandaTest('listening never gets stuck: the watchdog ends it', (
      tester,
      w,
    ) async {
      await w.controller.startListening();
      await tester.pump(PandaTalkController.listenWatchdog);
      expect(w.state.phase, PandaPhase.error);
      expect(w.state.problem, PandaProblem.listenTimeout);
      expect(w.input.cancels, greaterThan(0));
    });

    pandaTest('duplicate requests: one listen, one chat call per turn', (
      tester,
      w,
    ) async {
      await w.controller.startListening();
      await w.controller.startListening();
      expect(w.input.listens, 1);
      expect(w.input.prepares, 1);

      w.chat.hold = true;
      w.input.done!('joke');
      await flush(tester);
      expect(w.state.phase, PandaPhase.thinking);
      unawaited(w.controller.send('joke'));
      await flush(tester);
      unawaited(w.controller.send('joke'));
      await flush(tester);
      await w.controller.startListening();
      expect(w.chat.calls, hasLength(1));
      expect(w.input.listens, 1);
      w.chat.pending!.complete(w.chat.reply);
      await flush(tester);
      w.output.finish();
      await flush(tester);
    });

    pandaTest('tapping the mic while Panda talks interrupts the voice', (
      tester,
      w,
    ) async {
      unawaited(w.controller.send('joke'));
      await flush(tester);
      expect(w.state.phase, PandaPhase.speaking);

      await w.controller.startListening();
      expect(w.output.stops, greaterThan(0));
      expect(w.state.phase, PandaPhase.listening);
      // The interrupted line ending late changes nothing.
      w.output.finish();
      await flush(tester);
      expect(w.state.phase, PandaPhase.listening);
    });

    pandaTest('Stop silences Panda, cancels listening and drops late replies', (
      tester,
      w,
    ) async {
      w.chat.hold = true;
      unawaited(w.controller.send('joke'));
      await flush(tester);
      expect(w.state.phase, PandaPhase.thinking);
      await w.controller.stop();
      expect(w.state.phase, PandaPhase.idle);
      expect(w.input.cancels, 1);
      w.chat.pending!.complete(w.chat.reply);
      await flush(tester);
      expect(w.state.phase, PandaPhase.idle);
      expect(w.output.spoken, isEmpty);
    });

    pandaTest('network trouble and rate limits get friendly errors', (
      tester,
      w,
    ) async {
      w.chat.error = const NetworkException();
      unawaited(w.controller.send('hello'));
      await flush(tester);
      expect(w.state.problem, PandaProblem.network);

      w.chat.error = const UnknownApiException(message: 'x', statusCode: 429);
      unawaited(w.controller.send('hello'));
      await flush(tester);
      expect(w.state.problem, PandaProblem.busy);
    });

    pandaTest('a reply that never comes ends in an error, not a hang', (
      tester,
      w,
    ) async {
      w.chat.hold = true;
      unawaited(w.controller.send('hello'));
      await flush(tester);
      await tester.pump(PandaTalkController.thinkWatchdog);
      expect(w.state.phase, PandaPhase.error);
      expect(w.state.problem, PandaProblem.network);
      w.chat.pending!.complete(w.chat.reply);
      await flush(tester);
      expect(w.output.spoken, isEmpty);
    });

    for (final code in ['en', 'hi', 'gu']) {
      pandaTest('$code: recognition, request and voice use $code', (
        tester,
        w,
      ) async {
        w.output.instant = true;
        w.controller.setLanguage(code);
        w.chat.reply = PandaChatReply(
          text: 'Hello there!',
          locale: code,
          mood: PandaReplyMood.talking,
          intent: 'greeting',
        );
        await w.controller.startListening();
        expect(w.input.lastLocale, '${code}_IN');
        w.input.done!('hello');
        await flush(tester);
        expect(w.chat.calls.single.locale, code);
        expect(w.output.spoken.single.$2, code);
      });
    }

    pandaTest('spoken reply follows the detected response language', (
      tester,
      w,
    ) async {
      w.output.instant = true;
      w.controller.setLanguage('en');
      w.chat.reply = const PandaChatReply(
        text: 'नमस्ते!',
        locale: 'hi',
        mood: PandaReplyMood.happy,
        intent: 'greeting',
      );
      await w.controller.send('नमस्ते');
      expect(w.chat.calls.single.locale, 'en');
      expect(w.output.spoken.single.$2, 'hi');
    });

    pandaTest('no voice for the language: the line is still shown', (
      tester,
      w,
    ) async {
      w.output.supported.remove('gu');
      w.controller.setLanguage('gu');
      w.chat.reply = const PandaChatReply(
        text: 'A fun fact!',
        locale: 'gu',
        mood: PandaReplyMood.happy,
        intent: 'fact',
      );
      unawaited(w.controller.send('joke'));
      await flush(tester);
      expect(w.state.voiceMissing, isTrue);
      expect(w.state.pandaText, isNotEmpty);
      expect(w.state.phase, PandaPhase.happy);
    });

    pandaTest('sleepy reply leaves Panda sleepy (video time is over)', (
      tester,
      w,
    ) async {
      w.output.instant = true;
      w.chat.reply = const PandaChatReply(
        text: 'Video time is finished for today.',
        locale: 'en',
        mood: PandaReplyMood.sleepy,
        intent: 'video_exhausted',
      );
      unawaited(w.controller.send('more video please'));
      await flush(tester);
      expect(w.state.phase, PandaPhase.sleepy);
    });

    pandaTest('closing the panel cancels listening and silences Panda', (
      tester,
      w,
    ) async {
      await w.controller.startListening();
      w.container.dispose();
      expect(w.input.cancels, greaterThan(0));
      expect(w.output.stops, greaterThan(0));
      w.container = ProviderContainer(); // for the tear-down
    });
  });

  group('parental microphone consent', () {
    pandaTest('without consent the microphone never opens; typing works', (
      tester,
      w,
    ) async {
      w.chat.consent = false;
      await w.controller.startListening();
      await flush(tester);

      expect(w.input.prepares, 0);
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceNeedsParent);
      expect(w.state.voiceAllowed, isFalse);
      expect(w.state.typing, isTrue, reason: 'the text box is offered');

      unawaited(w.controller.send('hello'));
      await flush(tester);
      expect(w.chat.calls.single.voice, isFalse);
      expect(w.state.phase, PandaPhase.speaking);
    });

    pandaTest('when consent cannot be checked the microphone stays closed', (
      tester,
      w,
    ) async {
      w.chat.consentError = const NetworkException();
      await w.controller.startListening();
      await flush(tester);

      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.network);
      expect(w.state.voiceAllowed, isNull);
    });

    pandaTest('consent is checked with the server before listening', (
      tester,
      w,
    ) async {
      unawaited(w.controller.startListening());
      await flush(tester);
      expect(w.chat.consentChecks, 1);
      expect(w.state.phase, PandaPhase.listening);
      w.input.done!('hello panda');
      await flush(tester);
      expect(w.chat.calls.single.voice, isTrue, reason: 'sent as a voice turn');
    });

    pandaTest('a withdrawal refused by the server stops listening and '
        'speaking at once; typing still works', (tester, w) async {
      unawaited(w.controller.startListening());
      await flush(tester);
      w.chat.error = const ForbiddenException(
        message: 'no consent',
        code: kPandaVoiceConsentRequired,
      );
      w.input.done!('hello panda');
      await flush(tester);

      expect(w.state.problem, PandaProblem.voiceNeedsParent);
      expect(w.state.voiceAllowed, isFalse);
      expect(w.input.cancels, greaterThanOrEqualTo(1));
      expect(w.output.stops, greaterThanOrEqualTo(1));
      expect(w.state.typing, isTrue);

      // The next mic tap asks the server again and stays closed.
      w.chat
        ..error = null
        ..consent = false;
      final listensBefore = w.input.listens;
      await w.controller.startListening();
      await flush(tester);
      expect(w.input.listens, listensBefore);

      unawaited(w.controller.send('tell me a joke'));
      await flush(tester);
      expect(w.chat.calls.last.voice, isFalse);
      expect(w.state.pandaText, contains('schools'));
    });
  });

  group('on-device speech (no grown-up step)', () {
    pandaTest('on-device recognition needs no consent record: listens on the '
        'device and sends an on-device voice turn', (tester, w) async {
      w.input.onDevice = true;
      w.chat.consent = false;
      unawaited(w.controller.startListening());
      await flush(tester);

      expect(w.state.problem, isNull);
      expect(w.state.voiceAllowed, isTrue);
      expect(w.state.phase, PandaPhase.listening);
      expect(w.input.lastListenOnDevice, isTrue);
      w.input.done!('hello panda');
      await flush(tester);
      expect(w.chat.calls.single.voice, isTrue);
      expect(w.chat.calls.single.onDevice, isTrue);
    });

    pandaTest('a parent who turned voice off stops on-device voice too; '
        'typing works', (tester, w) async {
      w.input.onDevice = true;
      w.chat
        ..consent = false
        ..refused = true;
      await w.controller.startListening();
      await flush(tester);

      expect(w.input.prepares, 0, reason: 'no permission prompt');
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceTurnedOff);
      expect(w.state.typing, isTrue);
      unawaited(w.controller.send('hello'));
      await flush(tester);
      expect(w.chat.calls.single.voice, isFalse);
    });

    pandaTest('without an on-device recogniser the cloud one is used only '
        'with consent', (tester, w) async {
      w.input.onDevice = false;
      w.chat.consent = true;
      unawaited(w.controller.startListening());
      await flush(tester);
      expect(w.input.lastListenOnDevice, isFalse);
      w.input.done!('hello panda');
      await flush(tester);
      expect(w.chat.calls.single.onDevice, isFalse);
    });

    pandaTest('denied microphone permission: the normal OS flow, then a '
        'friendly message and typing', (tester, w) async {
      w.input
        ..onDevice = true
        ..availability = SpeechAvailability.denied;
      w.chat.consent = false;
      await w.controller.startListening();
      await flush(tester);
      expect(w.input.prepares, 1, reason: 'the system permission is asked');
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.micDenied);
      expect(w.state.typing, isTrue);
    });

    pandaTest('if the on-device recogniser disappears, the mic does not '
        'quietly fall back to the cloud', (tester, w) async {
      w.input.onDevice = true;
      w.chat.consent = false;
      await w.controller.refreshVoiceConsent();
      expect(w.state.voiceAllowed, isTrue);

      w.input.onDevice = false;
      await w.controller.startListening();
      await flush(tester);
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceNeedsParent);
      expect(w.state.voiceAllowed, isFalse);
    });

    pandaTest('an on-device recognition failure offers typing and is not '
        'retried through the cloud', (tester, w) async {
      w.input.onDevice = true;
      w.chat.consent = true; // even with consent, no silent cloud retry
      unawaited(w.controller.startListening());
      await flush(tester);
      w.input.failed!(SpeechInputError.failed);
      await flush(tester);
      expect(w.input.listens, 1);
      expect(w.state.problem, PandaProblem.speechFailed);
      expect(w.state.typing, isTrue);
    });

    pandaTest('the voice session stops cleanly', (tester, w) async {
      w.input.onDevice = true;
      unawaited(w.controller.startListening());
      await flush(tester);
      expect(w.state.phase, PandaPhase.listening);
      await w.controller.stop();
      await flush(tester);
      expect(w.state.phase, PandaPhase.idle);
      expect(w.input.cancels, greaterThan(0));
    });
  });

  test('turn ids are fresh v4 UUIDs', () {
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final ids = {for (var i = 0; i < 50; i++) newTurnId()};
    expect(ids, hasLength(50));
    expect(ids.every(pattern.hasMatch), isTrue);
  });

  test('server replies parse, unknown values fall back safely', () {
    final reply = PandaChatReply.fromJson({
      'reply': 'Hi',
      'locale': 'hi',
      'mood': 'dancing',
      'intent': 'greeting',
      'follow_up': null,
      'safety': 'redirected',
      'suggestions': ['joke', 'unknown'],
    });
    expect(reply.mood, PandaReplyMood.talking);
    expect(reply.redirected, isTrue);
    expect(reply.suggestions, [PandaSuggestion.joke]);
  });

  group('PandaCharacter (layered, lip-synced rig)', () {
    late LipSyncController sync;
    var tick = Duration.zero;

    Future<void> pump(
      WidgetTester tester,
      PandaPhase phase, {
      LipSyncController? lipSync,
      bool settle = false,
    }) => pumpScreen(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            child: PandaCharacter(phase: phase, lipSync: lipSync),
          ),
        ),
      ),
      overrides: const [],
      settle: settle,
    );

    PandaCharacterState rig(WidgetTester tester) =>
        tester.state<PandaCharacterState>(find.byType(PandaCharacter));

    Finder mouth(Viseme v) =>
        find.byKey(ValueKey('panda.rig.viseme.${v.name}'));

    setUp(() {
      tick = Duration.zero;
      sync = LipSyncController(clock: () => tick);
    });
    tearDown(() => sync.dispose());

    testWidgets('the mouth shows the shape the speech engine is on', (
      tester,
    ) async {
      await pump(tester, PandaPhase.speaking, lipSync: sync);
      expect(mouth(Viseme.rest), findsOneWidget);

      sync.begin('mama');
      sync.audioStarted();
      sync.wordStarted(const SpokenWord(word: 'mama'));
      await tester.pump();
      expect(mouth(Viseme.mbp), findsOneWidget);
      // The painter's own mouth moves toward that shape on the next frames.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(rig(tester).performer.viseme, Viseme.mbp);
      expect(rig(tester).performer.mouth.pressed, isTrue);

      tick += const Duration(milliseconds: 80);
      await tester.pump(const Duration(milliseconds: 16));
      expect(mouth(Viseme.ah), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      expect(rig(tester).performer.mouth.open, greaterThan(0.5));
    });

    testWidgets('cancelling speech closes the mouth at once, and it settles', (
      tester,
    ) async {
      await pump(tester, PandaPhase.speaking, lipSync: sync);
      sync.begin('ah ah ah');
      sync.audioStarted();
      sync.wordStarted(const SpokenWord(word: 'ah'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig(tester).performer.mouth.open, greaterThan(0.2));

      sync.cancel(); // what Stop, closing, an error or an interrupt calls
      await tester.pump();
      expect(mouth(Viseme.rest), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(rig(tester).performer.mouth.open, lessThan(0.02));
    });

    testWidgets('speaking, listening, thinking and idle look different', (
      tester,
    ) async {
      final poses = <PandaPhase, PandaPose>{};
      for (final phase in [
        PandaPhase.idle,
        PandaPhase.listening,
        PandaPhase.thinking,
        PandaPhase.speaking,
        PandaPhase.happy,
        PandaPhase.curious,
        PandaPhase.sleepy,
      ]) {
        await pump(tester, phase);
        await tester.pump(const Duration(seconds: 2));
        poses[phase] = rig(tester).performer.pose;
        expect(
          find.byKey(ValueKey('panda.rig.phase.${phase.name}')),
          findsOneWidget,
        );
      }
      final phases = poses.keys.toList();
      for (var a = 0; a < phases.length; a++) {
        for (var b = a + 1; b < phases.length; b++) {
          expect(
            poses[phases[a]]!.distanceTo(poses[phases[b]]!),
            greaterThan(0.1),
            reason: '${phases[a]} vs ${phases[b]}',
          );
        }
      }
    });

    testWidgets('changing state eases in instead of jumping', (tester) async {
      await pump(tester, PandaPhase.idle);
      await tester.pump(const Duration(seconds: 1));
      await pump(tester, PandaPhase.listening);
      await tester.pump(const Duration(milliseconds: 40));
      final early = rig(tester).performer.pose;
      expect(early.headTilt, greaterThan(0));
      expect(
        early.headTilt,
        lessThan(pandaPoses[PandaPhase.listening]!.headTilt),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(
        rig(tester).performer.pose.headTilt,
        closeTo(pandaPoses[PandaPhase.listening]!.headTilt, 0.005),
      );
    });

    testWidgets('Panda blinks on its own while idle', (tester) async {
      await pump(tester, PandaPhase.idle);
      var blinked = false;
      for (var i = 0; i < 400 && !blinked; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        blinked = rig(tester).performer.blink > 0.5;
      }
      expect(blinked, isTrue);
    });

    testWidgets('reduced motion: no blinking or bobbing, the mouth still '
        'follows the voice', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pump(tester, PandaPhase.idle, lipSync: sync);
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(rig(tester).performer.blink, 0);
      }
      expect(tester.hasRunningAnimations, isFalse);

      sync.begin('ah');
      sync.audioStarted();
      sync.wordStarted(const SpokenWord(word: 'ah'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig(tester).performer.mouth.open, greaterThan(0.3));
      expect(rig(tester).performer.headBob, 0);
      sync.cancel();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('idle animation stops after a while so it cannot drain the '
        'battery, and wakes when Panda speaks again', (tester) async {
      await pump(tester, PandaPhase.idle, lipSync: sync);
      expect(rig(tester).isTicking, isTrue);
      await tester.pump(const Duration(minutes: 1));
      expect(tester.hasRunningAnimations, isFalse);
      expect(rig(tester).isTicking, isFalse);

      sync.begin('ma');
      sync.audioStarted();
      sync.wordStarted(const SpokenWord(word: 'ma'));
      await tester.pump();
      expect(rig(tester).isTicking, isTrue, reason: 'a viseme change wakes it');
      sync.cancel();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(minutes: 1));
      expect(rig(tester).isTicking, isFalse);
    });

    testWidgets('removing Panda mid-speech leaks no ticker or listener', (
      tester,
    ) async {
      await pump(tester, PandaPhase.speaking, lipSync: sync);
      sync.begin('ma ma');
      sync.audioStarted();
      sync.wordStarted(const SpokenWord(word: 'ma'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox());
      // An undisposed Ticker would throw here; the listener must be gone too.
      expect(tester.takeException(), isNull);
      expect(tester.hasRunningAnimations, isFalse);
      sync.wordStarted(const SpokenWord(word: 'ba'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('without a mouth source the mouth stays closed', (
      tester,
    ) async {
      await pump(tester, PandaPhase.speaking);
      await tester.pump(const Duration(seconds: 1));
      expect(rig(tester).performer.mouth.open, lessThan(0.01));
    });
  });

  group('Panda speech and animation start and stop together', () {
    pandaTest('speech starting puts the mouth on the audio, not before', (
      tester,
      w,
    ) async {
      unawaited(w.controller.send('joke'));
      await flush(tester);
      expect(w.state.phase, PandaPhase.speaking);
      final sync = w.controller.lipSync;
      expect(sync.isSpeaking, isTrue);
      expect(sync.viseme.value, Viseme.rest, reason: 'audio has not started');

      w.output.start!();
      w.output.word!(const SpokenWord(word: 'Why'));
      sync.update();
      expect(sync.mode, LipSyncMode.boundaries);
      expect(sync.viseme.value, isNot(Viseme.rest));
    });

    pandaTest('speech completing returns the mouth to rest and Panda to a '
        'resting state', (tester, w) async {
      unawaited(w.controller.send('joke'));
      await flush(tester);
      w.output.start!();
      w.output.word!(const SpokenWord(word: 'Why'));
      w.output.finish();
      await flush(tester);
      expect(w.controller.lipSync.isSpeaking, isFalse);
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
      expect(w.state.phase, PandaPhase.happy);
      await tester.pump(PandaTalkController.happyRest);
      expect(w.state.phase, PandaPhase.idle);
    });

    pandaTest('Stop ends the voice and the mouth together', (tester, w) async {
      unawaited(w.controller.send('joke'));
      await flush(tester);
      w.output.start!();
      w.output.word!(const SpokenWord(word: 'Why'));
      expect(w.controller.lipSync.isSpeaking, isTrue);

      final stopped = w.controller.stop();
      // Synchronously, before the voice call has even returned:
      expect(w.controller.lipSync.isSpeaking, isFalse);
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
      await stopped;
      expect(w.output.stops, greaterThan(0));
      expect(w.state.phase, PandaPhase.idle);
      // A word callback from the stopped line moves nothing.
      w.output.word!(const SpokenWord(word: 'late'));
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
    });

    pandaTest('the child interrupting (mic tap) stops voice and mouth', (
      tester,
      w,
    ) async {
      await w.controller.refreshVoiceConsent(); // the panel does this on open
      unawaited(w.controller.send('joke'));
      await flush(tester);
      w.output.start!();
      w.output.word!(const SpokenWord(word: 'Why'));
      unawaited(w.controller.startListening());
      expect(w.controller.lipSync.isSpeaking, isFalse);
      await flush(tester);
      expect(w.output.stops, greaterThan(0));
      expect(w.state.phase, PandaPhase.listening);
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
    });

    pandaTest('sending a new message while Panda talks cuts the old mouth', (
      tester,
      w,
    ) async {
      unawaited(w.controller.send('joke'));
      await flush(tester);
      w.output.start!();
      w.output.word!(const SpokenWord(word: 'Why'));
      w.output.instant = true;
      unawaited(w.controller.send('fact'));
      expect(w.controller.lipSync.wordsHeard, 0);
      await flush(tester);
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
    });

    pandaTest('a failed or unsupported voice never moves the mouth', (
      tester,
      w,
    ) async {
      w.output.supported.remove('en');
      unawaited(w.controller.send('joke'));
      await flush(tester);
      expect(w.state.voiceMissing, isTrue);
      expect(w.controller.lipSync.isSpeaking, isFalse);
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
      expect(w.controller.lipSync.wordsHeard, 0);
    });

    pandaTest('an interrupted line (watchdog or engine) ends the mouth, '
        'it does not finish gently', (tester, w) async {
      unawaited(w.controller.send('joke'));
      await flush(tester);
      w.output.start!();
      w.output.word!(const SpokenWord(word: 'Why'));
      await w.output.stop(); // engine cancels the line
      await flush(tester);
      expect(w.controller.lipSync.isSpeaking, isFalse);
      expect(w.controller.lipSync.viseme.value, Viseme.rest);
    });

    pandaTest('closing the panel disposes the mouth source', (tester, w) async {
      unawaited(w.controller.send('joke'));
      await flush(tester);
      w.output.start!();
      final sync = w.controller.lipSync;
      w.container.dispose();
      expect(sync.isSpeaking, isFalse);
      // Disposed: any later call is a safe no-op.
      sync.wordStarted(const SpokenWord(word: 'x'));
      sync.cancel();
      w.container = ProviderContainer(); // for the tear-down
    });
  });

  group('talk panel', () {
    late World w;

    Future<void> open(
      WidgetTester tester, {
      Locale locale = const Locale('en'),
      Size size = const Size(393, 852),
      double scale = 1,
      bool exhausted = false,
      bool consent = true,
      bool onDevice = false,
      void Function(World world)? configure,
    }) async {
      resetPandaMicExplanation();
      w = World();
      w.output.instant = true;
      w.chat.consent = consent;
      w.input.onDevice = onDevice;
      configure?.call(w);
      await pumpScreen(
        tester,
        const Scaffold(body: PandaTalkSheet()),
        overrides: [
          ...w.overrides,
          pandaChatAccessRepositoryProvider.overrideWithValue(w.chatAccess),
          videoAllowanceProvider.overrideWith(
            (ref) async => VideoAllowance(
              childId: 'c',
              localDate: '2026-11-19',
              timezone: 'UTC',
              totalEarnedTodaySeconds: 900,
              consumedTodaySeconds: exhausted ? 900 : 0,
              remainingSeconds: exhausted ? 0 : 900,
              dailyCapSeconds: 4500,
              isExhausted: exhausted,
              activeEntitlementsCount: 1,
            ),
          ),
        ],
        locale: locale,
        size: size,
        textScale: scale,
      );
    }

    testWidgets('greets, then talks by typing', (tester) async {
      await open(tester);
      expect(w.output.spoken, hasLength(1));
      expect(find.byKey(const Key('panda.talk.reply')), findsOneWidget);

      await tester.tap(find.byKey(const Key('panda.talk.type')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('panda.talk.input')), 'joke');
      await tester.tap(find.byKey(const Key('panda.talk.send')));
      await tester.pumpAndSettle();
      expect(w.chat.calls.single.text, 'joke');
      expect(find.textContaining('schools'), findsOneWidget);
      expect(find.byKey(const Key('panda.talk.child')), findsOneWidget);
    });

    testWidgets('an unapproved child can request access but cannot chat yet', (
      tester,
    ) async {
      w = World()
        ..chatAccess.access = const PandaChatAccessStatus(
          childId: 'child-1',
          status: 'not_requested',
        );
      w.output.instant = true;
      await pumpScreen(
        tester,
        const Scaffold(body: PandaTalkSheet()),
        overrides: [
          ...w.overrides,
          pandaChatAccessRepositoryProvider.overrideWithValue(w.chatAccess),
          videoAllowanceProvider.overrideWith(
            (ref) async => const VideoAllowance(
              childId: 'c',
              localDate: '2026-11-19',
              timezone: 'UTC',
              totalEarnedTodaySeconds: 900,
              consumedTodaySeconds: 0,
              remainingSeconds: 900,
              dailyCapSeconds: 4500,
              isExhausted: false,
              activeEntitlementsCount: 1,
            ),
          ),
        ],
      );

      expect(find.byKey(const Key('panda.talk.input')), findsNothing);
      await tester.tap(find.byKey(const Key('panda.talk.requestAccess')));
      await tester.pumpAndSettle();
      expect(w.chatAccess.requests, 1);
      expect(find.textContaining('waiting for a grown-up'), findsOneWidget);
      expect(w.chat.calls, isEmpty);
    });

    testWidgets('suggestion chips send their topic', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('panda.talk.suggest.joke')));
      await tester.pumpAndSettle();
      expect(w.chat.calls.single.text, 'Tell a joke');
    });

    testWidgets('the mic is explained before permission is asked', (
      tester,
    ) async {
      await open(tester, configure: (world) => world.input.permission = false);
      var finger = await holdMic(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('panda.talk.micExplain')), findsOneWidget);
      // Honest disclosure: the platform speech service may be Google's.
      expect(find.textContaining('Google'), findsOneWidget);
      expect(find.textContaining('Nothing you say is recorded'), findsNothing);
      await finger.up(); // the finger leaves to answer the dialog
      await tester.tap(find.byKey(const Key('panda.talk.micNotNow')));
      await tester.pumpAndSettle();
      expect(w.input.prepares, 0, reason: 'no system prompt after "Not now"');
      expect(find.byKey(const Key('panda.talk.input')), findsOneWidget);

      finger = await holdMic(tester);
      await tester.pumpAndSettle();
      await finger.up();
      await tester.tap(find.byKey(const Key('panda.talk.micAllow')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(w.input.prepares, 1, reason: 'the permission is asked');
      expect(w.input.listens, 0, reason: 'no finger on the button: no audio');
      expect(
        find.text(
          'Press and hold the mic button while you talk, then '
          'let go.',
        ),
        findsOneWidget,
      );

      // Now press and hold: Panda listens until the finger is lifted.
      w.input.permission = true;
      finger = await holdMic(tester);
      expect(w.input.listens, 1);
      expect(
        find.byKey(const Key('panda.talk.status.listening')),
        findsOneWidget,
      );
      expect(find.text('I’m listening… let go to send'), findsOneWidget);
      await finger.up();
      await tester.pump();
      expect(w.input.stops, 1);
    });

    testWidgets('denied permission shows the friendly message and a text box', (
      tester,
    ) async {
      await open(tester, configure: (world) => world.input.permission = false);
      w.input.permission = true;
      w.input.availability = SpeechAvailability.denied;
      await tester.tap(find.byKey(const Key('panda.talk.mic')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('panda.talk.problem')), findsOneWidget);
      expect(find.byKey(const Key('panda.talk.input')), findsOneWidget);
    });

    testWidgets('without parental consent the mic is shown off and never '
        'asks for the permission', (tester) async {
      await open(tester, consent: false);
      expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget);

      w.input.permission = false;
      await tester.tap(find.byKey(const Key('panda.talk.mic')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('panda.talk.micExplain')), findsNothing);
      expect(w.input.prepares, 0);
      expect(w.input.listens, 0);
      expect(find.textContaining('grown-up’s OK'), findsOneWidget);
      expect(find.byKey(const Key('panda.talk.input')), findsOneWidget);
    });

    testWidgets('with an on-device recogniser the mic is on without a '
        'grown-up step, and the explanation says the voice stays on the '
        'phone', (tester) async {
      await open(tester, consent: false, onDevice: true);
      expect(find.byIcon(Icons.mic_off_rounded), findsNothing);
      w.input.permission = false;
      var finger = await holdMic(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('panda.talk.micExplain')), findsOneWidget);
      expect(find.textContaining('right here on the phone'), findsOneWidget);
      expect(find.textContaining('Google'), findsNothing);
      expect(find.textContaining('grown-up’s OK'), findsNothing);
      await finger.up();
      await tester.tap(find.byKey(const Key('panda.talk.micAllow')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(w.input.prepares, 1);
      finger = await holdMic(tester);
      expect(w.input.listens, 1);
      expect(w.input.lastListenOnDevice, isTrue);
      await finger.up();
      await tester.pump();
    });

    testWidgets('video time over: Panda opens sleepy and says so', (
      tester,
    ) async {
      await open(tester, exhausted: true);
      expect(find.byKey(const Key('panda.talk.status.sleepy')), findsOneWidget);
      expect(w.output.spoken.single.$1.toLowerCase(), contains('video time'));
    });

    testWidgets('time left: Panda opens with a happy hello', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('panda.talk.status.sleepy')), findsNothing);
      expect(
        w.output.spoken.single.$1.toLowerCase(),
        isNot(contains('video time')),
      );
    });

    testWidgets('app going to the background stops Panda', (tester) async {
      await open(tester);
      final finger = await holdMic(tester);
      expect(w.input.listens, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(w.input.cancels, greaterThan(0));
      // Lifting the finger afterwards sends nothing.
      await finger.up();
      w.input.done?.call('late words');
      expect(w.chat.calls, isEmpty);
      expect(w.input.stops, 0);
      // A paused app draws no frames, so read the controller directly.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PandaTalkSheet)),
      );
      expect(
        container.read(pandaTalkControllerProvider).phase,
        PandaPhase.idle,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    for (final (size, scale, locale) in [
      (const Size(320, 568), 2.0, const Locale('en')),
      (const Size(360, 640), 2.0, const Locale('hi')),
      (const Size(390, 844), 1.3, const Locale('gu')),
      (const Size(740, 360), 1.0, const Locale('gu')),
      (const Size(1024, 768), 1.0, const Locale('hi')),
    ]) {
      testWidgets('no overflow $size @ ${scale}x $locale', (tester) async {
        await open(tester, size: size, scale: scale, locale: locale);
        await tester.ensureVisible(find.byKey(const Key('panda.talk.type')));
        await tester.tap(find.byKey(const Key('panda.talk.type')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(w.output.spoken.single.$2, locale.languageCode);
      });
    }
  });

  group('Phase 4 voice reliability', () {
    pandaTest(
      'permanent permission denial stops re-prompting and opens typing',
      (tester, w) async {
        w.input.availability = SpeechAvailability.permanentlyDenied;
        await w.controller.startListening();
        expect(w.state.phase, PandaPhase.error);
        expect(w.state.problem, PandaProblem.micPermanentlyDenied);
        expect(w.state.typing, isTrue);
        expect(w.input.prepares, 1);

        // Subsequent tap does not re-prompt OS permission.
        await w.controller.startListening();
        expect(w.input.prepares, 1);
        expect(w.state.problem, PandaProblem.micPermanentlyDenied);
      },
    );

    pandaTest('unavailable speech engine is distinct from permission denial', (
      tester,
      w,
    ) async {
      w.input.availability = SpeechAvailability.unavailable;
      await w.controller.startListening();
      expect(w.state.phase, PandaPhase.error);
      expect(w.state.problem, PandaProblem.micUnavailable);
      expect(w.state.typing, isTrue);
      expect(w.input.listens, 0);
    });

    pandaTest(
      'recognition timeout and network errors are not masked as notHeard',
      (tester, w) async {
        await w.controller.startListening();
        w.input.failed!(SpeechInputError.timeout);
        expect(w.state.problem, PandaProblem.listenTimeout);
        expect(w.state.typing, isTrue);

        await w.controller.startListening();
        w.input.failed!(SpeechInputError.network);
        expect(w.state.problem, PandaProblem.network);
        expect(w.state.typing, isTrue);
      },
    );

    pandaTest(
      'repeated startListening calls during prepare do not duplicate sessions',
      (tester, w) async {
        final gate = Completer<SpeechAvailability>();
        final gatedInput = _GatedPrepareInput(gate);
        final container = ProviderContainer(
          overrides: [
            speechInputProvider.overrideWithValue(gatedInput),
            speechOutputProvider.overrideWithValue(w.output),
            companionChatRepositoryProvider.overrideWithValue(w.chat),
          ],
        );
        addTearDown(container.dispose);
        container.listen(pandaTalkControllerProvider, (_, _) {});
        final ctrl = container.read(pandaTalkControllerProvider.notifier);

        final f1 = ctrl.startListening();
        await flush(tester);
        expect(
          container.read(pandaTalkControllerProvider).phase,
          PandaPhase.requestingPermission,
        );
        final f2 = ctrl.startListening();
        await flush(tester);

        gate.complete(SpeechAvailability.ready);
        await Future.wait([f1, f2]);
        expect(gatedInput.prepares, 1);
        expect(gatedInput.listens, 1);
        await ctrl.stop();
        container.dispose();
      },
    );

    pandaTest(
      'cloud consent withdrawal after sheet open blocks mic immediately',
      (tester, w) async {
        w.input.onDevice = false;
        w.chat.consent = true;
        await w.controller.refreshVoiceConsent();
        expect(w.state.voiceAllowed, isTrue);

        // Parent withdraws consent before child taps the mic.
        w.chat.consent = false;
        await w.controller.startListening();
        expect(w.input.listens, 0);
        expect(w.state.problem, PandaProblem.voiceNeedsParent);
        expect(w.state.voiceAllowed, isFalse);
        expect(w.state.typing, isTrue);
      },
    );

    pandaTest('TTS failure preserves text response and does not crash', (
      tester,
      w,
    ) async {
      final failingOutput = _FailingOutput();
      final container = ProviderContainer(
        overrides: [
          speechInputProvider.overrideWithValue(w.input),
          speechOutputProvider.overrideWithValue(failingOutput),
          companionChatRepositoryProvider.overrideWithValue(w.chat),
        ],
      );
      addTearDown(container.dispose);
      container.listen(pandaTalkControllerProvider, (_, _) {});

      await container.read(pandaTalkControllerProvider.notifier).send('hello');
      final st = container.read(pandaTalkControllerProvider);
      expect(st.pandaText, contains('schools'));
      expect(st.phase, PandaPhase.happy);
      await tester.pump(PandaTalkController.happyRest);
    });

    pandaTest('sending a new message stops outdated speech without overlap', (
      tester,
      w,
    ) async {
      unawaited(w.controller.send('first'));
      await flush(tester);
      expect(w.state.phase, PandaPhase.speaking);
      final stopsBefore = w.output.stops;

      unawaited(w.controller.send('second'));
      await flush(tester);
      expect(w.output.stops, greaterThan(stopsBefore));
      expect(w.output.spoken, hasLength(2));
      w.output.finish();
      await flush(tester);
    });

    testWidgets('closing the sheet while listening cancels active session', (
      tester,
    ) async {
      resetPandaMicExplanation();
      final world = World();
      world.output.instant = true;
      await pumpScreen(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPandaTalk(context),
              child: const Text('Open'),
            ),
          ),
        ),
        overrides: [
          ...world.overrides,
          pandaChatAccessRepositoryProvider.overrideWithValue(world.chatAccess),
          videoAllowanceProvider.overrideWith(
            (_) async => const VideoAllowance(
              childId: 'c',
              localDate: '2026-11-19',
              timezone: 'UTC',
              totalEarnedTodaySeconds: 900,
              consumedTodaySeconds: 0,
              remainingSeconds: 900,
              dailyCapSeconds: 4500,
              isExhausted: false,
              activeEntitlementsCount: 1,
            ),
          ),
        ],
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final finger = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('panda.talk.mic'))),
      );
      await tester.pumpAndSettle();
      expect(world.input.listens, 1);

      // A second finger closes the sheet while the first still holds.
      await tester.tap(find.byKey(const Key('panda.talk.close')));
      await tester.pumpAndSettle();
      expect(world.input.cancels, greaterThan(0));
      await finger.up();
      await tester.pump();
      expect(world.chat.calls, isEmpty);
    });

    test(
      'PlatformSpeechInput maps non-permanent errors without masking as notHeard',
      () async {
        final mockStt = _MockSpeechToText();
        void Function(SpeechRecognitionError)? capturedOnError;
        void Function(String)? capturedOnStatus;

        when(
          () => mockStt.initialize(
            onStatus: any(named: 'onStatus'),
            onError: any(named: 'onError'),
          ),
        ).thenAnswer((invocation) async {
          capturedOnStatus =
              invocation.namedArguments[#onStatus] as void Function(String)?;
          capturedOnError =
              invocation.namedArguments[#onError]
                  as void Function(SpeechRecognitionError)?;
          return true;
        });
        when(
          () => mockStt.listen(
            onResult: any(named: 'onResult'),
            listenOptions: any(named: 'listenOptions'),
          ),
        ).thenAnswer((_) async {});
        when(() => mockStt.isListening).thenReturn(false);
        when(() => mockStt.cancel()).thenAnswer((_) async {});

        final input = PlatformSpeechInput(mockStt);
        expect(await input.prepare(), SpeechAvailability.ready);

        SpeechInputError? lastError;
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (e) => lastError = e,
        );
        capturedOnError!(SpeechRecognitionError('error_network', false));
        expect(lastError, SpeechInputError.network);

        lastError = null;
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (e) => lastError = e,
        );
        capturedOnError!(SpeechRecognitionError('error_audio', false));
        capturedOnStatus!(SpeechToText.doneStatus);
        expect(lastError, SpeechInputError.failed);

        lastError = null;
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (e) => lastError = e,
        );
        capturedOnError!(
          SpeechRecognitionError('error_language_unavailable', false),
        );
        expect(lastError, SpeechInputError.unsupportedLanguage);
      },
    );

    test('a permission error while listening is checked against Android, '
        'not the plugin\'s always-"permanent" flag; temporary errors never '
        'lead to settings', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('balkavach/speech');
      bool? rationale;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'micPermissionRationale') return rationale;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final stt = _MockSpeechToText();
      void Function(SpeechRecognitionError)? onError;
      void Function(String)? onStatus;
      var permitted = true;
      when(
        () => stt.initialize(
          onStatus: any(named: 'onStatus'),
          onError: any(named: 'onError'),
        ),
      ).thenAnswer((invocation) async {
        onStatus =
            invocation.namedArguments[#onStatus] as void Function(String)?;
        onError =
            invocation.namedArguments[#onError]
                as void Function(SpeechRecognitionError)?;
        return true;
      });
      when(() => stt.hasPermission).thenAnswer((_) async => permitted);
      when(() => stt.isListening).thenReturn(false);
      when(() => stt.cancel()).thenAnswer((_) async {});
      when(
        () => stt.listen(
          onResult: any(named: 'onResult'),
          listenOptions: any(named: 'listenOptions'),
        ),
      ).thenAnswer((_) async {});

      final input = PlatformSpeechInput(stt);
      Future<SpeechInputError?> errorFor(
        String code, {
        bool done = false,
      }) async {
        expect(await input.prepare(), SpeechAvailability.ready);
        SpeechInputError? result;
        var calls = 0;
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (e) {
            calls++;
            result = e;
          },
        );
        onError!(SpeechRecognitionError(code, true)); // plugin: always true
        if (done) onStatus!(SpeechToText.doneStatus); // races the check
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(calls, 1, reason: '$code reports exactly once');
        return result;
      }

      // The app still has the microphone: the phone's speech service is the
      // one refused, which the app's settings cannot fix.
      permitted = true;
      expect(
        await errorFor('error_permission', done: true),
        SpeechInputError.engineUnavailable,
      );

      // The app lost it, Android would still ask: denied (no settings).
      permitted = false;
      rationale = true;
      expect(await errorFor('error_permission'), SpeechInputError.denied);

      // Unknown rationale: never guessed as permanent.
      rationale = null;
      expect(
        await errorFor('error_insufficient_permissions'),
        SpeechInputError.denied,
      );

      // The app lost it and Android will not ask again: settings.
      rationale = false;
      expect(
        await errorFor('error_permission'),
        SpeechInputError.permanentlyDenied,
      );

      // Temporary recording / recognition errors, also flagged "permanent"
      // by the plugin, are never treated as a permission problem.
      permitted = true;
      for (final code in [
        'error_busy',
        'error_client',
        'error_audio_error',
        'error_server',
        'error_too_many_requests',
        'error_unknown (11)',
      ]) {
        final kind = await errorFor(code);
        expect(
          kind,
          isNot(
            anyOf(SpeechInputError.permanentlyDenied, SpeechInputError.denied),
          ),
          reason: code,
        );
      }
    });

    test(
      'platform errors are not masked as notHeard and locales fall back when empty',
      () async {
        final stt = _MockSpeechToText();
        void Function(SpeechRecognitionError)? capturedOnError;
        void Function(String)? capturedOnStatus;

        when(
          () => stt.initialize(
            onError: any(named: 'onError'),
            onStatus: any(named: 'onStatus'),
          ),
        ).thenAnswer((invocation) async {
          capturedOnError =
              invocation.namedArguments[#onError]
                  as void Function(SpeechRecognitionError)?;
          capturedOnStatus =
              invocation.namedArguments[#onStatus] as void Function(String)?;
          return true;
        });
        when(() => stt.isListening).thenReturn(false);
        when(() => stt.locales()).thenAnswer((_) async => <LocaleName>[]);
        when(
          () => stt.listen(
            onResult: any(named: 'onResult'),
            listenOptions: any(named: 'listenOptions'),
          ),
        ).thenAnswer((_) async {});

        final input = PlatformSpeechInput(stt);
        expect(await input.prepare(), SpeechAvailability.ready);

        // Empty locale list falls back to primary regional locale.
        expect(await input.localeFor('en'), 'en_IN');
        expect(await input.localeFor('hi'), 'hi_IN');
        expect(await input.localeFor('gu'), 'gu_IN');

        // Non-empty locale list without Gujarati still returns null.
        when(
          () => stt.locales(),
        ).thenAnswer((_) async => [LocaleName('en_IN', 'English')]);
        expect(await input.localeFor('gu'), isNull);

        // Hanging locales() on Android 13+ falls back instead of blocking startListening.
        when(
          () => stt.locales(),
        ).thenAnswer((_) => Completer<List<LocaleName>>().future);
        expect(await input.localeFor('en'), 'en_IN');

        SpeechInputError? lastError;
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (e) => lastError = e,
        );
        capturedOnError!(SpeechRecognitionError('error_audio', false));
        capturedOnStatus!(SpeechToText.doneStatus);
        expect(lastError, SpeechInputError.failed);

        lastError = null;
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (e) => lastError = e,
        );
        capturedOnError!(SpeechRecognitionError('error_not_available', false));
        expect(lastError, SpeechInputError.engineUnavailable);
      },
    );

    pandaTest(
      'permanently denied mic shows Open Settings; a refused mic offers Retry',
      (tester, w) async {
        var settingsOpened = false;
        resetPandaMicExplanation();
        await pumpScreen(
          tester,
          const Scaffold(body: PandaTalkSheet()),
          overrides: [
            ...w.overrides,
            pandaChatAccessRepositoryProvider.overrideWithValue(w.chatAccess),
            openAppSettingsProvider.overrideWithValue(() async {
              settingsOpened = true;
              return true;
            }),
          ],
        );
        await flush(tester);

        // Hold the mic, then a recoverable speech error: no Retry button (a
        // Retry that opened the mic would be tap-to-talk); holding again is
        // the retry.
        final finger = await holdMic(tester);
        w.input.failed!(SpeechInputError.failed);
        await flush(tester);
        await finger.up();
        await flush(tester);
        expect(find.byKey(const Key('panda.talk.problem')), findsOneWidget);
        expect(find.byKey(const Key('panda.talk.retry')), findsNothing);

        // A refused permission offers Retry, which asks again.
        w.input.availability = SpeechAvailability.denied;
        await (await holdMic(tester)).up();
        await flush(tester);
        expect(find.byKey(const Key('panda.talk.retry')), findsOneWidget);

        // Permanent denial shows Open Settings and invokes openAppSettingsProvider.
        w.input.availability = SpeechAvailability.permanentlyDenied;
        await tester.tap(find.byKey(const Key('panda.talk.retry')));
        await flush(tester);
        expect(w.input.listens, 1, reason: 'Retry never opened the mic');
        expect(
          find.byKey(const Key('panda.talk.openSettings')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('panda.talk.openSettings')));
        await flush(tester);
        expect(settingsOpened, isTrue);
      },
    );
  });

  group('hold to talk (controller)', () {
    Future<void> press(WidgetTester tester, World w) async {
      unawaited(w.controller.pressMic());
      await flush(tester);
    }

    pandaTest('pressing and holding opens the mic', (tester, w) async {
      await press(tester, w);
      expect(w.state.phase, PandaPhase.listening);
      expect(w.input.listens, 1);
      expect(w.input.stops, 0);
    });

    pandaTest('letting go stops the recording and sends what was heard, and '
        'Panda answers and speaks as before', (tester, w) async {
      await press(tester, w);
      w.input.partial!('tell me a');
      await w.controller.releaseMic();
      expect(w.input.stops, 1);
      expect(w.state.phase, PandaPhase.listening, reason: 'awaiting final');
      w.input.done!('tell me a joke');
      await flush(tester);
      expect(w.chat.calls.single.text, 'tell me a joke');
      expect(w.chat.calls.single.voice, isTrue);
      expect(w.state.phase, PandaPhase.speaking);
      expect(w.output.spoken.last.$1, contains('schools'));
      expect(w.state.childText, 'tell me a joke');
      w.output.finish();
      await flush(tester);
      expect(w.state.phase, PandaPhase.happy);
      await tester.pump(PandaTalkController.happyRest);
    });

    pandaTest('sliding off cancels: the mic closes and nothing is sent', (
      tester,
      w,
    ) async {
      await press(tester, w);
      w.input.partial!('secret words');
      await w.controller.cancelMic();
      expect(w.input.cancels, greaterThan(0));
      expect(w.input.stops, 0);
      expect(w.state.phase, PandaPhase.idle);
      expect(w.state.heard, isEmpty);
      expect(w.state.problem, isNull);
      // A late result from the recogniser is dropped.
      w.input.done!('secret words');
      await w.controller.releaseMic();
      await flush(tester);
      expect(w.chat.calls, isEmpty);
    });

    pandaTest('words the recogniser finished while still held wait for the '
        'release, and are dropped on cancel', (tester, w) async {
      await press(tester, w);
      w.input.done!('first try');
      await flush(tester);
      expect(w.chat.calls, isEmpty, reason: 'still held');
      expect(w.state.phase, PandaPhase.listening);
      await w.controller.cancelMic();
      await flush(tester);
      expect(w.chat.calls, isEmpty);

      await press(tester, w);
      w.input.done!('second try');
      await flush(tester);
      await w.controller.releaseMic();
      await flush(tester);
      expect(w.chat.calls.single.text, 'second try');
      w.output.finish();
      await flush(tester);
      await tester.pump(PandaTalkController.happyRest);
    });

    pandaTest('repeated presses cannot start two sessions', (tester, w) async {
      final gate = Completer<SpeechAvailability>();
      final gatedInput = _GatedPrepareInput(gate);
      final container = ProviderContainer(
        overrides: [
          speechInputProvider.overrideWithValue(gatedInput),
          speechOutputProvider.overrideWithValue(w.output),
          companionChatRepositoryProvider.overrideWithValue(w.chat),
        ],
      );
      addTearDown(container.dispose);
      container.listen(pandaTalkControllerProvider, (_, _) {});
      final ctrl = container.read(pandaTalkControllerProvider.notifier);

      final f1 = ctrl.pressMic();
      final f2 = ctrl.pressMic(); // same instant, before any await finished
      await flush(tester);
      final f3 = ctrl.pressMic(); // while the permission prompt is up
      await flush(tester);
      gate.complete(SpeechAvailability.ready);
      await Future.wait([f1, f2, f3]);
      expect(gatedInput.prepares, 1);
      expect(gatedInput.listens, 1);
      expect(w.chat.consentChecks, lessThanOrEqualTo(2));
      await ctrl.stop();
    });

    pandaTest('letting go before the mic opened records nothing and explains '
        'how to talk', (tester, w) async {
      final pressing = w.controller.pressMic();
      await w.controller.releaseMic(); // a quick tap
      await pressing;
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.holdToTalk);
      expect(w.state.busy, isFalse);
    });

    pandaTest('sliding off before the mic opened records nothing, no hint', (
      tester,
      w,
    ) async {
      final pressing = w.controller.pressMic();
      await w.controller.cancelMic();
      await pressing;
      expect(w.input.listens, 0);
      expect(w.state.problem, isNull);
      expect(w.state.phase, PandaPhase.idle);
    });

    pandaTest('a refused permission keeps the mic closed', (tester, w) async {
      w.input.availability = SpeechAvailability.denied;
      await w.controller.pressMic();
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.micDenied);
      expect(w.state.typing, isTrue);
      expect(w.state.busy, isFalse);
    });

    pandaTest('a permanently refused permission says so, stops asking, and '
        'recovers once granted in settings', (tester, w) async {
      w.input.availability = SpeechAvailability.permanentlyDenied;
      w.input.permission = false;
      await w.controller.pressMic();
      expect(w.state.problem, PandaProblem.micPermanentlyDenied);
      expect(w.input.prepares, 1);
      await w.controller.pressMic();
      expect(w.input.prepares, 1, reason: 'no new system prompt');
      expect(w.input.listens, 0);

      // The parent turns the microphone on in the phone's settings.
      w.input.permission = true;
      w.input.availability = SpeechAvailability.ready;
      unawaited(w.controller.pressMic());
      await flush(tester);
      expect(w.input.listens, 1);
      await w.controller.cancelMic();
    });

    pandaTest('an empty recording is rejected and never sent', (
      tester,
      w,
    ) async {
      await press(tester, w);
      await w.controller.releaseMic();
      w.input.failed!(SpeechInputError.notHeard);
      await flush(tester);
      expect(w.state.problem, PandaProblem.notHeard);
      expect(w.chat.calls, isEmpty);

      // Whitespace-only words are not a turn either.
      await press(tester, w);
      await w.controller.releaseMic();
      w.input.done!('   ');
      await flush(tester);
      expect(w.state.problem, PandaProblem.notHeard);
      expect(w.chat.calls, isEmpty);
    });

    pandaTest('a recogniser that goes quiet after the release cannot leave '
        'Panda listening', (tester, w) async {
      await press(tester, w);
      await w.controller.releaseMic();
      await tester.pump(PandaTalkController.releaseWatchdog);
      expect(w.state.phase, PandaPhase.error);
      expect(w.state.problem, PandaProblem.notHeard);
      expect(w.input.cancels, greaterThan(0));
      expect(w.chat.calls, isEmpty);

      // With partial words, those are sent instead.
      await press(tester, w);
      w.input.partial!('what is a');
      await w.controller.releaseMic();
      await tester.pump(PandaTalkController.releaseWatchdog);
      expect(w.chat.calls.single.text, 'what is a');
      w.output.finish();
      await flush(tester);
      await tester.pump(PandaTalkController.happyRest);
    });

    pandaTest('recording errors put Panda back to rest, ready for another '
        'hold', (tester, w) async {
      for (final error in SpeechInputError.values) {
        await press(tester, w);
        w.input.failed!(error);
        await flush(tester);
        expect(w.state.busy, isFalse, reason: '$error');
        expect(w.state.phase, PandaPhase.error, reason: '$error');
        await w.controller.releaseMic();
        expect(w.chat.calls, isEmpty, reason: '$error');
        // Permission problems latch until the permission is back.
        w.input.availability = SpeechAvailability.ready;
      }
    });

    pandaTest('the system taking the touch away discards the recording and '
        'explains how to talk', (tester, w) async {
      await press(tester, w);
      w.input.partial!('half a');
      await w.controller.cancelMic(interrupted: true);
      expect(w.input.cancels, greaterThan(0));
      expect(w.state.problem, PandaProblem.holdToTalk);
      expect(w.state.busy, isFalse);
      w.input.done!('half a sentence');
      await flush(tester);
      expect(w.chat.calls, isEmpty);
    });

    pandaTest('stop (app paused, sheet closed) during a hold ends it; the '
        'later release sends nothing', (tester, w) async {
      await press(tester, w);
      await w.controller.stop();
      expect(w.state.phase, PandaPhase.idle);
      await w.controller.releaseMic();
      expect(w.input.stops, 0);
      w.input.done!('late');
      await flush(tester);
      expect(w.chat.calls, isEmpty);
    });

    pandaTest('on-device recognition is used when the phone has it, with no '
        'consent record needed', (tester, w) async {
      w.input.onDevice = true;
      w.chat.consent = false;
      await press(tester, w);
      expect(w.input.listens, 1);
      expect(w.input.lastListenOnDevice, isTrue);
      await w.controller.releaseMic();
      w.input.done!('hello');
      await flush(tester);
      expect(w.chat.calls.single.onDevice, isTrue);
      w.output.finish();
      await flush(tester);
      await tester.pump(PandaTalkController.happyRest);
    });

    pandaTest('without on-device recognition and without a parent’s consent '
        'the mic never opens (no silent cloud fallback)', (tester, w) async {
      w.input.onDevice = false;
      w.chat.consent = false;
      await w.controller.pressMic();
      expect(w.input.prepares, 0);
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceNeedsParent);
      expect(w.state.typing, isTrue);
    });

    pandaTest('a parent turning voice off stops the on-device recogniser too', (
      tester,
      w,
    ) async {
      w.input.onDevice = true;
      w.chat.refused = true;
      await w.controller.pressMic();
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceTurnedOff);
    });

    pandaTest('consent withdrawn between the press and the mic opening keeps '
        'the cloud mic closed', (tester, w) async {
      w.input.onDevice = false;
      w.chat.consent = true;
      // The first check (press) passes; the parent withdraws right after, so
      // the check made just before audio would flow fails.
      w.chat.afterConsentCheck = (n) {
        if (n == 1) w.chat.consent = false;
      };
      await w.controller.pressMic();
      expect(w.chat.consentChecks, 2);
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceNeedsParent);
    });

    pandaTest('server unreachable for the consent check: the cloud mic stays '
        'closed', (tester, w) async {
      w.input.onDevice = false;
      w.chat.consentError = const NetworkException();
      await w.controller.pressMic();
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.network);
    });
  });

  group('hold to talk (talk panel)', () {
    late World w;

    Future<void> open(
      WidgetTester tester, {
      void Function(World world)? configure,
    }) async {
      resetPandaMicExplanation();
      w = World();
      w.output.instant = true;
      configure?.call(w);
      await pumpScreen(
        tester,
        const Scaffold(body: PandaTalkSheet()),
        overrides: [
          ...w.overrides,
          pandaChatAccessRepositoryProvider.overrideWithValue(w.chatAccess),
          videoAllowanceProvider.overrideWith(
            (ref) async => const VideoAllowance(
              childId: 'c',
              localDate: '2026-11-19',
              timezone: 'UTC',
              totalEarnedTodaySeconds: 900,
              consumedTodaySeconds: 0,
              remainingSeconds: 900,
              dailyCapSeconds: 4500,
              isExhausted: false,
              activeEntitlementsCount: 1,
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();
    }

    const hint = 'Press and hold the mic button while you talk, then let go.';

    testWidgets(
      'disabled text and speech features show guidance and hide controls',
      (tester) async {
        await open(
          tester,
          configure: (world) {
            world.access.settings = const PandaAccessSettings(
              childId: 'child-1',
              chatEnabled: true,
              voiceEnabled: true,
              textEnabled: false,
              speechRecognitionEnabled: false,
            );
          },
        );
        expect(
          find.text(
            'Panda text interaction is turned off. Ask your parent for help.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Panda speech recognition is turned off. Ask your parent for help.',
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('panda.talk.input')), findsNothing);
        expect(find.byKey(const Key('panda.talk.type')), findsNothing);
        expect(find.byKey(const Key('panda.talk.mic')), findsNothing);
      },
    );

    testWidgets('server-side text denial shows friendly guidance', (
      tester,
    ) async {
      await open(tester);
      w.chat.error = const ForbiddenException(
        code: 'panda_text_disabled',
        message: 'Panda text interaction is disabled.',
      );
      await tester.tap(find.byKey(const Key('panda.talk.type')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('panda.talk.input')),
        'hello',
      );
      await tester.tap(find.byKey(const Key('panda.talk.send')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Panda text interaction is turned off. Ask your parent for help.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('hold, talk, let go: the words are sent and Panda answers', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Hold to talk'), findsOneWidget);
      final finger = await holdMic(tester);
      expect(w.input.listens, 1);
      expect(find.text('I’m listening… let go to send'), findsOneWidget);
      expect(find.text('Slide off to cancel'), findsOneWidget);
      w.input.partial!('tell me a joke');
      await tester.pump();
      expect(find.text('tell me a joke'), findsOneWidget);
      await finger.up();
      await tester.pump();
      expect(w.input.stops, 1);
      w.input.done!('tell me a joke');
      await tester.pumpAndSettle();
      expect(w.chat.calls.single.text, 'tell me a joke');
      expect(find.textContaining('schools'), findsOneWidget);
    });

    testWidgets('sliding the finger off the button cancels the recording', (
      tester,
    ) async {
      await open(tester);
      final finger = await holdMic(tester);
      w.input.partial!('never mind');
      await finger.moveBy(const Offset(0, -200));
      await tester.pump();
      expect(w.input.cancels, greaterThan(0));
      expect(find.byKey(const Key('panda.talk.status.idle')), findsOneWidget);
      await finger.up();
      await tester.pumpAndSettle();
      expect(w.input.stops, 0);
      expect(w.chat.calls, isEmpty);
      expect(find.text('Hold to talk'), findsOneWidget);
    });

    testWidgets('small finger drift on the button does not cancel', (
      tester,
    ) async {
      await open(tester);
      final finger = await holdMic(tester);
      await finger.moveBy(const Offset(12, 8));
      await tester.pump();
      expect(w.input.cancels, 0);
      await finger.up();
      await tester.pump();
      expect(w.input.stops, 1);
      w.input.done!('hi');
      await tester.pumpAndSettle();
    });

    testWidgets('a quick tap records nothing and explains how to talk', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('panda.talk.mic')));
      await tester.pumpAndSettle();
      expect(w.input.listens, 0);
      expect(find.text(hint), findsOneWidget);
    });

    testWidgets('tapping Panda explains how to talk instead of listening', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byType(PandaCharacter));
      await tester.pumpAndSettle();
      expect(w.input.listens, 0);
      expect(find.text(hint), findsOneWidget);
    });

    testWidgets('the system cancelling the touch discards the recording', (
      tester,
    ) async {
      await open(tester);
      final finger = await holdMic(tester);
      w.input.partial!('half');
      await finger.cancel();
      await tester.pumpAndSettle();
      expect(w.input.cancels, greaterThan(0));
      expect(w.chat.calls, isEmpty);
      expect(find.text(hint), findsOneWidget);
    });

    testWidgets('a second finger cannot start another session', (tester) async {
      await open(tester);
      final first = await holdMic(tester);
      final second = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('panda.talk.mic'))),
        pointer: 4242,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(w.input.listens, 1);
      await second.up(); // the extra finger is ignored
      await tester.pump();
      expect(w.input.stops, 0);
      await first.up();
      await tester.pump();
      expect(w.input.stops, 1);
      w.input.done!('hi');
      await tester.pumpAndSettle();
    });

    testWidgets('screen readers hear what the button does and how to hold '
        'it; a plain double-tap explains instead of recording', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      final node = find.bySemanticsLabel('Hold to talk');
      expect(node, findsOneWidget);
      expect(
        tester.getSemantics(node),
        matchesSemantics(
          label: 'Hold to talk',
          hint: 'Double-tap and hold, then speak. Lift your finger to send.',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      // TalkBack double-tap.
      tester.semantics.tap(find.semantics.byLabel('Hold to talk'));
      await tester.pumpAndSettle();
      expect(w.input.listens, 0);
      expect(w.input.prepares, 1, reason: 'opening may warm up the recognizer');
      expect(find.text(hint), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('tapping Retry repeatedly after a refusal asks once and never '
        'records', (tester) async {
      await open(tester, configure: (world) => world.input.permission = false);
      w.input.permission = true;
      w.input.availability = SpeechAvailability.denied;
      await (await holdMic(tester)).up();
      await tester.pumpAndSettle();
      expect(w.input.prepares, 1);
      final retry = find.byKey(const Key('panda.talk.retry'));
      expect(retry, findsOneWidget);

      // The first Retry is still asking (its set-up is held open) when the
      // second tap lands: the second must be ignored.
      final gate = w.input.prepareGate = Completer<void>();
      await tester.tap(retry);
      await tester.pump();
      expect(w.input.prepares, 2, reason: 'the first Retry asks again');
      await tester.tap(retry, warnIfMissed: false);
      await tester.pump();
      gate.complete();
      w.input.prepareGate = null;
      await tester.pumpAndSettle();
      expect(w.input.prepares, 2, reason: 'no second, concurrent request');
      expect(w.input.listens, 0);
    });

    testWidgets('the Android permission prompt (app inactive) does not throw '
        'away the answer; the next hold listens without a new prompt', (
      tester,
    ) async {
      resetPandaMicExplanation();
      final world = World()..output.instant = true;
      // prepare() waits like the system prompt does.
      final gate = Completer<SpeechAvailability>();
      final gated = _GatedPrepareInput(gate);
      await pumpScreen(
        tester,
        const Scaffold(body: PandaTalkSheet()),
        overrides: [
          speechInputProvider.overrideWithValue(gated),
          speechOutputProvider.overrideWithValue(world.output),
          companionChatRepositoryProvider.overrideWithValue(world.chat),
          pandaChatAccessRepositoryProvider.overrideWithValue(world.chatAccess),
          pandaAccessRepositoryProvider.overrideWithValue(world.access),
          videoAllowanceProvider.overrideWith(
            (ref) async => const VideoAllowance(
              childId: 'c',
              localDate: '2026-11-19',
              timezone: 'UTC',
              totalEarnedTodaySeconds: 900,
              consumedTodaySeconds: 0,
              remainingSeconds: 900,
              dailyCapSeconds: 4500,
              isExhausted: false,
              activeEntitlementsCount: 1,
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();
      PandaPhase phase() => ProviderScope.containerOf(
        tester.element(find.byType(PandaTalkSheet)),
      ).read(pandaTalkControllerProvider).phase;

      final finger = await holdMic(tester);
      await tester.pumpAndSettle(); // the in-app explanation
      await finger.up();
      await tester.tap(find.byKey(const Key('panda.talk.micAllow')));
      await tester.pump();
      expect(phase(), PandaPhase.requestingPermission);

      // Android's prompt is on screen: the app is "inactive".
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(phase(), PandaPhase.requestingPermission, reason: 'not stopped');
      expect(gated.cancels, 0);

      gate.complete(SpeechAvailability.ready); // the child allows it
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(gated.listens, 0, reason: 'the finger is no longer down');
      expect(find.text(hint), findsOneWidget);

      final again = await holdMic(tester);
      expect(gated.prepares, 1, reason: 'no second prompt');
      expect(gated.listens, 1);
      await again.up();
      await tester.pump();
      gated.done!('hi');
      await tester.pumpAndSettle();
      expect(world.chat.calls.single.text, 'hi');
    });

    testWidgets(
      'holding past listenWatchdog after recognition completed still sends on release',
      (tester) async {
        await open(tester);
        final finger = await holdMic(tester);
        w.input.done!('long hold words');
        await tester.pump();
        expect(w.chat.calls, isEmpty);

        // Holding past listenWatchdog after onFinal must not time out.
        await tester.pump(
          PandaTalkController.listenWatchdog + const Duration(seconds: 1),
        );
        expect(w.chat.calls, isEmpty);

        await finger.up();
        await tester.pumpAndSettle();
        expect(w.chat.calls.single.text, 'long hold words');
      },
    );

    testWidgets(
      'recognition completing while held on the panel waits for release, and sliding off discards',
      (tester) async {
        await open(tester);
        final first = await holdMic(tester);
        w.input.done!('discard me');
        await tester.pump();
        expect(w.chat.calls, isEmpty);

        // Slide off to cancel after recognition already completed.
        await first.moveBy(const Offset(0, -150));
        await first.up();
        await tester.pumpAndSettle();
        expect(w.chat.calls, isEmpty);
        expect(w.input.cancels, 1);

        // Next hold completes before release, then sends on release.
        final second = await holdMic(tester);
        w.input.done!('keep me');
        await tester.pump();
        expect(w.chat.calls, isEmpty);
        await second.up();
        await tester.pumpAndSettle();
        expect(w.chat.calls.single.text, 'keep me');
      },
    );

    testWidgets('repeated press/release cycles work cleanly', (tester) async {
      await open(tester);
      for (final phrase in ['first', 'second', 'third']) {
        final finger = await holdMic(tester);
        await finger.up();
        await tester.pump();
        w.input.done!(phrase);
        await tester.pumpAndSettle();
      }
      expect(w.chat.calls.map((c) => c.text).toList(), [
        'first',
        'second',
        'third',
      ]);
    });

    testWidgets(
      'disposing the panel while listening with pending words cancels recognition',
      (tester) async {
        await open(tester);
        await holdMic(tester);
        w.input.done!('never sent');
        await tester.pump();

        // Replace the widget tree to dispose PandaTalkSheet and its controller.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pumpAndSettle();

        expect(w.chat.calls, isEmpty);
        expect(w.input.cancels, greaterThanOrEqualTo(1));
        expect(w.output.stops, greaterThanOrEqualTo(1));
      },
    );
  });

  group('speech latency (recogniser)', () {
    late _MockSpeechToText stt;
    late int localeCalls;
    late int initCalls;
    void Function(SpeechRecognitionError)? onError;

    PlatformSpeechInput build() {
      stt = _MockSpeechToText();
      localeCalls = 0;
      initCalls = 0;
      when(
        () => stt.initialize(
          onStatus: any(named: 'onStatus'),
          onError: any(named: 'onError'),
        ),
      ).thenAnswer((invocation) async {
        initCalls++;
        onError =
            invocation.namedArguments[#onError]
                as void Function(SpeechRecognitionError)?;
        return true;
      });
      when(() => stt.hasPermission).thenAnswer((_) async => true);
      when(() => stt.isListening).thenReturn(false);
      when(() => stt.cancel()).thenAnswer((_) async {});
      when(
        () => stt.listen(
          onResult: any(named: 'onResult'),
          listenOptions: any(named: 'listenOptions'),
        ),
      ).thenAnswer((_) async {});
      return PlatformSpeechInput(stt);
    }

    void answerLocales(Future<List<LocaleName>> Function() answer) {
      when(() => stt.locales()).thenAnswer((_) {
        localeCalls++;
        return answer();
      });
    }

    final all = [
      LocaleName('en_IN', 'English (India)'),
      LocaleName('hi_IN', 'Hindi'),
      LocaleName('gu_IN', 'Gujarati'),
    ];

    test(
      'the language list is asked once and reused for en, hi and gu',
      () async {
        final input = build();
        answerLocales(() async => all);
        expect(await input.prepare(), SpeechAvailability.ready);
        expect(await input.localeFor('en'), 'en_IN');
        expect(await input.localeFor('hi'), 'hi_IN');
        expect(await input.localeFor('gu'), 'gu_IN');
        expect(await input.localeFor('en'), 'en_IN');
        expect(localeCalls, 1);
      },
    );

    testWidgets('a lookup that never answers falls back after 2 s once; later '
        'presses do not wait on that stuck lookup, and a late answer is kept', (
      tester,
    ) async {
      final input = build();
      final pending = Completer<List<LocaleName>>();
      answerLocales(() => pending.future);
      await input.prepare();

      String? first;
      var done = false;
      unawaited(
        input.localeFor('hi').then((value) {
          first = value;
          done = true;
        }),
      );
      await tester.pump(const Duration(milliseconds: 1999));
      expect(done, isFalse, reason: 'still within the first 2 s');
      await tester.pump(const Duration(milliseconds: 1));
      expect(done, isTrue);
      expect(first, 'hi_IN', reason: 'regional default');

      // Android 13+ phones without an on-device recogniser never answer:
      // the next presses use the same default at once instead of waiting.
      for (var press = 0; press < 3; press++) {
        done = false;
        String? again;
        unawaited(
          input.localeFor('hi').then((value) {
            again = value;
            done = true;
          }),
        );
        await tester.pump(); // microtasks only: no timer wait
        expect(done, isTrue, reason: 'press $press waited on a stuck lookup');
        expect(again, 'hi_IN');
      }
      expect(localeCalls, 1, reason: 'the stuck lookup is not repeated');

      // The lookup finally answers: from now on no waiting at all.
      pending.complete([LocaleName('en_IN', 'English (India)')]);
      await tester.pump();
      expect(await input.localeFor('en'), 'en_IN');
      expect(
        await input.localeFor('gu'),
        isNull,
        reason: 'a real list without Gujarati is believed',
      );
      expect(localeCalls, 1);
    });

    test('a failed lookup is never kept: the next press asks again', () async {
      final input = build();
      var fail = true;
      answerLocales(() async {
        if (fail) throw PlatformException(code: 'boom');
        return all;
      });
      await input.prepare();
      expect(await input.localeFor('gu'), 'gu_IN', reason: 'default on error');
      fail = false;
      expect(await input.localeFor('gu'), 'gu_IN');
      expect(localeCalls, 2);
      expect(await input.localeFor('hi'), 'hi_IN');
      expect(localeCalls, 2, reason: 'the real answer is now kept');
    });

    test('an empty answer is not kept either', () async {
      final input = build();
      var answer = <LocaleName>[];
      answerLocales(() async => answer);
      await input.prepare();
      expect(await input.localeFor('en'), 'en_IN');
      answer = all;
      expect(await input.localeFor('hi'), 'hi_IN');
      expect(localeCalls, 2);
    });

    testWidgets('after an empty answer, a fresh lookup waits at most 300 ms', (
      tester,
    ) async {
      final input = build();
      var calls = 0;
      final late = Completer<List<LocaleName>>();
      answerLocales(() async {
        calls++;
        return calls == 1 ? <LocaleName>[] : late.future;
      });
      await input.prepare();
      expect(await input.localeFor('gu'), 'gu_IN'); // empty: default
      var done = false;
      unawaited(input.localeFor('gu').then((_) => done = true));
      await tester.pump(const Duration(milliseconds: 299));
      expect(done, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      expect(done, isTrue);
      expect(calls, 2);
      late.complete(all);
    });

    test(
      'a hold listens with a silence window as long as the whole listen '
      '(a pause no longer ends it), on-device preference passed through',
      () async {
        final input = build();
        answerLocales(() async => all);
        await input.prepare();
        await input.listen(
          localeId: 'gu_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (_) {},
          onDevice: true,
        );
        final options =
            verify(
                  () => stt.listen(
                    onResult: any(named: 'onResult'),
                    listenOptions: captureAny(named: 'listenOptions'),
                  ),
                ).captured.single
                as SpeechListenOptions;
        expect(options.pauseFor, PlatformSpeechInput.holdPauseFor);
        expect(options.pauseFor, const Duration(seconds: 15));
        expect(
          options.listenFor,
          const Duration(seconds: 15),
          reason: 'the listen cap is unchanged',
        );
        expect(options.localeId, 'gu_IN');
        expect(options.onDevice, isTrue);
        expect(options.partialResults, isTrue);
      },
    );

    test(
      'a recogniser that is set up again forgets the old language list',
      () async {
        final input = build();
        answerLocales(() async => all);
        await input.prepare();
        await input.localeFor('en');
        expect(localeCalls, 1);

        // The engine becomes unusable while listening: the next press sets the
        // recogniser up again and asks for its languages again.
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (_) {},
        );
        onError!(SpeechRecognitionError('error_not_available', true));
        await input.prepare();
        await input.localeFor('en');
        expect(localeCalls, 2);

        // A language the engine says it cannot do: asked again too.
        await input.listen(
          localeId: 'en_IN',
          onPartial: (_) {},
          onFinal: (_) {},
          onError: (_) {},
        );
        onError!(SpeechRecognitionError('error_language_unavailable', true));
        await input.localeFor('en');
        expect(localeCalls, 3);
      },
    );

    test('a warm-up and a press share one recogniser set-up', () async {
      final input = build();
      final gate = Completer<bool>();
      when(
        () => stt.initialize(
          onStatus: any(named: 'onStatus'),
          onError: any(named: 'onError'),
        ),
      ).thenAnswer((_) {
        initCalls++;
        return gate.future;
      });
      final a = input.prepare();
      final b = input.prepare();
      gate.complete(true);
      expect(await a, SpeechAvailability.ready);
      expect(await b, SpeechAvailability.ready);
      expect(initCalls, 1);
      verifyNever(
        () => stt.listen(
          onResult: any(named: 'onResult'),
          listenOptions: any(named: 'listenOptions'),
        ),
      );
    });
  });

  group('speech latency (controller)', () {
    pandaTest('opening the panel sets the recogniser up once, without a '
        'prompt or the microphone; the press then reuses it', (
      tester,
      w,
    ) async {
      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      expect(w.input.prepares, 1);
      expect(w.input.listens, 0, reason: 'warm-up never listens');
      expect(w.state.phase, PandaPhase.idle);

      await w.controller.warmUp(); // again: nothing new
      expect(w.input.prepares, 1);

      unawaited(w.controller.pressMic());
      await flush(tester);
      expect(w.input.prepares, 1, reason: 'no second set-up');
      expect(w.input.listens, 1);
      await w.controller.cancelMic();
    });

    pandaTest('no warm-up without the permission (no prompt can appear)', (
      tester,
      w,
    ) async {
      w.input.permission = false;
      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      expect(w.input.prepares, 0);
    });

    pandaTest('no warm-up when voice is not allowed', (tester, w) async {
      w.chat.consent = false; // cloud phone, no consent
      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      expect(w.input.prepares, 0);

      w.chat
        ..consent = true
        ..refused = true; // a parent turned voice off
      w.input.onDevice = true;
      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      expect(w.input.prepares, 0);
    });

    pandaTest('a press during the warm-up waits for it: one set-up, one '
        'session', (tester, w) async {
      await w.controller.refreshVoiceConsent();
      final gate = w.input.prepareGate = Completer<void>();
      unawaited(w.controller.warmUp());
      await flush(tester);
      unawaited(w.controller.pressMic());
      unawaited(w.controller.pressMic());
      await flush(tester);
      expect(w.input.listens, 0, reason: 'still setting up');
      gate.complete();
      w.input.prepareGate = null;
      await flush(tester);
      expect(w.input.prepares, 1);
      expect(w.input.listens, 1);
      await w.controller.cancelMic();
    });

    pandaTest('the panel closing during the warm-up leaves nothing running', (
      tester,
      w,
    ) async {
      await w.controller.refreshVoiceConsent();
      final gate = w.input.prepareGate = Completer<void>();
      unawaited(w.controller.warmUp());
      await flush(tester);
      w.container.dispose();
      gate.complete();
      await flush(tester);
      expect(w.input.listens, 0);
      w.start(); // a fresh panel for pandaTest's own dispose
    });

    pandaTest('with consent known and the recogniser warm, a press makes '
        'exactly one consent check, right before the mic opens', (
      tester,
      w,
    ) async {
      w.input.onDevice = false; // cloud: used to cost two checks per press
      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      final before = w.chat.consentChecks;
      var listensAtCheck = -1;
      w.chat.afterConsentCheck = (_) => listensAtCheck = w.input.listens;
      unawaited(w.controller.pressMic());
      await flush(tester);
      expect(w.chat.consentChecks - before, 1);
      expect(listensAtCheck, 0, reason: 'checked before listening began');
      expect(w.input.listens, 1);
      await w.controller.cancelMic();
    });

    pandaTest('consent withdrawn after the panel opened: the fresh check '
        'keeps the mic closed (the remembered "allowed" is not trusted)', (
      tester,
      w,
    ) async {
      w.input.onDevice = false;
      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      expect(w.state.voiceAllowed, isTrue);
      w.chat.consent = false; // the parent withdraws
      await w.controller.pressMic();
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceNeedsParent);
    });

    pandaTest('consent withdrawn while Android asks for the permission keeps '
        'the mic closed', (tester, w) async {
      w.input
        ..onDevice = false
        ..permission = false;
      final gate = w.input.prepareGate = Completer<void>();
      final pressing = w.controller.pressMic();
      await flush(tester);
      expect(w.state.phase, PandaPhase.requestingPermission);
      w.chat.consent = false; // withdrawn while the prompt is on screen
      gate.complete();
      w.input.prepareGate = null;
      await pressing;
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceNeedsParent);
    });

    pandaTest('a phone that lost its on-device recogniser since the panel '
        'opened never falls back to the cloud one without consent', (
      tester,
      w,
    ) async {
      w.input.onDevice = true;
      w.chat.consent = false;
      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      expect(w.state.voiceAllowed, isTrue);
      w.input.onDevice = false; // e.g. the language pack was removed
      await w.controller.pressMic();
      expect(w.input.listens, 0);
      expect(w.state.problem, PandaProblem.voiceNeedsParent);
    });

    pandaTest('the last words heard are never dropped: a final result longer '
        'than the last partial wins', (tester, w) async {
      await w.controller.refreshVoiceConsent();
      unawaited(w.controller.pressMic());
      await flush(tester);
      w.input.partial!('tell me a');
      await w.controller.releaseMic();
      w.input.done!('tell me a joke about cats');
      await flush(tester);
      expect(w.chat.calls.single.text, 'tell me a joke about cats');
      w.output.finish();
      await flush(tester);
      await tester.pump(PandaTalkController.happyRest);
    });

    pandaTest('timing log: fixed step names and milliseconds only, never the '
        'child\'s words', (tester, w) async {
      final lines = <String>[];
      final original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) lines.add(message);
      };
      addTearDown(() => debugPrint = original);

      await w.controller.refreshVoiceConsent();
      await w.controller.warmUp();
      unawaited(w.controller.pressMic());
      await flush(tester);
      w.input.partial!('my name is Asha');
      w.input.partial!('my name is Asha and my secret');
      await w.controller.releaseMic();
      w.input.done!('my name is Asha and my secret is 1234');
      await flush(tester);
      w.output.start!();
      w.output.finish();
      await flush(tester);
      await tester.pump(PandaTalkController.happyRest);
      debugPrint = original;

      final perf = lines.where((l) => l.startsWith('Panda[perf]: ')).toList();
      final steps = [
        for (final l in perf)
          if (!l.contains('warmup')) l.split(' ')[1],
      ];
      expect(steps, [
        'press',
        'locale',
        'consent',
        'listening',
        'firstPartial',
        'release',
        'finalResult',
        'reply',
        'speakRequested',
        'firstSpoken',
      ]);
      expect(
        perf.firstWhere((l) => l.contains(' press ')),
        endsWith(' lang=en'),
      );
      expect(
        perf.firstWhere((l) => l.contains(' consent ')),
        endsWith(' mode=cloud'),
      );
      final shape = RegExp(
        r'^Panda\[perf\]: (\w+ \+\d+ms \(\d+ms\)'
        r'( lang=(en|hi|gu)| mode=(onDevice|cloud))?|warmup \w+ \d+ms)$',
      );
      for (final l in perf) {
        expect(shape.hasMatch(l), isTrue, reason: l);
      }
      for (final l in lines) {
        for (final secret in ['Asha', 'secret', '1234', 'my name']) {
          expect(l.contains(secret), isFalse, reason: 'leaked in: $l');
        }
      }
    });
  });

  group('speech accuracy (synthetic recogniser events)', () {
    Future<void> press(WidgetTester tester, World w) async {
      unawaited(w.controller.pressMic());
      await flush(tester);
    }

    Future<void> settle(WidgetTester tester, World w) async {
      w.output.finish();
      await flush(tester);
      await tester.pump(PandaTalkController.happyRest);
    }

    for (final (lang, locale, words) in [
      ('en', 'en_IN', 'Hi, Panda! My name is Aarav Patel. Is it raining?'),
      ('hi', 'hi_IN', 'मेरा नाम आरव है, क्या आज बारिश होगी?'),
      ('gu', 'gu_IN', 'મારું નામ આરવ છે. આજે વરસાદ પડશે?'),
    ]) {
      pandaTest('$lang: names, punctuation and script reach Panda exactly as '
          'recognised, with the $locale recogniser', (tester, w) async {
        w.controller.setLanguage(lang);
        await press(tester, w);
        expect(w.input.lastLocale, locale);
        w.input.partial!(words.substring(0, 6));
        await w.controller.releaseMic();
        w.input.done!('  $words  ');
        await flush(tester);
        expect(w.chat.calls.single.text, words, reason: 'only trimmed');
        expect(w.chat.calls.single.locale, lang);
        await settle(tester, w);
      });
    }

    pandaTest('a partial result is never sent as if it were final', (
      tester,
      w,
    ) async {
      await press(tester, w);
      w.input.partial!('tell me');
      w.input.partial!('tell me about');
      await w.controller.releaseMic();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(w.chat.calls, isEmpty, reason: 'still waiting for the final');
      expect(w.state.phase, PandaPhase.listening);
      w.input.done!('tell me about elephants');
      await flush(tester);
      expect(w.chat.calls.single.text, 'tell me about elephants');
      await settle(tester, w);
    });

    pandaTest('a final result arriving well after the release still wins '
        'over the last partial', (tester, w) async {
      await press(tester, w);
      w.input.partial!('what do');
      await w.controller.releaseMic();
      await tester.pump(
        PandaTalkController.releaseWatchdog - const Duration(milliseconds: 1),
      );
      w.input.done!('what do pandas eat');
      await flush(tester);
      expect(w.chat.calls.single.text, 'what do pandas eat');
      await tester.pump(const Duration(seconds: 5)); // watchdog stays quiet
      expect(w.chat.calls, hasLength(1));
      await settle(tester, w);
    });

    pandaTest('a long pause while holding does not end the turn; words before '
        'and after the pause are both sent', (tester, w) async {
      await press(tester, w);
      w.input.partial!('I want a story');
      await tester.pump(
        const Duration(seconds: 6),
      ); // child thinks, still holding
      expect(w.state.phase, PandaPhase.listening);
      expect(w.state.problem, isNull);
      w.input.partial!('I want a story about a brave lion');
      await w.controller.releaseMic();
      w.input.done!('I want a story about a brave lion');
      await flush(tester);
      expect(w.chat.calls.single.text, 'I want a story about a brave lion');
      await settle(tester, w);
    });

    pandaTest('late callbacks from an older, cancelled session cannot change '
        'the newer conversation', (tester, w) async {
      await press(tester, w);
      final oldPartial = w.input.partial!;
      final oldDone = w.input.done!;
      final oldFailed = w.input.failed!;
      await w.controller.cancelMic();

      await press(tester, w);
      oldPartial('old words');
      oldDone('old words');
      oldFailed(SpeechInputError.network);
      await flush(tester);
      expect(w.state.heard, isEmpty);
      expect(w.state.phase, PandaPhase.listening);
      expect(w.state.problem, isNull);

      w.input.partial!('new words');
      await w.controller.releaseMic();
      w.input.done!('new words');
      await flush(tester);
      expect(w.chat.calls.single.text, 'new words');
      await settle(tester, w);
    });

    pandaTest('the language stays the same across repeated sessions', (
      tester,
      w,
    ) async {
      w.controller.setLanguage('gu');
      for (var turn = 0; turn < 3; turn++) {
        await press(tester, w);
        expect(w.input.lastLocale, 'gu_IN', reason: 'turn $turn');
        await w.controller.releaseMic();
        w.input.done!('નમસ્તે');
        await flush(tester);
        expect(w.chat.calls.last.locale, 'gu');
        await settle(tester, w);
      }
      expect(w.chat.calls, hasLength(3));
    });

    pandaTest('after a recogniser error the next press recovers with exactly '
        'one new session', (tester, w) async {
      await press(tester, w);
      w.input.failed!(SpeechInputError.failed);
      await w.controller.releaseMic();
      await flush(tester);
      final listens = w.input.listens;
      final prepares = w.input.prepares;
      await press(tester, w);
      await press(tester, w); // a second press while the first is live
      expect(w.input.listens, listens + 1);
      expect(w.input.prepares, prepares + 1, reason: 'set up again once');
      await w.controller.releaseMic();
      w.input.done!('hello');
      await flush(tester);
      expect(w.chat.calls.single.text, 'hello');
      await settle(tester, w);
    });

    pandaTest('the on-device check and the server consent request run side '
        'by side, and both decide', (tester, w) async {
      final gate = Completer<void>();
      final input = _SlowOnDeviceInput(gate)..onDevice = false;
      final container = ProviderContainer(
        overrides: [
          speechInputProvider.overrideWithValue(input),
          speechOutputProvider.overrideWithValue(w.output),
          companionChatRepositoryProvider.overrideWithValue(w.chat),
        ],
      );
      addTearDown(container.dispose);
      container.listen(pandaTalkControllerProvider, (_, _) {});
      final ctrl = container.read(pandaTalkControllerProvider.notifier);
      w.chat.consent = false;
      final refreshing = ctrl.refreshVoiceConsent();
      await flush(tester);
      expect(
        w.chat.consentChecks,
        1,
        reason: 'the server was asked before the platform answered',
      );
      gate.complete();
      await refreshing;
      expect(
        container.read(pandaTalkControllerProvider).voiceAllowed,
        isFalse,
        reason: 'cloud without consent',
      );
    });
  });
}

class _MockSpeechToText extends Mock implements SpeechToText {}

class _GatedPrepareInput extends FakeInput {
  _GatedPrepareInput(this.gate);
  final Completer<SpeechAvailability> gate;

  @override
  bool get permission => false;

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<SpeechAvailability> prepare() {
    prepares++;
    return gate.future;
  }
}

class _FailingOutput implements SpeechOutput {
  @override
  Future<SpeakOutcome> speak(
    String text, {
    required String languageCode,
    void Function()? onStart,
    void Function(SpokenWord word)? onWord,
  }) async => SpeakOutcome.failed;

  @override
  Future<void> stop() async {}
}

class _SlowOnDeviceInput extends FakeInput {
  _SlowOnDeviceInput(this.gate);
  final Completer<void> gate;

  @override
  Future<bool> onDeviceAvailable() async {
    onDeviceChecks++;
    await gate.future;
    return onDevice;
  }
}
