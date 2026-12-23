import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/responsive/breakpoints.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/async/refresh_quietly.dart';
import '../../../shared/validation/validators.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/brand_header.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/gamification.dart';
import '../../../shared/widgets/illustration.dart';
import '../../../shared/widgets/nav_tile.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/parent_pin_setup.dart';
import '../../../shared/widgets/parent_pin_setup.dart';
import '../../approvals/presentation/approval_providers.dart';
import '../../authentication/data/auth_repository.dart';
import '../../authentication/presentation/session_controller.dart';
import '../../child_profile/domain/family_models.dart';
import '../../child_profile/presentation/child_mode_launcher.dart';
import '../../child_profile/presentation/family_providers.dart';
import '../../guide/domain/guide_models.dart';
import '../../guide/presentation/guide_host.dart';
import '../../guide/presentation/guide_target.dart';
import '../../guide/presentation/guide_tours.dart';
import '../../missions/domain/mission_models.dart';
import '../../missions/presentation/mission_providers.dart';
import '../../notifications/domain/notification_category.dart';
import '../../notifications/presentation/notification_center_screen.dart';
import '../../rewards/data/rewards_repository.dart';
import '../../settings/presentation/settings_providers.dart';

class ParentHomeScreen extends ConsumerStatefulWidget {
  const ParentHomeScreen({super.key});

  @override
  ConsumerState<ParentHomeScreen> createState() => _ParentHomeScreenState();
}

class _ParentHomeScreenState extends ConsumerState<ParentHomeScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _pinChecked = false;

  Future<void> _ensureParentPin() async {
    if (_pinChecked || !mounted) return;
    _pinChecked = true;
    final session = ref.read(sessionControllerProvider).value;
    if (session == null || !session.isParent) return;
    try {
      final isSet = await ref.read(authRepositoryProvider).parentPinIsSet();
      if (!isSet && mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ParentPinSetupDialog(
            onSubmit: (pin) =>
                ref.read(authRepositoryProvider).setParentPin(pin),
          ),
        );
      }
    } on ApiException {
      // Keep the parent dashboard usable if status cannot be fetched temporarily.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref
        ..invalidate(parentUnreadNotificationCountProvider)
        ..invalidate(parentNotificationsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider).value;
    final family = ref.watch(currentFamilyProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureParentPin());

    return GuideHost(
      mode: GuideMode.parent,
      steps: parentTourSteps,
      // Offered once the hub knows whether a family exists, so the tour can
      // tell which steps apply.
      atHome: family.hasValue || family.hasError,
      child: Scaffold(
        appBar: AppBar(
          title: BrandTitle(title: l10n.parentHubTitle),
          actions: [
            const GuideTarget(
              id: GuideTargets.notificationsBell,
              child: NotificationBell(audience: NotificationAudience.parent),
            ),
            GuideTarget(
              id: GuideTargets.parentSettings,
              child: IconButton(
                key: const Key('parent.settings'),
                tooltip: l10n.settingsAppBar,
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => context.push(AppRoutes.parentSettings),
              ),
            ),
            GuideTarget(
              id: GuideTargets.parentSignOut,
              child: IconButton(
                key: const Key('parent.signOut'),
                tooltip: l10n.parentSignOut,
                icon: const Icon(Icons.logout_rounded),
                onPressed: () =>
                    ref.read(sessionControllerProvider.notifier).signOut(),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            ref
              ..invalidate(currentFamilyProvider)
              ..invalidate(parentUnreadNotificationCountProvider)
              ..invalidate(parentNotificationsProvider);
            await refreshQuietly(ref.read(currentFamilyProvider.future));
          },
          child: switch (family) {
            AsyncData(value: null) => _scroll([
              if (session != null)
                Text(
                  l10n.parentGreeting(session.user.fullName),
                  style: context.text.headlineMedium,
                ),
              const _CreateFamilyCard(),
            ]),
            AsyncData(value: final Family f) => _scroll([
              if (session != null)
                Text(
                  l10n.parentGreeting(session.user.fullName),
                  style: context.text.headlineMedium,
                ),
              _ConsentSyncNotice(familyId: f.id),
              _TimezoneSync(familyId: f.id),
              _QuickActions(familyId: f.id),
              _ChildrenSection(familyId: f.id),
              _MissionsSection(familyId: f.id),
            ]),
            AsyncError(:final error) => _scroll([
              ErrorView(
                error: error,
                onRetry: () => ref.invalidate(currentFamilyProvider),
              ),
            ]),
            _ => const LoadingView(),
          },
        ),
      ),
    );
  }

  Widget _scroll(List<Widget> children) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      ResponsiveContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: children,
        ),
      ),
    ],
  );
}

class _CreateFamilyCard extends ConsumerStatefulWidget {
  const _CreateFamilyCard();

  @override
  ConsumerState<_CreateFamilyCard> createState() => _CreateFamilyCardState();
}

class _CreateFamilyCardState extends ConsumerState<_CreateFamilyCard> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref.read(currentFamilyProvider.notifier).create(_name.text);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ParentPinSetupDialog(
          onSubmit: (pin) =>
              ref.read(authRepositoryProvider).setParentPin(pin),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) showErrorSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Text(l10n.familyCreateTitle, style: context.text.headlineSmall),
            Text(
              l10n.familyCreateBody,
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            AppTextField(
              fieldKey: const Key('family.name'),
              label: l10n.familyNameLabel,
              controller: _name,
              validator: Validators(l10n).familyName,
              maxLength: 160,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _create(),
            ),
            GuideTarget(
              id: GuideTargets.familyCreate,
              child: PrimaryButton(
                key: const Key('family.create'),
                label: l10n.familyCreateButton,
                loading: _busy,
                onPressed: _create,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConsentSyncNotice extends ConsumerWidget {
  const _ConsentSyncNotice({required this.familyId});

  final String familyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(consentSyncProvider(familyId));
    if (!sync.hasError) return const SizedBox.shrink();
    return InlineNotice(
      icon: Icons.sync_problem_rounded,
      message: AppLocalizations.of(context).consentSyncFailed,
    );
  }
}

/// Entry points to the approval inbox and the weekly report.
class _QuickActions extends ConsumerWidget {
  const _QuickActions({required this.familyId});

  final String familyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final pending = ref.watch(unreviewedCountProvider);
    final approvals = NavTile(
      key: const Key('parent.approvals'),
      icon: Icons.fact_check_rounded,
      tint: colors.tertiaryFixed,
      iconColor: colors.onTertiaryFixed,
      title: l10n.approvalsTitle,
      subtitle: pending == null
          ? l10n.approvalsOpen
          : l10n.approvalsPendingCount(pending),
      onTap: () => context.push(AppRoutes.parentApprovals),
    );
    final requests = ref.watch(pendingRedemptionCountProvider(familyId));
    final rewards = NavTile(
      key: const Key('parent.rewards'),
      icon: Icons.redeem_rounded,
      tint: colors.primaryFixed,
      iconColor: colors.primary,
      title: l10n.parentRewardsTitle,
      subtitle: requests == null
          ? l10n.parentRewardsSubtitle
          : l10n.parentRewardsRequestsCount(requests),
      onTap: () => context.push(AppRoutes.parentRewards),
    );
    final reports = NavTile(
      key: const Key('parent.reports'),
      icon: Icons.insights_rounded,
      tint: colors.secondaryContainer,
      iconColor: colors.onSecondaryContainer,
      title: l10n.reportsChartTitle,
      subtitle: l10n.reportsOpen,
      onTap: () => context.push(AppRoutes.parentReports),
    );
    final activity = NavTile(
      key: const Key('parent.activity'),
      icon: Icons.history_rounded,
      tint: colors.primaryFixed,
      iconColor: colors.primary,
      title: l10n.parentActivityTitle,
      subtitle: l10n.parentActivitySubtitle,
      onTap: () => context.push(AppRoutes.parentActivity),
    );
    final approvalsTarget = GuideTarget(
      id: GuideTargets.parentApprovals,
      child: approvals,
    );
    final rewardsTarget = GuideTarget(
      id: GuideTargets.parentRewards,
      child: rewards,
    );
    final reportsTarget = GuideTarget(
      id: GuideTargets.parentReports,
      child: reports,
    );
    final activityTarget = GuideTarget(
      id: GuideTargets.parentActivity,
      child: activity,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(
            spacing: AppSpacing.sm + 4,
            children: [
              approvalsTarget,
              rewardsTarget,
              reportsTarget,
              activityTarget,
            ],
          );
        }
        return Column(
          spacing: AppSpacing.md,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                Expanded(child: approvalsTarget),
                Expanded(child: rewardsTarget),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                Expanded(child: reportsTarget),
                Expanded(child: activityTarget),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ChildrenSection extends ConsumerWidget {
  const _ChildrenSection({required this.familyId});

  final String familyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final children = ref.watch(familyChildrenProvider(familyId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm + 4,
      children: [
        SectionHeader(
          title: l10n.childrenTitle,
          icon: Icons.family_restroom_rounded,
          trailing: GuideTarget(
            id: GuideTargets.childrenAdd,
            child: SecondaryButton(
              key: const Key('children.add'),
              dense: true,
              label: l10n.childrenAdd,
              icon: Icons.person_add_alt_1_rounded,
              onPressed: () => context.push(AppRoutes.parentNewChild),
            ),
          ),
        ),
        switch (children) {
          AsyncData(:final value) when value.isEmpty => EmptyView(
            message: l10n.childrenEmpty,
          ),
          AsyncData(:final value) => _ChildGrid(children: value),
          AsyncError(:final error) => ErrorView(
            error: error,
            onRetry: () => ref.invalidate(familyChildrenProvider(familyId)),
          ),
          _ => const LoadingView(),
        },
      ],
    );
  }
}

class _ChildGrid extends StatelessWidget {
  const _ChildGrid({required this.children});

  final List<ChildProfile> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 2 : 1;
        final width =
            (constraints.maxWidth - AppSpacing.md * (columns - 1)) / columns;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final (i, child) in children.indexed)
              SizedBox(
                width: width,
                child: _ChildCard(child: child, guideTarget: i == 0),
              ),
          ],
        );
      },
    );
  }
}

class _ChildCard extends ConsumerStatefulWidget {
  const _ChildCard({required this.child, this.guideTarget = false});

  final ChildProfile child;

  /// Only the first card's button is the tour's "Start child mode" target.
  final bool guideTarget;

  @override
  ConsumerState<_ChildCard> createState() => _ChildCardState();
}

class _ChildCardState extends ConsumerState<_ChildCard> {
  bool _busy = false;

  Future<void> _startChildMode() => confirmAndStartChildMode(
    context,
    ref,
    widget.child,
    onBusy: (busy) {
      if (mounted) setState(() => _busy = busy);
    },
  );

  Widget _asGuideTarget(Widget button) => widget.guideTarget
      ? GuideTarget(id: GuideTargets.childStart, child: button)
      : button;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final avatar = ref.watch(childAvatarProvider(widget.child.id));
    final headerRow = Row(
      children: [
        ChildAvatar(
          name: widget.child.displayName,
          option: avatar,
          size: 56,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            widget.child.displayName,
            style: context.text.titleLarge,
          ),
        ),
        IconButton(
          key: Key('child.activity.${widget.child.id}'),
          tooltip: l10n.parentActivityViewHistory,
          onPressed: () =>
              context.push(AppRoutes.parentChildActivity(widget.child.id)),
          icon: const Icon(Icons.history_rounded),
        ),
        Icon(
          Icons.chevron_right_rounded,
          color: context.colors.onSurfaceVariant,
        ),
      ],
    );
    return AppCard(
      onTap: () => context.push(AppRoutes.parentChild(widget.child.id)),
      semanticLabel: l10n.childOpenProfile(widget.child.displayName),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          widget.guideTarget
              ? GuideTarget(id: GuideTargets.childProfileCard, child: headerRow)
              : headerRow,
          _asGuideTarget(
            PrimaryButton(
              key: Key('child.start.${widget.child.id}'),
              label: l10n.childStartMode,
              icon: Icons.rocket_launch_rounded,
              loading: _busy,
              onPressed: _startChildMode,
            ),
          ),
        ],
      ),
    );
  }
}

/// Missions shown before "Show more": keeps a long list from building (and
/// scrolling past) hundreds of tiles on the Parent Hub.
const _kInitialMissions = 20;

class _MissionsSection extends ConsumerStatefulWidget {
  const _MissionsSection({required this.familyId});

  final String familyId;

  @override
  ConsumerState<_MissionsSection> createState() => _MissionsSectionState();
}

class _MissionsSectionState extends ConsumerState<_MissionsSection> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final familyId = widget.familyId;
    final missions = ref.watch(familyMissionsProvider(familyId));
    final children =
        ref.watch(familyChildrenProvider(familyId)).value ?? const [];
    final names = {for (final c in children) c.id: c.displayName};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm + 4,
      children: [
        SectionHeader(
          title: l10n.parentMissionsTitle,
          icon: Icons.rocket_launch_outlined,
          trailing: GuideTarget(
            id: GuideTargets.missionsNew,
            child: SecondaryButton(
              key: const Key('missions.new'),
              dense: true,
              label: l10n.parentMissionsNew,
              icon: Icons.add_rounded,
              onPressed: () => context.push(AppRoutes.parentNewMission),
            ),
          ),
        ),
        switch (missions) {
          AsyncData(:final value) when value.isEmpty => EmptyView(
            message: l10n.parentMissionsEmpty,
          ),
          AsyncData(:final value) => Column(
            spacing: AppSpacing.sm + 4,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final mission
                  in _showAll ? value : value.take(_kInitialMissions))
                _ParentMissionTile(
                  key: Key('mission.tile.${mission.id}'),
                  mission: mission,
                  assignee: mission.assignedChildId == null
                      ? l10n.missionForEveryone
                      : l10n.missionAssignedTo(
                          names[mission.assignedChildId] ?? '…',
                        ),
                ),
              if (!_showAll && value.length > _kInitialMissions)
                SecondaryButton(
                  key: const Key('missions.showMore'),
                  label: l10n.showMore,
                  icon: Icons.expand_more_rounded,
                  onPressed: () => setState(() => _showAll = true),
                ),
            ],
          ),
          AsyncError(:final error) => ErrorView(
            error: error,
            onRetry: () => ref.invalidate(familyMissionsProvider(familyId)),
          ),
          _ => const LoadingView(),
        },
      ],
    );
  }
}

class _ParentMissionTile extends StatelessWidget {
  const _ParentMissionTile({
    required this.mission,
    required this.assignee,
    super.key,
  });

  final Mission mission;
  final String assignee;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: l10n.parentMissionEdit(mission.title),
      onTap: () => context.push(AppRoutes.parentEditMission(mission.id)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mission.title, style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(
                  assignee,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          StarPill(count: mission.starReward),
          Icon(
            Icons.chevron_right_rounded,
            color: context.colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// Invisible: gives the family this phone's time zone once (see
/// [familyTimezoneSyncProvider]).
class _TimezoneSync extends ConsumerWidget {
  const _TimezoneSync({required this.familyId});

  final String familyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(familyTimezoneSyncProvider(familyId));
    return const SizedBox.shrink();
  }
}
