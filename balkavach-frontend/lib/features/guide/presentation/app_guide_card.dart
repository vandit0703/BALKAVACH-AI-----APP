import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/buttons.dart';
import '../../authentication/presentation/session_controller.dart';
import '../domain/guide_models.dart';
import 'guide_host.dart';

/// "App Guide" card: replays [mode]'s tour for the signed-in identity on that
/// mode's home screen. Parent Help offers only the Parent tour and the child
/// Profile only the Child tour; the card is hidden when the session is not in
/// [mode], so a tour can never start in the wrong mode.
class AppGuideCard extends ConsumerWidget {
  const AppGuideCard({required this.mode, required this.buttonKey, super.key});

  final GuideMode mode;

  /// Stable key of the replay button (`help.appGuide.parentTour`,
  /// `profile.appGuide.start`).
  final Key buttonKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).value;
    if (guideIdentityFor(mode, session) == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final parent = mode == GuideMode.parent;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            spacing: AppSpacing.md,
            children: [
              Icon(Icons.tour_rounded, color: context.colors.primary),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.guideAppGuideTitle,
                    style: context.text.titleMedium,
                  ),
                ),
              ),
            ],
          ),
          Text(
            parent ? l10n.guideAppGuideBodyParent : l10n.guideAppGuideBodyChild,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SecondaryButton(
              key: buttonKey,
              dense: true,
              label: parent ? l10n.guideReplayParent : l10n.guideReplayChild,
              icon: Icons.play_arrow_rounded,
              onPressed: () {
                if (!requestGuideReplay(ref, mode)) return;
                // The home screen's guide host starts the tour once it is on
                // top again (Parent Hub, or the child Home tab).
                context.go(parent ? AppRoutes.parentHome : AppRoutes.childHome);
              },
            ),
          ),
        ],
      ),
    );
  }
}
