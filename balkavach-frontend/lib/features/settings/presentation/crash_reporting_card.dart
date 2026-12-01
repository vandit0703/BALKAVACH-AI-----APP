import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/diagnostics/crash_reporter.dart';
import '../../../core/storage/app_preferences.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../authentication/presentation/session_controller.dart';

/// The parent's crash-reporting choice for this phone (off by default).
class CrashReportingConsentController extends Notifier<bool> {
  @override
  bool build() => ref.watch(appPreferencesProvider).crashReportingEnabled;

  /// Saves the choice and applies it straight away. Only a signed-in parent
  /// may change it; returns `false` (and changes nothing) for anyone else.
  Future<bool> setEnabled(bool enabled) async {
    final session = ref.read(sessionControllerProvider).value;
    if (session == null || !session.isParent) return false;
    // Saved first, so the choice survives even if applying it fails.
    await ref.read(appPreferencesProvider).setCrashReportingEnabled(enabled);
    if (!ref.mounted) return true;
    state = enabled;
    await ref.read(crashReporterProvider).updateConsent(enabled);
    return true;
  }
}

final crashReportingConsentProvider =
    NotifierProvider<CrashReportingConsentController, bool>(
      CrashReportingConsentController.new,
    );

/// Optional crash reporting, under Privacy in Parent Settings. Shown to
/// parents only; Child Mode never sees or changes it.
class CrashReportingCard extends ConsumerStatefulWidget {
  const CrashReportingCard({super.key});

  @override
  ConsumerState<CrashReportingCard> createState() => _CrashReportingCardState();
}

class _CrashReportingCardState extends ConsumerState<CrashReportingCard> {
  bool _saving = false;

  Future<void> _change(bool enabled) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    var saved = false;
    try {
      saved = await ref
          .read(crashReportingConsentProvider.notifier)
          .setEnabled(enabled);
    } on Object {
      saved = false;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            !saved
                ? l10n.crashReportsSaveFailed
                : enabled
                ? l10n.crashReportsTurnedOn
                : l10n.crashReportsTurnedOff,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider).value;
    if (session == null || !session.isParent) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final reporter = ref.watch(crashReporterProvider);
    final enabled = ref.watch(crashReportingConsentProvider);
    final available = reporter.isAvailable;

    return AppCard(
      key: const Key('settings.crashReports'),
      color: colors.surfaceContainerLow,
      elevated: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          SwitchListTile(
            key: const Key('settings.crashReports.switch'),
            contentPadding: EdgeInsets.zero,
            secondary: CircleAvatar(
              radius: 22,
              backgroundColor: colors.secondaryContainer,
              child: Icon(
                Icons.bug_report_outlined,
                color: colors.onSecondaryContainer,
              ),
            ),
            title: Text(l10n.crashReportsTitle),
            subtitle: Text(
              available
                  ? l10n.crashReportsSubtitle
                  : l10n.crashReportsUnavailable,
            ),
            value: available && enabled,
            onChanged: !available || _saving ? null : _change,
          ),
          Theme(
            // No divider lines: the card already groups the content.
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('settings.crashReports.details'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(
                l10n.crashReportsWhatIsSent,
                style: context.text.titleSmall,
              ),
              children: [
                Text(l10n.crashReportsDetails, style: context.text.bodySmall),
                const SizedBox(height: AppSpacing.sm),
                Text(l10n.crashReportsScope, style: context.text.bodySmall),
              ],
            ),
          ),
          if (kCrashTestToolsEnabled && available && enabled) ...[
            // Test builds only (BALKAVACH_CRASH_TEST); never in store builds.
            OutlinedButton.icon(
              key: const Key('settings.crashReports.testCrash'),
              onPressed: reporter.sendTestCrash,
              icon: const Icon(Icons.warning_amber_rounded),
              label: Text(l10n.crashReportsTestCrash),
            ),
            OutlinedButton.icon(
              key: const Key('settings.crashReports.testNonFatal'),
              onPressed: () {
                if (!reporter.sendTestNonFatal()) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(l10n.crashReportsTestNonFatalSent)),
                  );
              },
              icon: const Icon(Icons.info_outline_rounded),
              label: Text(l10n.crashReportsTestNonFatal),
            ),
          ],
        ],
      ),
    );
  }
}
