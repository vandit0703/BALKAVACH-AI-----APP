import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../companion/data/panda_access_repository.dart';
import '../../learning/data/feed_permission_repository.dart';
import '../domain/family_models.dart';

class PermissionSafetySection extends ConsumerWidget {
  const PermissionSafetySection({
    required this.familyId,
    required this.child,
    super.key,
  });

  final String familyId;
  final ChildProfile child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final requestKey = (familyId, child.id);
    final feedPermission = ref.watch(
      familyChildFeedPermissionProvider(requestKey),
    );
    final panda = ref.watch(pandaAccessSettingsProvider(requestKey));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(l10n.permissionsSafetyTitle, style: context.text.titleLarge),
        _FeedAccessCard(
          familyId: familyId,
          child: child,
          permission: feedPermission,
        ),
        _PandaAccessCard(familyId: familyId, child: child, settings: panda),
      ],
    );
  }
}

/// Video & Shorts access: one server-side permission per child, asked for
/// once and changeable at any time. It replaces approving individual videos;
/// content-safety rules and the daily video time still apply on the server.
class _FeedAccessCard extends ConsumerStatefulWidget {
  const _FeedAccessCard({
    required this.familyId,
    required this.child,
    required this.permission,
  });

  final String familyId;
  final ChildProfile child;
  final AsyncValue<FeedPermission> permission;

  @override
  ConsumerState<_FeedAccessCard> createState() => _FeedAccessCardState();
}

class _FeedAccessCardState extends ConsumerState<_FeedAccessCard> {
  bool _saving = false;

  (String, String) get _key => (widget.familyId, widget.child.id);

  Future<void> _save(Future<FeedPermission> Function() change) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // Captured now: the parent may leave before the reply, and `ref` must not
    // be used after this widget is gone.
    final container = ProviderScope.containerOf(context, listen: false);
    final key = _key;
    setState(() => _saving = true);
    try {
      await change();
      messenger.showSnackBar(SnackBar(content: Text(l10n.feedAccessSaved)));
    } on ApiException {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.feedAccessSaveFailed)),
      );
    } finally {
      // Always show what the server now holds, never an optimistic guess.
      container.invalidate(familyChildFeedPermissionProvider(key));
      if (mounted) setState(() => _saving = false);
    }
  }

  void _set(FeedPermission current, FeedKind kind, bool enabled) {
    final repository = ref.read(feedPermissionRepositoryProvider);
    unawaited(
      _save(
        () => repository.set(
          familyId: widget.familyId,
          childId: widget.child.id,
          videosEnabled: kind == FeedKind.videos
              ? enabled
              : current.videosEnabled,
          shortsEnabled: kind == FeedKind.shorts
              ? enabled
              : current.shortsEnabled,
        ),
      ),
    );
  }

  void _decide(String action) {
    final repository = ref.read(feedPermissionRepositoryProvider);
    unawaited(
      _save(
        () => repository.decide(
          familyId: widget.familyId,
          childId: widget.child.id,
          action: action,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final childId = widget.child.id;
    final value = widget.permission.value;
    return AppCard(
      key: Key('permissions.feedAccess.$childId'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.ondemand_video_rounded, color: context.colors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.feedAccessTitle,
                  style: context.text.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.feedAccessParentDescription,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.feedAccessSafetyNote,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (value != null) ...[
            if (!value.available)
              Text(
                l10n.feedAccessUnavailable,
                key: Key('permissions.feed.unavailable.$childId'),
              ),
            if (value.isPending) ...[
              _PendingRequest(
                childName: widget.child.displayName,
                childId: childId,
                saving: _saving,
                onApprove: () => _decide('approve'),
                onReject: () => _decide('reject'),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            for (final kind in FeedKind.values)
              _FeedSwitch(
                key: Key('permissions.feed.${kind.name}.$childId'),
                title: kind == FeedKind.videos
                    ? l10n.feedAccessVideos
                    : l10n.feedAccessShorts,
                status: value.statusOf(kind),
                enabled: value.available && !_saving,
                onChanged: (on) => _set(value, kind, on),
              ),
          ] else if (widget.permission.hasError)
            ErrorView(
              error: widget.permission.error!,
              onRetry: () =>
                  ref.invalidate(familyChildFeedPermissionProvider(_key)),
            )
          else
            const LinearProgressIndicator(),
        ],
      ),
    );
  }
}

class _PendingRequest extends StatelessWidget {
  const _PendingRequest({
    required this.childName,
    required this.childId,
    required this.saving,
    required this.onApprove,
    required this.onReject,
  });

  final String childName;
  final String childId;
  final bool saving;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      key: Key('permissions.feed.pending.$childId'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: context.colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.feedAccessRequestBanner(childName),
            style: context.text.titleSmall?.copyWith(
              color: context.colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                TextButton.icon(
                  key: Key('permissions.feed.reject.$childId'),
                  onPressed: saving ? null : onReject,
                  icon: const Icon(Icons.close_rounded),
                  label: Text(l10n.videoPermissionReject),
                ),
                FilledButton.icon(
                  key: Key('permissions.feed.approve.$childId'),
                  onPressed: saving ? null : onApprove,
                  icon: const Icon(Icons.check_rounded),
                  label: Text(l10n.videoPermissionApprove),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedSwitch extends StatelessWidget {
  const _FeedSwitch({
    required this.title,
    required this.status,
    required this.enabled,
    required this.onChanged,
    super.key,
  });

  final String title;
  final FeedAccessStatus status;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = switch (status) {
      FeedAccessStatus.enabled => l10n.feedAccessStatusEnabled,
      FeedAccessStatus.pending => l10n.feedAccessStatusPending,
      FeedAccessStatus.disabled => l10n.feedAccessStatusDisabled,
    };
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(label),
      value: status == FeedAccessStatus.enabled,
      onChanged: enabled ? onChanged : null,
    );
  }
}

class _PandaAccessCard extends ConsumerStatefulWidget {
  const _PandaAccessCard({
    required this.familyId,
    required this.child,
    required this.settings,
  });

  final String familyId;
  final ChildProfile child;
  final AsyncValue<PandaAccessSettings> settings;

  @override
  ConsumerState<_PandaAccessCard> createState() => _PandaAccessCardState();
}

class _PandaAccessCardState extends ConsumerState<_PandaAccessCard> {
  bool _saving = false;

  Future<void> _change(
    PandaAccessSettings settings,
    String feature,
    bool value,
  ) async {
    final l10n = AppLocalizations.of(context);
    final next = switch (feature) {
      'chat' => settings.copyWith(chatEnabled: value),
      'voice' => settings.copyWith(voiceEnabled: value),
      'text' => settings.copyWith(textEnabled: value),
      _ => settings.copyWith(speechRecognitionEnabled: value),
    };
    setState(() => _saving = true);
    try {
      await ref
          .read(pandaAccessRepositoryProvider)
          .update(widget.familyId, next);
      ref.invalidate(
        pandaAccessSettingsProvider((widget.familyId, widget.child.id)),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.pandaAccessSaved)));
      }
    } on ApiException {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.pandaAccessSaveFailed)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      key: Key('permissions.pandaAccess.${widget.child.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.smart_toy_outlined, color: context.colors.tertiary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.pandaAccessTitle,
                  style: context.text.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.pandaAccessConsentNote,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          switch (widget.settings) {
            AsyncData(:final value) => Column(
              children: [
                _AccessSwitch(
                  key: Key('permissions.panda.chat.${widget.child.id}'),
                  title: l10n.pandaAccessChat,
                  value: value.chatEnabled,
                  saving: _saving,
                  onChanged: (v) => _change(value, 'chat', v),
                ),
                _AccessSwitch(
                  key: Key('permissions.panda.voice.${widget.child.id}'),
                  title: l10n.pandaAccessVoice,
                  value: value.voiceEnabled,
                  saving: _saving,
                  onChanged: (v) => _change(value, 'voice', v),
                ),
                _AccessSwitch(
                  key: Key('permissions.panda.text.${widget.child.id}'),
                  title: l10n.pandaAccessText,
                  value: value.textEnabled,
                  saving: _saving,
                  onChanged: (v) => _change(value, 'text', v),
                ),
                _AccessSwitch(
                  key: Key('permissions.panda.speech.${widget.child.id}'),
                  title: l10n.pandaAccessSpeechRecognition,
                  value: value.speechRecognitionEnabled,
                  saving: _saving,
                  onChanged: (v) => _change(value, 'speech', v),
                ),
              ],
            ),
            AsyncError(:final error) => ErrorView(
              error: error,
              onRetry: () => ref.invalidate(
                pandaAccessSettingsProvider((widget.familyId, widget.child.id)),
              ),
            ),
            _ => const LinearProgressIndicator(),
          },
        ],
      ),
    );
  }
}

class _AccessSwitch extends StatelessWidget {
  const _AccessSwitch({
    required this.title,
    required this.value,
    required this.saving,
    required this.onChanged,
    super.key,
  });

  final String title;
  final bool value;
  final bool saving;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    value: value,
    onChanged: saving ? null : onChanged,
  );
}
