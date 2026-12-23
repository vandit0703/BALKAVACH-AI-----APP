import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../guide/domain/guide_models.dart';
import '../../guide/presentation/app_guide_card.dart';
import '../../missions/presentation/child_home_screen.dart';
import '../../onboarding/presentation/onboarding_controller.dart';
import '../../settings/presentation/settings_providers.dart';
import 'child_language.dart';

/// Child Profile: the dashboard that used to be Home.
///
/// Home is now the curated video experience, so the greeting, stats, mascot and
/// mission summary moved here unchanged — they are the same widgets, reused
/// rather than reimplemented, so nothing was lost in the move. Language choice
/// is added because this is now the child's own settings surface.
class ChildHomeProfileScreen extends ConsumerWidget {
  const ChildHomeProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const ChildDashboard(
      key: Key('profile.dashboard'),
      trailing: [
        _LanguageCard(),
        AppGuideCard(
          key: Key('profile.appGuide'),
          mode: GuideMode.child,
          buttonKey: Key('profile.appGuide.start'),
        ),
      ],
    );
  }
}

/// Language choice for the child, saved to the child's own account: it follows
/// them to any device and leaves the parent's and siblings' languages alone.
class _LanguageCard extends ConsumerWidget {
  const _LanguageCard();

  static const _languages = [
    ('en', 'English'),
    ('hi', 'हिन्दी'),
    ('gu', 'ગુજરાતી'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(appLocaleProvider).languageCode;

    return AppCard(
      key: const Key('profile.language'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          SectionHeader(title: l10n.settingsLanguage),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (code, label) in _languages)
                ChoiceChip(
                  key: Key('profile.language.$code'),
                  label: Text(label),
                  selected: current == code,
                  onSelected: (selected) async {
                    if (!selected || ref.read(settingsSavingProvider)) return;
                    try {
                      await ref
                          .read(childLanguageProvider.notifier)
                          .choose(code);
                    } on ApiException catch (error) {
                      if (context.mounted) showErrorSnackBar(context, error);
                    }
                  },
                ),
            ],
          ),
          Text(
            l10n.profileLanguageHelp,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
