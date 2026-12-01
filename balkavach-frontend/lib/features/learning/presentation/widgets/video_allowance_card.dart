import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../guide/presentation/guide_target.dart';
import '../../../guide/presentation/guide_tours.dart';
import '../../data/video_feed_repository.dart';

class VideoAllowanceCard extends ConsumerWidget {
  const VideoAllowanceCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowanceAsync = ref.watch(videoAllowanceProvider);
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;

    return allowanceAsync.maybeWhen(
      data: (allowance) {
        final remainingMinutes = allowance.remainingMinutes;
        final hasTime =
            allowance.remainingSeconds > 0 && !allowance.isExhausted;

        // The margin sits outside the tour target so the spotlight hugs the
        // card itself (same layout as a Container margin).
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: GuideTarget(
            id: GuideTargets.allowanceCard,
            child: Container(
              key: const Key('watch.allowance.card'),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: hasTime
                    ? colors.primary.withValues(alpha: 0.08)
                    : colors.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hasTime
                      ? colors.primary.withValues(alpha: 0.25)
                      : colors.outline.withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: hasTime
                              ? colors.primary.withValues(alpha: 0.15)
                              : colors.outline.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          hasTime
                              ? Icons.hourglass_top_rounded
                              : Icons.lock_clock_rounded,
                          color: hasTime
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasTime
                                  ? l10n.videoAllowanceRemaining(
                                      remainingMinutes,
                                    )
                                  : l10n.videoAllowanceLocked,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: hasTime
                                    ? colors.primary
                                    : colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            // Only a server-reported free allowance is shown,
                            // with the server's own total (never a fixed 15).
                            if (allowance.freeAllowanceSeconds > 0)
                              Text(
                                l10n.videoFreeRemaining(
                                  (allowance.freeRemainingSeconds + 59) ~/ 60,
                                  (allowance.freeAllowanceSeconds + 59) ~/ 60,
                                ),
                                key: const Key('watch.allowance.free'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            if (allowance.missionRemainingSeconds > 0)
                              Text(
                                l10n.videoMissionRemaining(
                                  (allowance.missionRemainingSeconds + 59) ~/
                                      60,
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (!hasTime) ...[
                    const SizedBox(height: AppSpacing.sm),
                    FilledButton.tonal(
                      key: const Key('watch.allowance.toMissions'),
                      onPressed: () => context.go(AppRoutes.childMissions),
                      child: Text(l10n.videoGoToMissions),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}
