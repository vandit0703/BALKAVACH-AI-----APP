import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../authentication/presentation/session_controller.dart';
import '../../data/feed_permission_repository.dart';

/// Shows [child] (a video or Shorts feed) only while a parent has enabled
/// [kind] for the signed-in child; otherwise explains why and lets the child
/// ask once.
///
/// This is presentation only. The server lists nothing and refuses playback
/// for a feed that is not enabled, so nothing leaks if this widget is skipped.
class FeedAccessGate extends ConsumerWidget {
  const FeedAccessGate({
    required this.kind,
    required this.child,
    this.fullScreen = false,
    super.key,
  });

  final FeedKind kind;
  final Widget child;

  /// The gated feed is a full-screen route (the Shorts player): the
  /// explanation then gets its own page with a back button.
  final bool fullScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionState = ref.watch(sessionControllerProvider);
    // Until the session is known nothing is built, so a feed never starts
    // loading for a child whose access has not been checked yet.
    if (!sessionState.hasValue) {
      return fullScreen
          ? Scaffold(appBar: AppBar(), body: const LoadingView())
          : const LoadingView();
    }
    final session = sessionState.value;
    // The feeds are child-only; a parent never reaches them.
    if (session == null || !session.isChild) return child;
    final permission = ref.watch(childFeedPermissionProvider);
    // A refresh keeps the last answer, so the feed underneath is not rebuilt
    // (and its paging lost) every time the permission is re-read.
    final value = permission.value;
    final Widget body;
    if (value != null) {
      if (value.allows(kind)) return child;
      body = ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          FeedAccessRequestPanel(kinds: {kind}, permission: value),
        ],
      );
    } else if (permission.hasError) {
      body = ErrorView(
        key: Key('feedAccess.error.${kind.name}'),
        error: permission.error!,
        onRetry: () => ref.invalidate(childFeedPermissionProvider),
      );
    } else {
      body = const LoadingView();
    }
    if (!fullScreen) return body;
    return Scaffold(appBar: AppBar(), body: body);
  }
}

/// Home's notice for the feeds a parent has not enabled. Nothing is shown
/// once both are on, while loading, or on error (the feeds show their own).
class ChildFeedAccessBanner extends ConsumerWidget {
  const ChildFeedAccessBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(childFeedPermissionProvider).value;
    if (value == null) return const SizedBox.shrink();
    final locked = {
      for (final kind in FeedKind.values)
        if (!value.allows(kind)) kind,
    };
    if (locked.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: FeedAccessRequestPanel(kinds: locked, permission: value),
    );
  }
}

/// The child's explanation and one-time request for [kinds].
class FeedAccessRequestPanel extends ConsumerStatefulWidget {
  const FeedAccessRequestPanel({
    required this.kinds,
    required this.permission,
    super.key,
  });

  final Set<FeedKind> kinds;
  final FeedPermission permission;

  @override
  ConsumerState<FeedAccessRequestPanel> createState() =>
      _FeedAccessRequestPanelState();
}

class _FeedAccessRequestPanelState
    extends ConsumerState<FeedAccessRequestPanel> {
  bool _sending = false;

  Future<void> _ask() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // Captured now: the child may leave the screen before the reply, and
    // `ref` must not be used after this widget is gone.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _sending = true);
    try {
      await container.read(feedPermissionRepositoryProvider).request();
      messenger.showSnackBar(SnackBar(content: Text(l10n.videoPermissionSent)));
    } on ApiException {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.videoPermissionFailed)),
      );
    } finally {
      // Re-read the server's answer either way (a refusal can mean "wait").
      container.invalidate(childFeedPermissionProvider);
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final permission = widget.permission;
    final title = switch (widget.kinds) {
      final kinds when kinds.length > 1 => l10n.feedAccessChildTitleBoth,
      final kinds when kinds.contains(FeedKind.shorts) =>
        l10n.feedAccessChildTitleShorts,
      _ => l10n.feedAccessChildTitleVideos,
    };
    final pending = widget.kinds.any(
      (kind) => permission.statusOf(kind) == FeedAccessStatus.pending,
    );
    final keySuffix = widget.kinds.map((kind) => kind.name).join('.');
    return AppCard(
      key: Key('feedAccess.panel.$keySuffix'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              Icon(Icons.family_restroom_rounded, color: colors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(title, style: context.text.titleMedium)),
            ],
          ),
          Text(
            l10n.feedAccessChildDescription,
            style: context.text.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (pending)
            Row(
              key: const Key('feedAccess.pending'),
              children: [
                Icon(Icons.hourglass_top_rounded, color: colors.tertiary),
                const SizedBox(width: AppSpacing.xs),
                Expanded(child: Text(l10n.feedAccessChildPending)),
              ],
            )
          else if (permission.canRequest)
            FilledButton.icon(
              key: const Key('feedAccess.request'),
              onPressed: _sending ? null : _ask,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: _sending
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                _sending
                    ? l10n.videoPermissionSubmitting
                    : l10n.videoPermissionRequest,
              ),
            )
          else if (permission.available)
            Text(
              l10n.feedAccessChildOff,
              key: const Key('feedAccess.off'),
              style: context.text.bodyMedium,
            ),
        ],
      ),
    );
  }
}
