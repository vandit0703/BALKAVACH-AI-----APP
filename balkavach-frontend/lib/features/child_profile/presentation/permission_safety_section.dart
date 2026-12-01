import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../companion/data/panda_access_repository.dart';
import '../../learning/data/child_video_request_repository.dart';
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
    final requests = ref.watch(familyChildVideoRequestsProvider(requestKey));
    final panda = ref.watch(pandaAccessSettingsProvider(requestKey));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(l10n.permissionsSafetyTitle, style: context.text.titleLarge),
        _VideoRequestsCard(
          familyId: familyId,
          child: child,
          requests: requests,
        ),
        _PandaAccessCard(familyId: familyId, child: child, settings: panda),
      ],
    );
  }
}

class _VideoRequestsCard extends ConsumerStatefulWidget {
  const _VideoRequestsCard({
    required this.familyId,
    required this.child,
    required this.requests,
  });

  final String familyId;
  final ChildProfile child;
  final AsyncValue<List<ChildVideoPermissionRequest>> requests;

  @override
  ConsumerState<_VideoRequestsCard> createState() => _VideoRequestsCardState();
}

class _VideoRequestsCardState extends ConsumerState<_VideoRequestsCard> {
  final Set<String> _saving = {};

  Future<void> _decide(
    ChildVideoPermissionRequest request,
    String action,
  ) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _saving.add(request.id));
    try {
      await ref
          .read(childVideoRequestRepositoryProvider)
          .decide(
            familyId: widget.familyId,
            childId: widget.child.id,
            requestId: request.id,
            action: action,
          );
      ref.invalidate(
        familyChildVideoRequestsProvider((widget.familyId, widget.child.id)),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.videoRequestsDecisionSaved)),
        );
      }
    } on ApiException {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.videoRequestsSaveFailed)));
      }
    } finally {
      if (mounted) setState(() => _saving.remove(request.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      key: Key('permissions.videoRequests.${widget.child.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.ondemand_video_rounded, color: context.colors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.videoRequestsTitle,
                  style: context.text.titleMedium,
                ),
              ),
              if ((widget.requests.value ?? const []).any(
                (r) => r.status == 'pending',
              ))
                Chip(label: Text(l10n.videoPermissionPending)),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.videoRequestsSupervisedNote,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          switch (widget.requests) {
            AsyncData(:final value) when value.isEmpty => Text(
              l10n.videoRequestsEmpty,
            ),
            AsyncData(:final value) => Column(
              children: [
                for (final request in value) ...[
                  _VideoRequestRow(
                    request: request,
                    saving: _saving.contains(request.id),
                    onApprove: request.status == 'pending'
                        ? () => _decide(request, 'approve')
                        : null,
                    onReject: request.status == 'pending'
                        ? () => _decide(request, 'reject')
                        : null,
                  ),
                  if (request != value.last)
                    const Divider(height: AppSpacing.lg),
                ],
              ],
            ),
            AsyncError(:final error) => ErrorView(
              error: error,
              onRetry: () => ref.invalidate(
                familyChildVideoRequestsProvider((
                  widget.familyId,
                  widget.child.id,
                )),
              ),
            ),
            _ => const LinearProgressIndicator(),
          },
        ],
      ),
    );
  }
}

class _VideoRequestRow extends StatelessWidget {
  const _VideoRequestRow({
    required this.request,
    required this.saving,
    required this.onApprove,
    required this.onReject,
  });

  final ChildVideoPermissionRequest request;
  final bool saving;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = switch (request.status) {
      'pending' => l10n.videoPermissionPending,
      'approved' => l10n.videoPermissionApproved,
      _ => l10n.videoPermissionRejected,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Image.network(
                request.thumbnailUrl,
                width: 88,
                height: 56,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 88,
                  height: 56,
                  color: context.colors.surfaceContainerHighest,
                  child: const Icon(Icons.ondemand_video_rounded),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(request.title, style: context.text.titleSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Chip(label: Text(label)),
                ],
              ),
            ),
          ],
        ),
        if (request.status == 'pending') ...[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              spacing: AppSpacing.xs,
              children: [
                TextButton.icon(
                  key: Key('videoRequests.reject.${request.id}'),
                  onPressed: saving ? null : onReject,
                  icon: const Icon(Icons.close_rounded),
                  label: Text(l10n.videoPermissionReject),
                ),
                FilledButton.icon(
                  key: Key('videoRequests.approve.${request.id}'),
                  onPressed: saving ? null : onApprove,
                  icon: saving
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(l10n.videoPermissionApprove),
                ),
              ],
            ),
          ),
        ],
      ],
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
