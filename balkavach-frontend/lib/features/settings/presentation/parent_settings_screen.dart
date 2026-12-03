import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/responsive/breakpoints.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/platform/device_time_zone.dart';
import '../../../shared/platform/link_opener.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/brand_header.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/illustration.dart';
import '../../../shared/widgets/state_views.dart';
import '../../authentication/data/auth_repository.dart';
import '../../authentication/presentation/session_controller.dart';
import '../../child_profile/domain/family_models.dart';
import '../../child_profile/presentation/family_providers.dart';
import '../../onboarding/presentation/onboarding_controller.dart';
import '../../sharing/presentation/invite_screen.dart';
import '../data/settings_repository.dart';
import 'crash_reporting_card.dart';
import 'settings_providers.dart';

const languageNames = {'en': 'English', 'gu': 'ગુજરાતી', 'hi': 'हिन्दी'};

/// Parent Settings & Security (Stitch `parent_settings_security`).
///
/// Shows only controls the backend supports: account and family details,
/// linked children, notification preferences (`/settings/me`), app language
/// and consent records. Screen-time / bedtime locks, data export
/// and family deletion have no API yet and are not shown.
class ParentSettingsScreen extends ConsumerWidget {
  const ParentSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final family = ref.watch(currentFamilyProvider).value;
    return Scaffold(
      appBar: AppBar(title: BrandTitle(title: l10n.settingsAppBar)),
      body: ScrollablePage(
        spacing: AppSpacing.lg,
        children: [
          _SectionTitle(
            title: l10n.settingsFamilyAccount,
            trailing: family == null
                ? null
                : Text(
                    family.familyName.toUpperCase(),
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          _AccountCard(family: family),
          _SectionTitle(
            title: l10n.settingsSafety,
            icon: Icons.lock_outline_rounded,
          ),
          AppCard(
            child: _InfoRow(
              icon: Icons.verified_user_rounded,
              tint: context.colors.secondaryContainer,
              iconColor: context.colors.onSecondaryContainer,
              title: l10n.settingsApprovalTitle,
              subtitle: l10n.settingsApprovalBody,
              trailing: Chip(label: Text(l10n.settingsAlwaysOn)),
            ),
          ),
          _SectionTitle(
            title: l10n.settingsPreferences,
            icon: Icons.tune_rounded,
          ),
          _PreferencesCard(familyId: family?.id),
          const _SafetyCard(),
          AppCard(
            key: const Key('settings.invite'),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(builder: (_) => const InviteScreen()),
            ),
            child: _InfoRow(
              icon: Icons.group_add_rounded,
              tint: context.colors.primaryContainer,
              iconColor: context.colors.onPrimaryContainer,
              title: l10n.inviteTitle,
              subtitle: l10n.settingsInviteSubtitle,
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
          ),
          AppCard(
            key: const Key('settings.help'),
            onTap: () => context.push(AppRoutes.parentHelpSupport),
            child: _InfoRow(
              icon: Icons.help_outline_rounded,
              tint: context.colors.secondaryContainer,
              iconColor: context.colors.onSecondaryContainer,
              title: l10n.settingsHelpTitle,
              subtitle: l10n.settingsHelpSubtitle,
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
          ),
          if (family != null) _PrivacyCard(familyId: family.id),
          const CrashReportingCard(),
          AppCard(
            key: const Key('settings.deleteAccount'),
            onTap: () => _confirmDeleteAccount(context, ref),
            child: _InfoRow(
              icon: Icons.delete_forever_outlined,
              tint: context.colors.errorContainer,
              iconColor: context.colors.onErrorContainer,
              title: l10n.settingsDeleteAccount,
              subtitle: l10n.settingsDeleteAccountSubtitle,
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
          ),
          SecondaryButton(
            key: const Key('settings.logout'),
            label: l10n.settingsLogOut,
            icon: Icons.logout_rounded,
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).signOut(),
          ),
          Text(
            l10n.settingsFooter,
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.icon, this.trailing});

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: context.text.headlineSmall),
            ),
          ),
          if (trailing != null) Flexible(child: trailing!),
          if (icon != null) Icon(icon, color: context.colors.primary),
        ],
      ),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({required this.family});

  final Family? family;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final user = ref.watch(sessionControllerProvider).value?.user;
    final family = this.family;
    final children = family == null
        ? null
        : ref.watch(familyChildrenProvider(family.id));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          if (user != null)
            Row(
              children: [
                ChildAvatar(name: user.fullName, size: 56),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.fullName, style: context.text.titleLarge),
                      if (user.email != null)
                        Text(
                          user.email!,
                          style: context.text.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      if (family != null && family.createdBy == user.id)
                        Text(
                          l10n.settingsPrimaryAdmin,
                          style: context.text.labelSmall?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          if (family != null)
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm + 4,
                  children: [
                    SectionHeader(
                      title: l10n.settingsLinkedChildren,
                      trailing: TextButton.icon(
                        key: const Key('settings.addChild'),
                        onPressed: () => context.push(AppRoutes.parentNewChild),
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        label: Text(l10n.childrenAdd),
                      ),
                    ),
                    switch (children) {
                      AsyncData(:final value) when value.isEmpty => Text(
                        l10n.childrenEmpty,
                        style: context.text.bodyMedium,
                      ),
                      AsyncData(:final value) => Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final child in value) _LinkedChild(child: child),
                        ],
                      ),
                      AsyncError(:final error) => Text(
                        describeError(l10n, error),
                        style: context.text.bodyMedium,
                      ),
                      _ => const LinearProgressIndicator(),
                    },
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LinkedChild extends ConsumerWidget {
  const _LinkedChild({required this.child});

  final ChildProfile child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final avatar = ref.watch(childAvatarProvider(child.id));
    final age = child.ageOn(ref.watch(clockProvider)());
    return Material(
      color: context.colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: () => context.push(AppRoutes.parentChild(child.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, AppSpacing.md, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChildAvatar(
                name: child.displayName,
                option: avatar,
                size: 40,
                ring: false,
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(child.displayName, style: context.text.titleSmall),
                    if (age != null)
                      Text(
                        l10n.profileAge(age),
                        style: context.text.bodySmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.tint,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    super.key,
  });

  final IconData icon;
  final Color tint;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.text.titleMedium),
        if (subtitle != null)
          Text(
            subtitle!,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
      ],
    );
    final leading = CircleAvatar(
      radius: 22,
      backgroundColor: tint,
      child: Icon(icon, color: iconColor),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Narrow screens and large text: the control drops under the text
        // instead of squeezing it.
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final stacked =
            trailing != null && constraints.maxWidth / textScale < 300;
        final header = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            leading,
            const SizedBox(width: AppSpacing.md),
            Expanded(child: text),
            if (trailing != null && !stacked) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing!,
            ],
          ],
        );
        if (!stacked) return header;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            header,
            Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
          ],
        );
      },
    );
  }
}

class _PreferencesCard extends ConsumerWidget {
  const _PreferencesCard({required this.familyId});

  final String? familyId;

  Future<void> _update(
    BuildContext context,
    WidgetRef ref, {
    bool? push,
    bool? email,
  }) async {
    try {
      await ref
          .read(userSettingsProvider.notifier)
          .save(pushEnabled: push, emailNotificationsEnabled: email);
    } on ApiException catch (error) {
      if (context.mounted) showErrorSnackBar(context, error);
    }
  }

  Future<void> _chooseLanguage(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final current = ref.read(onboardingControllerProvider).languageCode;
    final code = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: RadioGroup<String>(
            groupValue: current,
            onChanged: (value) => Navigator.pop(context, value),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(
                    l10n.settingsLanguage,
                    style: context.text.titleLarge,
                  ),
                ),
                for (final MapEntry(key: code, value: name)
                    in languageNames.entries)
                  RadioListTile<String>(
                    key: Key('settings.language.$code'),
                    value: code,
                    title: Text(name),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (code == null || code == current) return;
    await ref.read(onboardingControllerProvider.notifier).chooseLanguage(code);
    // The app language changes immediately on this device; saving it to the
    // account is best effort.
    try {
      await ref.read(userSettingsProvider.notifier).save(languageCode: code);
    } on ApiException catch (error) {
      if (context.mounted) showErrorSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final settings = ref.watch(userSettingsProvider);
    final saving = ref.watch(settingsSavingProvider);
    final language =
        languageNames[ref.watch(onboardingControllerProvider).languageCode] ??
        languageNames['en']!;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          _InfoRow(
            icon: Icons.translate_rounded,
            tint: colors.surfaceContainerHigh,
            iconColor: colors.primary,
            title: l10n.settingsLanguage,
            subtitle: language,
            trailing: SecondaryButton(
              key: const Key('settings.language'),
              dense: true,
              label: l10n.settingsChange,
              onPressed: saving ? null : () => _chooseLanguage(context, ref),
            ),
          ),
          if (familyId != null) ...[
            const Divider(height: 1),
            _TimezoneRow(familyId: familyId!, saving: saving),
          ],
          const Divider(height: 1),
          switch (settings) {
            AsyncData(:final value) => Column(
              children: [
                SwitchListTile(
                  key: const Key('settings.push'),
                  contentPadding: EdgeInsets.zero,
                  secondary: CircleAvatar(
                    radius: 22,
                    backgroundColor: colors.surfaceContainerHigh,
                    child: Icon(
                      Icons.notifications_active_rounded,
                      color: colors.primary,
                    ),
                  ),
                  title: Text(l10n.settingsPush),
                  subtitle: Text(l10n.settingsPushBody),
                  value: value.pushEnabled,
                  onChanged: saving
                      ? null
                      : (v) => _update(context, ref, push: v),
                ),
                if (familyId != null)
                  ListTile(
                    key: const Key('settings.notificationPreferences'),
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 22,
                      backgroundColor: colors.surfaceContainerHigh,
                      child: Icon(Icons.tune_rounded, color: colors.primary),
                    ),
                    title: Text(l10n.notifPrefsTitle),
                    subtitle: Text(l10n.notifPrefsEntrySubtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () =>
                        context.push(AppRoutes.parentNotificationSettings),
                  ),
                if (familyId != null)
                  ListTile(
                    key: const Key('settings.pandaVoiceConsent'),
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 22,
                      backgroundColor: colors.surfaceContainerHigh,
                      child: Icon(Icons.mic_rounded, color: colors.primary),
                    ),
                    title: Text(l10n.pandaConsentTitle),
                    subtitle: Text(l10n.pandaConsentEntrySubtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () =>
                        context.push(AppRoutes.parentPandaVoiceConsent),
                  ),
                if (familyId != null)
                  ListTile(
                    key: const Key('settings.pandaChatAccess'),
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 22,
                      backgroundColor: colors.surfaceContainerHigh,
                      child: Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: colors.primary,
                      ),
                    ),
                    title: Text(l10n.pandaChatAccessTitle),
                    subtitle: Text(l10n.pandaChatAccessEntrySubtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(AppRoutes.parentPandaChatAccess),
                  ),
                const SizedBox(height: AppSpacing.sm),
                _InfoRow(
                  key: const Key('settings.email'),
                  icon: Icons.mail_outline_rounded,
                  tint: colors.surfaceContainerHigh,
                  iconColor: colors.onSurfaceVariant,
                  title: l10n.settingsEmail,
                  subtitle: l10n.settingsEmailBody,
                ),
              ],
            ),
            AsyncError(:final error) => ErrorView(
              error: error,
              onRetry: () => ref.invalidate(userSettingsProvider),
            ),
            _ => const LoadingView(),
          },
        ],
      ),
    );
  }
}

class _PrivacyCard extends ConsumerWidget {
  const _PrivacyCard({required this.familyId});

  final String familyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final consents = ref.watch(familyConsentsProvider(familyId));
    final locale = Localizations.localeOf(context).toLanguageTag();

    return AppCard(
      color: colors.surfaceContainerLow,
      elevated: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm + 4,
        children: [
          _InfoRow(
            icon: Icons.shield_outlined,
            tint: colors.secondaryContainer,
            iconColor: colors.onSecondaryContainer,
            title: l10n.settingsPrivacyTitle,
            subtitle: l10n.settingsPrivacyBody,
          ),
          switch (consents) {
            AsyncData(:final value) when value.isEmpty => Text(
              l10n.settingsNoConsents,
              style: context.text.bodySmall,
            ),
            AsyncData(:final value) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xs,
              children: [
                for (final consent in value)
                  Text(
                    l10n.settingsConsentRow(
                      consent.documentVersion,
                      consent.acceptedAt == null
                          ? '—'
                          : DateFormat.yMMMd(
                              locale,
                            ).format(consent.acceptedAt!.toLocal()),
                      consent.isActive
                          ? l10n.settingsConsentActive
                          : l10n.settingsConsentRevoked,
                    ),
                    style: context.text.bodySmall,
                  ),
              ],
            ),
            AsyncError(:final error) => Text(
              describeError(l10n, error),
              style: context.text.bodySmall,
            ),
            _ => const LinearProgressIndicator(),
          },
          const Divider(height: 1),
          // Withdrawal paths that exist today: per-child microphone consent,
          // or deleting the account (the existing deletion flow). There is no
          // in-app revoke of the parent terms on its own: the app cannot run
          // without it, and onboarding would record it again.
          Text(
            l10n.settingsWithdrawConsent,
            key: const Key('settings.withdrawConsent'),
            style: context.text.titleSmall,
          ),
          Text(l10n.settingsWithdrawConsentBody, style: context.text.bodySmall),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              TextButton.icon(
                key: const Key('settings.withdrawConsent.microphone'),
                onPressed: () =>
                    context.push(AppRoutes.parentPandaVoiceConsent),
                icon: const Icon(Icons.mic_off_rounded, size: 20),
                label: Text(l10n.settingsWithdrawConsentMicrophone),
              ),
              TextButton.icon(
                key: const Key('settings.withdrawConsent.delete'),
                style: TextButton.styleFrom(foregroundColor: colors.error),
                onPressed: () => _confirmDeleteAccount(context, ref),
                icon: const Icon(Icons.delete_forever_outlined, size: 20),
                label: Text(l10n.settingsWithdrawConsentDelete),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Zones offered in the picker, plus the phone's own zone when it differs.
const _commonTimezones = [
  'Asia/Kolkata',
  'Asia/Dubai',
  'Asia/Karachi',
  'Asia/Dhaka',
  'Asia/Kathmandu',
  'Asia/Singapore',
  'Europe/London',
  'Europe/Paris',
  'Africa/Nairobi',
  'America/New_York',
  'America/Chicago',
  'America/Los_Angeles',
  'Australia/Sydney',
  'UTC',
];

class _TimezoneRow extends ConsumerWidget {
  const _TimezoneRow({required this.familyId, required this.saving});

  final String familyId;
  final bool saving;

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    FamilySettings current,
  ) async {
    final l10n = AppLocalizations.of(context);
    final device = await ref.read(deviceTimeZoneProvider).current();
    if (!context.mounted) return;
    final zone = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                l10n.settingsTimezone,
                style: context.text.titleLarge,
              ),
            ),
            if (device != null && device != current.timezone)
              ListTile(
                key: const Key('settings.timezone.device'),
                leading: const Icon(Icons.smartphone_rounded),
                title: Text(l10n.settingsTimezoneUseDevice(device)),
                onTap: () => Navigator.pop(context, device),
              ),
            for (final name in _commonTimezones)
              ListTile(
                key: Key('settings.timezone.$name'),
                title: Text(name),
                trailing: name == current.timezone
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(context, name),
              ),
          ],
        ),
      ),
    );
    if (zone == null || zone == current.timezone || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .saveTimezone(familyId, current, zone);
      ref.invalidate(familySettingsProvider(familyId));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.settingsTimezoneSaved)));
    } on ApiException catch (error) {
      if (context.mounted) showErrorSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final settings = ref.watch(familySettingsProvider(familyId));
    final current = settings.value;
    return _InfoRow(
      icon: Icons.public_rounded,
      tint: colors.surfaceContainerHigh,
      iconColor: colors.primary,
      title: l10n.settingsTimezone,
      subtitle: switch (settings) {
        AsyncData(:final value) => value.timezone ?? 'UTC',
        AsyncError() => l10n.errorGeneric,
        _ => l10n.loading,
      },
      trailing: SecondaryButton(
        key: const Key('settings.timezone'),
        dense: true,
        label: l10n.settingsChange,
        onPressed: saving || current == null
            ? null
            : () => _choose(context, ref, current),
      ),
    );
  }
}

/// Plain-language statements about privacy and safety. Each one describes
/// something the system actually enforces.
class _SafetyCard extends ConsumerWidget {
  const _SafetyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final points = [
      l10n.safetyPointFamilyOnly,
      l10n.safetyPointPhotos,
      l10n.safetyPointChildMode,
      l10n.safetyPointApprovals,
      // Not shown: safetyPointNotifications ("never show your child's name")
      // is false (task submissions name the child). safetyPointNoAds now says
      // YouTube may show its own ads, but stays hidden until legal review of
      // the ad disclosures (docs/release/legal-review-register.md).
    ];
    return AppCard(
      key: const Key('settings.safety'),
      color: colors.surfaceContainerLow,
      elevated: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm + 4,
        children: [
          _InfoRow(
            icon: Icons.health_and_safety_outlined,
            tint: colors.secondaryContainer,
            iconColor: colors.onSecondaryContainer,
            title: l10n.settingsPrivacySafetyTitle,
          ),
          for (final point in points)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: colors.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(point, style: context.text.bodyMedium)),
              ],
            ),
          const Divider(height: 1),
          Text(l10n.settingsSavedWhereTitle, style: context.text.titleSmall),
          Text(l10n.settingsSavedAccount, style: context.text.bodySmall),
          Text(l10n.settingsSavedDevice, style: context.text.bodySmall),
          const Divider(height: 1),
          ListTile(
            key: const Key('settings.privacyPolicy'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.privacy_tip_outlined, size: 20),
            title: Text(l10n.settingsPrivacyPolicy),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => _openLegalLink(
              context,
              ref,
              ref.read(appConfigProvider).privacyPolicyUri,
            ),
          ),
          ListTile(
            key: const Key('settings.termsOfService'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.description_outlined, size: 20),
            title: Text(l10n.settingsTermsOfService),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => _openLegalLink(
              context,
              ref,
              ref.read(appConfigProvider).termsUri,
            ),
          ),
          ListTile(
            key: const Key('settings.contactGrievance'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.support_agent_rounded, size: 20),
            title: Text(l10n.settingsContactGrievance),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => _openLegalLink(
              context,
              ref,
              ref.read(appConfigProvider).contactUri,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a published legal page in the browser; says so when nothing could.
Future<void> _openLegalLink(
  BuildContext context,
  WidgetRef ref,
  Uri uri,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = AppLocalizations.of(context).learnOpenFailed;
  if (await ref.read(linkOpenerProvider).open(uri)) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(failed)));
}

/// Account deletion. Three confirmed outcomes are kept apart:
/// * not deleted (wrong password, rate limit, server error): the account is
///   still active, the dialog stays open with the reason;
/// * deleted ([AccountDeletionOutcome.completed]) or deleted with photo
///   cleanup still queued ([AccountDeletionOutcome.cleanupPending]): every
///   session is already revoked, so local credentials are dropped, the app
///   returns to the signed-out state and a truthful message is shown.
/// A lost connection leaves the outcome unknown: the request is never re-sent
/// automatically; "Check status" asks the server (read-only) whether this
/// session still works.
Future<void> _confirmDeleteAccount(BuildContext context, WidgetRef ref) {
  // Captured now: after sign-out this screen is torn down, while the app-level
  // messenger and these objects stay valid.
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final repository = ref.read(authRepositoryProvider);
  final sessionController = ref.read(sessionControllerProvider.notifier);
  final accessToken = ref.read(sessionControllerProvider).value?.accessToken;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteAccountDialog(
      repository: repository,
      accessToken: accessToken,
      onDeleted: (outcome) async {
        await sessionController.signOutAfterAccountDeletion();
        messenger.showSnackBar(
          SnackBar(
            key: const Key('settings.deleteDone'),
            duration: const Duration(seconds: 8),
            content: Text(
              outcome == AccountDeletionOutcome.cleanupPending
                  ? l10n.settingsDeleteDoneCleanupPending
                  : l10n.settingsDeleteDone,
            ),
          ),
        );
      },
    ),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({
    required this.repository,
    required this.accessToken,
    required this.onDeleted,
  });

  final AuthRepository repository;
  final String? accessToken;

  /// Called after the dialog has closed; `null` = deleted, cleanup unknown.
  final Future<void> Function(AccountDeletionOutcome? outcome) onDeleted;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  String? _error;
  String? _notice;
  bool _submitting = false;
  bool _unknown = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _finish(AccountDeletionOutcome? outcome) async {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
    await widget.onDeleted(outcome);
  }

  Future<void> _delete() async {
    if (_submitting) return; // a double tap must not send twice
    setState(() {
      _submitting = true;
      _error = null;
      _notice = null;
    });
    try {
      final outcome = await widget.repository.deleteAccount(_password.text);
      if (mounted) await _finish(outcome);
    } on NetworkException {
      _markUnknown();
    } on RequestTimeoutException {
      _markUnknown();
    } on ApiException catch (e) {
      // The server answered and refused: nothing was deleted.
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    }
  }

  /// The request may or may not have reached the server.
  void _markUnknown() {
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _unknown = true;
    });
  }

  Future<void> _checkStatus() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    final token = widget.accessToken;
    final revoked = token == null
        ? null
        : await widget.repository.sessionRevoked(accessToken: token);
    if (!mounted) return;
    if (revoked == true) {
      // Deleted; whether photo cleanup finished is not known here.
      await _finish(null);
      return;
    }
    setState(() {
      _submitting = false;
      if (revoked == false) {
        _unknown = false;
        _notice = AppLocalizations.of(context).settingsDeleteStillActive;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: Text(l10n.settingsDeleteConfirmTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Text(l10n.settingsDeleteConfirmBody),
            if (_unknown)
              Text(
                l10n.settingsDeleteUnconfirmed,
                key: const Key('settings.deleteUnconfirmed'),
                style: TextStyle(color: error),
              ),
            if (_notice != null)
              Text(_notice!, key: const Key('settings.deleteNotice')),
            TextField(
              key: const Key('settings.deletePassword'),
              controller: _password,
              obscureText: true,
              enabled: !_unknown && !_submitting,
              decoration: InputDecoration(
                labelText: l10n.settingsDeletePasswordLabel,
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        if (_unknown)
          FilledButton(
            key: const Key('settings.deleteCheckStatus'),
            onPressed: _submitting ? null : _checkStatus,
            child: Text(l10n.settingsDeleteCheckStatus),
          )
        else
          FilledButton(
            key: const Key('settings.deleteConfirm'),
            style: FilledButton.styleFrom(backgroundColor: error),
            onPressed: _submitting ? null : _delete,
            child: Text(l10n.settingsDeleteAction),
          ),
      ],
    );
  }
}
