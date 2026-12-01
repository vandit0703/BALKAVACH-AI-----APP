import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/guide_store.dart';
import '../domain/guide_models.dart';

enum GuidePhase { welcome, touring }

/// The welcome or tour currently shown, bound to one identity (and therefore
/// one mode) for its whole life.
class GuideSession {
  const GuideSession({
    required this.identity,
    required this.phase,
    required this.steps,
    this.index = 0,
  });

  final GuideIdentity identity;
  final GuidePhase phase;
  final List<GuideStep> steps;

  /// Current step while [phase] is [GuidePhase.touring].
  final int index;

  GuideStep get step => steps[index];

  GuideSession copyWith({GuidePhase? phase, int? index}) => GuideSession(
    identity: identity,
    phase: phase ?? this.phase,
    steps: steps,
    index: index ?? this.index,
  );
}

/// Runs the first-run welcome and the tours. Hosts ([GuideHost]) ask it to
/// offer the welcome or start a replay when their screen is on top; the overlay
/// moves through the steps. Every outcome is written to [GuideStore].
class GuideController extends Notifier<GuideSession?> {
  /// A replay asked for from the App Guide, started by the next host showing
  /// this exact identity (same mode and same parent or child).
  GuideIdentity? _pendingReplay;

  @override
  GuideSession? build() => null;

  GuideStore get _store => ref.read(guideStoreProvider);

  GuideIdentity? get pendingReplay => _pendingReplay;

  /// Shows the welcome if this identity never saw it. Nothing happens while
  /// another welcome or tour is open, or when auto-offer is off.
  void offerWelcome(GuideIdentity identity, List<GuideStep> steps) {
    _endOtherIdentity(identity);
    if (state != null || !ref.read(guideAutoOfferProvider)) return;
    if (_store.read(identity) != GuideProgress.unseen) return;
    state = GuideSession(
      identity: identity,
      phase: GuidePhase.welcome,
      steps: steps,
    );
  }

  /// App Guide: replay [identity]'s tour when its home screen is next on top.
  /// Only that identity's progress is touched; other parents, children and
  /// the other mode keep theirs.
  void requestReplay(GuideIdentity identity) => _pendingReplay = identity;

  /// Starts a requested replay if it was asked for [identity]. A replay asked
  /// for anyone else is dropped: that identity is not on screen any more (it
  /// signed out or switched mode), and it must never start later by surprise.
  /// Returns true when it started.
  bool startPendingReplay(GuideIdentity identity, List<GuideStep> steps) {
    _endOtherIdentity(identity);
    final pending = _pendingReplay;
    if (pending == null) return false;
    _pendingReplay = null;
    if (pending != identity || steps.isEmpty) return false;
    _begin(identity, steps);
    return true;
  }

  /// A welcome or tour left open by another identity (signed out or switched
  /// mode while it was showing) is ended, never shown to this one.
  void _endOtherIdentity(GuideIdentity identity) {
    final session = state;
    if (session != null && session.identity != identity) {
      abort(session.identity);
    }
  }

  /// "Start Tour" on the welcome.
  void startTour() {
    final session = state;
    if (session == null || session.phase != GuidePhase.welcome) return;
    _begin(session.identity, session.steps);
  }

  void _begin(GuideIdentity identity, List<GuideStep> steps) {
    if (steps.isEmpty) return;
    unawaited(_store.write(identity, GuideProgress.inProgress));
    state = GuideSession(
      identity: identity,
      phase: GuidePhase.touring,
      steps: steps,
    );
  }

  /// "Maybe Later" (or system Back on the welcome): never offered again.
  void dismissWelcome() => _finish(GuideProgress.dismissed);

  /// Moves to the next step whose target [isAvailable]; finishes the tour when
  /// there is none.
  void next(bool Function(GuideStep step) isAvailable) {
    final session = state;
    if (session == null || session.phase != GuidePhase.touring) return;
    for (var i = session.index + 1; i < session.steps.length; i++) {
      if (isAvailable(session.steps[i])) {
        state = session.copyWith(index: i);
        return;
      }
    }
    _finish(GuideProgress.completed);
  }

  /// Moves to the previous available step; stays put when there is none.
  void back(bool Function(GuideStep step) isAvailable) {
    final session = state;
    if (session == null || session.phase != GuidePhase.touring) return;
    for (var i = session.index - 1; i >= 0; i--) {
      if (isAvailable(session.steps[i])) {
        state = session.copyWith(index: i);
        return;
      }
    }
  }

  /// Moves off the current step if its target is not available (forward, or
  /// finishes when nothing is left).
  void ensureAvailable(bool Function(GuideStep step) isAvailable) {
    final session = state;
    if (session == null || session.phase != GuidePhase.touring) return;
    if (isAvailable(session.step)) return;
    next(isAvailable);
  }

  void skip() => _finish(GuideProgress.skipped);

  void complete() => _finish(GuideProgress.completed);

  /// Ends whatever [identity] has open because its screen is no longer on top
  /// or the session changed. An unanswered welcome stays unseen (it was never
  /// answered); an interrupted tour counts as skipped so it never re-interrupts.
  void abort(GuideIdentity identity) {
    // Called after a frame by hosts that may outlive the app's container
    // (tear-down): nothing is left to end then.
    if (!ref.mounted) return;
    final session = state;
    if (session == null || session.identity != identity) return;
    if (session.phase == GuidePhase.welcome) {
      state = null;
      return;
    }
    _finish(GuideProgress.skipped);
  }

  void _finish(GuideProgress outcome) {
    final session = state;
    if (session == null) return;
    state = null;
    unawaited(_store.write(session.identity, outcome));
  }
}

final guideControllerProvider =
    NotifierProvider<GuideController, GuideSession?>(GuideController.new);
