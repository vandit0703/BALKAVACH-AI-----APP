import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/responsive/breakpoints.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/brand_header.dart';
import '../../../shared/widgets/buttons.dart';
import '../../companion/presentation/panda_talk_sheet.dart';
import '../../guide/domain/guide_models.dart';
import '../../guide/presentation/guide_host.dart';
import '../../guide/presentation/guide_target.dart';
import '../../guide/presentation/guide_tours.dart';
import '../../notifications/domain/notification_category.dart';
import '../../notifications/presentation/notification_center_screen.dart';
import 'mission_approval_celebrator.dart';

/// Child-mode frame: brand header with Parent Gate, plus bottom navigation on
/// phones and a navigation rail on wide windows.
class ChildShell extends StatelessWidget {
  const ChildShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  static const _tabs = [
    AppRoutes.childHome,
    AppRoutes.childMissions,
    AppRoutes.childRewards,
    AppRoutes.childGarden,
    AppRoutes.childProfile,
  ];

  int get _index {
    for (var i = _tabs.length - 1; i > 0; i--) {
      if (location.startsWith(_tabs[i])) return i;
    }
    return 0;
  }

  void _go(BuildContext context, int index) => context.go(_tabs[index]);

  /// Marks tab [index] as its tour target and gives it a stable test key
  /// (`child.nav.home` …); the same ids are used by the bar and the rail.
  static Widget _navTarget(int index, Widget destination) {
    final id = GuideTargets.childNav[index];
    return GuideTarget(
      id: id,
      child: KeyedSubtree(key: Key(id), child: destination),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expanded = WindowSize.of(context) == WindowSize.expanded;
    final title = [
      l10n.watchTitle,
      l10n.missionsTitle,
      l10n.rewardsTitle,
      l10n.gardenTitle,
      l10n.profileTitle,
    ][_index];
    final destinations = [
      (Icons.home_outlined, Icons.home_rounded, l10n.navHome),
      (
        Icons.rocket_launch_outlined,
        Icons.rocket_launch_rounded,
        l10n.navMissions,
      ),
      (Icons.stars_outlined, Icons.stars_rounded, l10n.navRewards),
      (
        Icons.local_florist_outlined,
        Icons.local_florist_rounded,
        l10n.navGarden,
      ),
      (Icons.person_outline_rounded, Icons.person_rounded, l10n.navProfile),
    ];

    final appBar = AppBar(
      toolbarHeight: 68,
      title: BrandTitle(title: title),
      actions: const [
        GuideTarget(id: GuideTargets.pandaTalk, child: PandaTalkButton()),
        GuideTarget(
          id: GuideTargets.notificationsBell,
          child: NotificationBell(audience: NotificationAudience.child),
        ),
        GuideTarget(id: GuideTargets.parentGate, child: ParentGateButton()),
        SizedBox(width: AppSpacing.sm),
      ],
    );

    // The welcome and tour run only on the Home tab; switching tab ends them.
    Widget guided(Widget shell) => GuideHost(
      mode: GuideMode.child,
      steps: childTourSteps,
      atHome: _index == 0,
      child: shell,
    );

    if (expanded) {
      return guided(
        MissionApprovalCelebrator(
          child: Scaffold(
            appBar: appBar,
            body: SafeArea(
              top: false,
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _index,
                    onDestinationSelected: (i) => _go(context, i),
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      // A rail destination is not a widget: its icon is the
                      // tour target (only one of the two icons is built).
                      for (final (i, (icon, selected, label))
                          in destinations.indexed)
                        NavigationRailDestination(
                          icon: _navTarget(i, Icon(icon)),
                          selectedIcon: _navTarget(i, Icon(selected)),
                          label: Text(label),
                        ),
                    ],
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return guided(
      MissionApprovalCelebrator(
        child: Scaffold(
          appBar: appBar,
          body: child,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => _go(context, i),
            destinations: [
              for (final (i, (icon, selected, label)) in destinations.indexed)
                _navTarget(
                  i,
                  NavigationDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: label,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Leaves child mode through the parent sign-in screen (email + password,
/// verified by the server against this child's family). The button itself
/// grants nothing.
class ParentGateButton extends StatelessWidget {
  const ParentGateButton({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Labelled pill (Stitch) when the app bar has room; icon-only on small
    // phones, curved-edge screens or with large text so the title is not crushed.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final padding = MediaQuery.paddingOf(context);
    final usableWidth = MediaQuery.sizeOf(context).width - padding.horizontal;
    final compact = usableWidth / textScale < 420;
    void open() => context.push(AppRoutes.childParentGate);

    if (compact) {
      return IconButton.filledTonal(
        key: const Key('parentGate'),
        tooltip: l10n.parentGate,
        onPressed: open,
        icon: const Icon(Icons.lock_outline_rounded),
      );
    }
    return SecondaryButton(
      key: const Key('parentGate'),
      dense: true,
      label: l10n.parentGate,
      icon: Icons.lock_outline_rounded,
      onPressed: open,
    );
  }
}
