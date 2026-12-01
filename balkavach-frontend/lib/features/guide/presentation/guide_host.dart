import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/buttons.dart';
import '../../authentication/domain/session.dart';
import '../../authentication/presentation/session_controller.dart';
import '../domain/guide_models.dart';
import 'guide_controller.dart';
import 'guide_target.dart';

/// The guide identity of [session] in [mode]: the parent's user id in Parent
/// Mode, the child's profile id in Child Mode, or null when [session] is not
/// signed in to that mode.
GuideIdentity? guideIdentityFor(GuideMode mode, Session? session) {
  if (session == null) return null;
  return switch (mode) {
    GuideMode.parent when session.isParent => GuideIdentity(
      GuideMode.parent,
      session.user.id,
    ),
    GuideMode.child when session.isChild && session.childId != null =>
      GuideIdentity(GuideMode.child, session.childId!),
    _ => null,
  };
}

/// App Guide: asks for [mode]'s tour to replay for the signed-in identity the
/// next time its home screen is on top. Returns false (and asks for nothing)
/// when the session is not in [mode].
bool requestGuideReplay(WidgetRef ref, GuideMode mode) {
  final identity = guideIdentityFor(
    mode,
    ref.read(sessionControllerProvider).value,
  );
  if (identity == null) return false;
  ref.read(guideControllerProvider.notifier).requestReplay(identity);
  return true;
}

/// Hosts the first-run welcome and the tour for one mode's home screen.
///
/// The welcome and tour are drawn in a layer above [child] inside the same
/// page, so anything pushed on top (screens, dialogs, celebrations, Parent
/// Gate) covers them. They are offered only while this page is the top route
/// and [atHome] is true, and only for the signed-in identity of [mode].
///
/// * A see-through route on top (a dialog, a sheet, the Panda celebration)
///   only pauses them: they stay under it, out of reach, and continue at the
///   same step when it closes.
/// * A full screen covering this page (a notification or deep link, Parent
///   Gate), this page leaving the tree, [atHome] turning false or the session
///   changing ends them: an open tour counts as skipped and never
///   re-interrupts; an unanswered welcome stays unseen.
class GuideHost extends ConsumerStatefulWidget {
  const GuideHost({
    required this.mode,
    required this.steps,
    required this.atHome,
    required this.child,
    super.key,
  });

  final GuideMode mode;
  final List<GuideStep> steps;

  /// True when the host is showing its mode's home (Parent Hub, child Home
  /// tab). The welcome and tours only run there.
  final bool atHome;
  final Widget child;

  @override
  ConsumerState<GuideHost> createState() => _GuideHostState();
}

class _GuideHostState extends ConsumerState<GuideHost> with RouteAware {
  PageRoute<dynamic>? _observedRoute;
  late final GuideController _controller;

  /// This mode's identity as of the last build, for [dispose] (which must
  /// not use `ref`).
  GuideIdentity? _lastIdentity;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(guideControllerProvider.notifier);
    ref.listenManual(sessionControllerProvider, (previous, next) {
      final before = _identityOf(previous?.value);
      if (before != null && before != _identityOf(next.value)) {
        _abortAfterFrame(before);
      }
      _scheduleEvaluate();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _observedRoute) {
      appRouteObserver.unsubscribe(this);
      _observedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
    // The overlay turns tickers off for a page only once an opaque route has
    // finished covering it; see-through routes (dialogs, the celebration)
    // leave them on. Depending on it here is how a full-screen cover is told
    // apart from a pause.
    if (!TickerMode.valuesOf(context).enabled) {
      final identity = _identity;
      if (identity != null) _abortAfterFrame(identity);
    }
    _scheduleEvaluate();
  }

  @override
  void didUpdateWidget(GuideHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.atHome != widget.atHome) _scheduleEvaluate();
  }

  @override
  void didPopNext() => _scheduleEvaluate();

  // A pushed route alone decides nothing: see-through routes pause the guide,
  // and an opaque one ends it once it covers this page (didChangeDependencies,
  // via TickerMode).

  /// Route and session notifications can arrive while the navigator is
  /// building (go_router updates its pages in build), when providers must not
  /// change: the guide is ended right after that frame. Until then it is
  /// already covered by the new screen. The controller outlives this host,
  /// so a host disposed meanwhile still ends its own identity's guide.
  void _abortAfterFrame(GuideIdentity identity) {
    final controller = _controller;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => controller.abort(identity))
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    // The page left the tree (replaced by a redirect or `go`): never leave
    // its guide open for a later host to pick up.
    final identity = _lastIdentity;
    if (identity != null) _abortAfterFrame(identity);
    super.dispose();
  }

  GuideIdentity? _identityOf(Session? session) =>
      guideIdentityFor(widget.mode, session);

  GuideIdentity? get _identity =>
      _identityOf(ref.read(sessionControllerProvider).value);

  void _scheduleEvaluate() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluate());
  }

  void _evaluate() {
    if (!mounted) return;
    final identity = _identity;
    if (identity == null) return;
    if (!widget.atHome) {
      _controller.abort(identity);
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (!_controller.startPendingReplay(identity, widget.steps)) {
      _controller.offerWelcome(identity, widget.steps);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(guideControllerProvider);
    final identity = _identityOf(ref.watch(sessionControllerProvider).value);
    _lastIdentity = identity;
    final mine =
        session != null && identity != null && session.identity == identity;
    return PopScope(
      canPop: !mine,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !mine) return;
        // System Back never traps the user: it closes the welcome ("Maybe
        // Later") or ends the tour.
        session.phase == GuidePhase.welcome
            ? _controller.dismissWelcome()
            : _controller.skip();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Keyboard and switch-access focus stays in the welcome or step
          // card: the covered controls cannot be reached (or activated) by
          // Tab. TalkBack is kept in the card by BlockSemantics in the layer.
          ExcludeFocus(excluding: mine, child: widget.child),
          if (mine)
            Positioned.fill(
              child: session.phase == GuidePhase.welcome
                  ? _GuideWelcome(mode: widget.mode)
                  : _GuideTourLayer(session: session),
            ),
        ],
      ),
    );
  }
}

/// Welcome screen: Start Tour or Maybe Later.
class _GuideWelcome extends ConsumerStatefulWidget {
  const _GuideWelcome({required this.mode});

  final GuideMode mode;

  @override
  ConsumerState<_GuideWelcome> createState() => _GuideWelcomeState();
}

class _GuideWelcomeState extends ConsumerState<_GuideWelcome> {
  bool _announced = false;

  /// Text scale above which the card switches to its compact spacing.
  static const _largeText = 1.3;

  /// The welcome never shrinks text below the normal size; past this point it
  /// scrolls instead (e.g. a phone in landscape with very large text).
  static const _minFitScale = 1.0;

  final _scroll = ScrollController();

  /// Text scale used inside the welcome: the user's own, lowered only as far
  /// as needed for the whole card (both buttons included) to fit unscrolled.
  double? _fitScale;

  /// What [_fitScale] was computed for (space, requested scale, locale).
  Object? _fitFor;

  /// Hidden until the fit is settled, so the card never visibly jumps.
  bool _fitted = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleFit() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitStep());

  /// One step of the fit: if the card still scrolls, lower the scale by the
  /// share of it that does not fit (rounded down to 0.05) and measure again
  /// next frame. Spacing and buttons do not scale, so each step undershoots
  /// and the scale only ever goes down: it settles in a few frames.
  void _fitStep() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final scale = _fitScale!;
    final overflow = position.maxScrollExtent;
    if (overflow <= 0.5 || scale <= _minFitScale) {
      if (!_fitted) setState(() => _fitted = true);
      return;
    }
    final share =
        position.viewportDimension / (position.viewportDimension + overflow);
    var next = ((scale * share) / 0.05).floorToDouble() * 0.05;
    if (next >= scale) next = scale - 0.05;
    setState(() => _fitScale = next < _minFitScale ? _minFitScale : next);
    _scheduleFit();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final controller = ref.read(guideControllerProvider.notifier);
    if (!_announced) {
      _announced = true;
      final direction = Directionality.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        SemanticsService.sendAnnouncement(
          View.of(context),
          l10n.guideWelcomeTitle,
          direction,
        );
      });
    }
    final media = MediaQuery.of(context);
    // Effective factor for body text (Android 14+ scales non-linearly).
    final requested = media.textScaler.scale(14) / 14;
    final large = requested > _largeText;
    return BlockSemantics(
      child: Semantics(
        key: const Key('guide.welcome'),
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: l10n.guideWelcomeTitle,
        child: ColoredBox(
          color: colors.scrim.withValues(alpha: 0.6),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final fitFor = (
                  constraints.biggest,
                  requested,
                  Localizations.localeOf(context),
                );
                if (fitFor != _fitFor) {
                  // New space, text size or language: start again from the
                  // user's own scale.
                  _fitFor = fitFor;
                  _fitScale = requested;
                  _fitted = false;
                  _scheduleFit();
                }
                final shrunk = _fitScale! < requested;
                return MediaQuery(
                  data: shrunk
                      ? media.copyWith(
                          textScaler: TextScaler.linear(_fitScale!),
                        )
                      : media,
                  child: Opacity(
                    opacity: _fitted ? 1 : 0,
                    child: _card(context, l10n, colors, controller, large),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme colors,
    GuideController controller,
    bool large,
  ) {
    // Large text: tighter spacing and no icon, so the words keep as much of
    // their size as possible. Every text and both buttons stay.
    final gap = large ? AppSpacing.sm : AppSpacing.md;
    return Center(
      child: SingleChildScrollView(
        controller: _scroll,
        padding: EdgeInsets.all(large ? AppSpacing.sm : AppSpacing.md),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: large ? 640 : 480),
          child: FocusScope(
            autofocus: true,
            child: Material(
              color: colors.surface,
              borderRadius: AppRadius.card,
              elevation: 6,
              child: Padding(
                padding: EdgeInsets.all(large ? AppSpacing.md : AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.guideWelcomeTitle,
                        key: const Key('guide.welcome.title'),
                        style: context.text.headlineSmall,
                      ),
                    ),
                    Text(l10n.guideWelcomeBody, style: context.text.bodyLarge),
                    Container(
                      padding: EdgeInsets.all(
                        large ? AppSpacing.sm + 4 : AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: AppRadius.input,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppSpacing.md,
                        children: [
                          if (!large)
                            Icon(Icons.tour_rounded, color: colors.primary),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: AppSpacing.xs,
                              children: [
                                Text(
                                  l10n.guideWelcomeCardTitle,
                                  style: context.text.titleMedium,
                                ),
                                Text(
                                  widget.mode == GuideMode.parent
                                      ? l10n.guideWelcomeCardBodyParent
                                      : l10n.guideWelcomeCardBodyChild,
                                  key: const Key('guide.welcome.card'),
                                  style: context.text.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    PrimaryButton(
                      key: const Key('guide.welcome.start'),
                      label: l10n.guideStartTour,
                      icon: Icons.play_arrow_rounded,
                      onPressed: controller.startTour,
                    ),
                    TextButton(
                      key: const Key('guide.welcome.later'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: controller.dismissWelcome,
                      child: Text(l10n.guideMaybeLater),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calls its listeners after every drawn frame (after layout and paint), so
/// the spotlight follows its target without a ticker that would keep frames
/// coming.
abstract final class _FrameWatcher {
  static final _listeners = <VoidCallback>{};
  static bool _installed = false;

  static void add(VoidCallback listener) {
    if (!_installed) {
      _installed = true;
      SchedulerBinding.instance.addPersistentFrameCallback((_) {
        for (final listener in _listeners.toList()) {
          listener();
        }
      });
    }
    _listeners.add(listener);
  }

  static void remove(VoidCallback listener) => _listeners.remove(listener);
}

/// The running tour: a dimmed layer with a cut-out around the current target
/// and a step card. Taps on the app below are blocked while it is shown.
class _GuideTourLayer extends ConsumerStatefulWidget {
  const _GuideTourLayer({required this.session});

  final GuideSession session;

  @override
  ConsumerState<_GuideTourLayer> createState() => _GuideTourLayerState();
}

class _GuideTourLayerState extends ConsumerState<_GuideTourLayer> {
  final _layerKey = GlobalKey(debugLabel: 'guideLayer');
  Rect? _rect;
  int? _scrolledFor;
  int? _announcedFor;
  bool _scrolling = false;
  bool _syncQueued = false;

  GuideTargetRegistry get _registry => ref.read(guideTargetRegistryProvider);
  GuideController get _controller => ref.read(guideControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _FrameWatcher.add(_onFrame);
  }

  @override
  void dispose() {
    _FrameWatcher.remove(_onFrame);
    super.dispose();
  }

  bool _available(GuideStep step) => _registry.boxOf(step.target) != null;

  RenderBox? get _layerBox {
    final object = _layerKey.currentContext?.findRenderObject();
    return object is RenderBox && object.hasSize ? object : null;
  }

  Rect? _measure(GuideStep step) {
    final target = _registry.boxOf(step.target);
    final layer = _layerBox;
    if (target == null || layer == null) return null;
    final topLeft = target.localToGlobal(Offset.zero, ancestor: layer);
    return topLeft & target.size;
  }

  void _onFrame() {
    if (!mounted || _scrolling || _syncQueued) return;
    final session = ref.read(guideControllerProvider);
    if (session == null || session.phase != GuidePhase.touring) return;
    final rect = _measure(session.step);
    if (rect != _rect || _scrolledFor != session.index) {
      _syncQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncQueued = false;
        _sync();
      });
    }
  }

  Future<void> _sync() async {
    if (!mounted) return;
    final session = ref.read(guideControllerProvider);
    if (session == null || session.phase != GuidePhase.touring) return;
    if (!_available(session.step)) {
      _controller.ensureAvailable(_available);
      return;
    }
    if (_scrolledFor != session.index) {
      _scrolledFor = session.index;
      final target = _registry.contextOf(session.step.target);
      if (target != null && target.mounted) {
        setState(() => _scrolling = true);
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        await Scrollable.ensureVisible(
          target,
          alignment: 0.4,
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 250),
        );
        if (!mounted) return;
        setState(() => _scrolling = false);
      }
    }
    final rect = _measure(session.step);
    final layer = _layerBox;
    if (rect == null || layer == null) return;
    if (!rect.overlaps(Offset.zero & layer.size)) {
      // Still off screen after scrolling: nothing to point at.
      _controller.next(_available);
      return;
    }
    if (rect != _rect) setState(() => _rect = rect);
    _announce(session);
  }

  void _announce(GuideSession session) {
    if (_announcedFor == session.index) return;
    _announcedFor = session.index;
    final l10n = AppLocalizations.of(context);
    final (current, total) = _counter(session);
    SemanticsService.sendAnnouncement(
      View.of(context),
      '${l10n.guideStepCounter(current, total)}. ${session.step.title(l10n)}',
      Directionality.of(context),
    );
  }

  /// Position among the steps that can be shown right now.
  (int, int) _counter(GuideSession session) {
    final shown = [
      for (var i = 0; i < session.steps.length; i++)
        if (i == session.index || _available(session.steps[i])) i,
    ];
    return (shown.indexOf(session.index) + 1, shown.length);
  }

  bool _hasEarlier(GuideSession s) => s.steps.take(s.index).any(_available);

  bool _hasLater(GuideSession s) => s.steps.skip(s.index + 1).any(_available);

  @override
  void didUpdateWidget(_GuideTourLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.index != widget.session.index) _rect = null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final session = widget.session;
    final rect = _scrolling ? null : _rect;
    final hole = rect?.inflate(6);
    return BlockSemantics(
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: l10n.guideTourLabel,
        child: LayoutBuilder(
          key: _layerKey,
          builder: (context, constraints) {
            final size = constraints.biggest;
            return Stack(
              children: [
                // Blocks taps on the app below; the highlighted control is
                // explained, not triggered, while the tour runs.
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // Not a control: without this TalkBack would offer a
                    // full-screen "double-tap to activate" that does nothing.
                    excludeFromSemantics: true,
                    onTap: () {},
                    child: CustomPaint(
                      painter: _SpotlightPainter(
                        hole: hole,
                        scrim: colors.scrim.withValues(alpha: 0.6),
                        ring: colors.primaryContainer,
                      ),
                    ),
                  ),
                ),
                if (hole != null)
                  _placeCard(
                    size: size,
                    hole: hole,
                    padding: MediaQuery.paddingOf(context),
                    card: _StepCard(
                      session: session,
                      counter: _counter(session),
                      hasBack: _hasEarlier(session),
                      isLast: !_hasLater(session),
                      onBack: () => _controller.back(_available),
                      onNext: () => _controller.next(_available),
                      onSkip: _controller.skip,
                      onDone: _controller.complete,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Puts the card below the target when there is more room there, above it
  /// otherwise; centred on the target and kept inside the screen.
  Widget _placeCard({
    required Size size,
    required Rect hole,
    required EdgeInsets padding,
    required Widget card,
  }) {
    const gap = 12.0;
    const margin = AppSpacing.md;
    final width = (size.width - margin * 2).clamp(0.0, 420.0);
    final left = (hole.center.dx - width / 2).clamp(
      margin,
      (size.width - width - margin).clamp(margin, double.infinity),
    );
    final below = size.height - hole.bottom - gap - margin - padding.bottom;
    final above = hole.top - gap - margin - padding.top;
    const minUseful = 140.0;
    if (below < minUseful && above < minUseful) {
      // Little room either way (very large target or text): centre it.
      return Positioned(
        left: left,
        width: width,
        top: padding.top + margin,
        bottom: padding.bottom + margin,
        child: Center(child: card),
      );
    }
    if (below >= above) {
      return Positioned(
        left: left,
        width: width,
        top: hole.bottom + gap,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: below),
          child: card,
        ),
      );
    }
    return Positioned(
      left: left,
      width: width,
      bottom: size.height - hole.top + gap,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: above),
        child: card,
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.session,
    required this.counter,
    required this.hasBack,
    required this.isLast,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
    required this.onDone,
  });

  final GuideSession session;
  final (int, int) counter;
  final bool hasBack;
  final bool isLast;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final step = session.step;
    const buttonSize = Size(48, 48);
    return FocusScope(
      autofocus: true,
      child: Material(
        key: Key('guide.step.${step.id}'),
        color: colors.surface,
        elevation: 6,
        borderRadius: AppRadius.card,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              Text(
                l10n.guideStepCounter(counter.$1, counter.$2),
                key: const Key('guide.counter'),
                style: context.text.labelMedium?.copyWith(
                  color: colors.primary,
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  step.title(l10n),
                  key: const Key('guide.title'),
                  style: context.text.titleLarge,
                ),
              ),
              Text(
                step.body(l10n),
                key: const Key('guide.body'),
                style: context.text.bodyMedium,
              ),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (!isLast)
                    TextButton(
                      key: const Key('guide.skip'),
                      style: TextButton.styleFrom(minimumSize: buttonSize),
                      onPressed: onSkip,
                      child: Text(l10n.guideSkip),
                    ),
                  if (hasBack)
                    OutlinedButton(
                      key: const Key('guide.back'),
                      style: OutlinedButton.styleFrom(minimumSize: buttonSize),
                      onPressed: onBack,
                      child: Text(l10n.guideBack),
                    ),
                  FilledButton(
                    key: Key(isLast ? 'guide.done' : 'guide.next'),
                    style: FilledButton.styleFrom(minimumSize: buttonSize),
                    onPressed: isLast ? onDone : onNext,
                    child: Text(isLast ? l10n.guideDone : l10n.guideNext),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({
    required this.hole,
    required this.scrim,
    required this.ring,
  });

  final Rect? hole;
  final Color scrim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final hole = this.hole;
    if (hole == null) {
      canvas.drawRect(full, Paint()..color = scrim);
      return;
    }
    final rrect = RRect.fromRectAndRadius(hole, const Radius.circular(14));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(full)
      ..addRRect(rrect);
    canvas
      ..drawPath(path, Paint()..color = scrim)
      ..drawRRect(
        rrect,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.hole != hole || old.scrim != scrim || old.ring != ring;
}
