import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/async/refresh_quietly.dart';
import '../../../shared/celebration/activity_completion.dart';
import '../../../shared/celebration/panda_celebration.dart';
import '../../../shared/models/app_assets.dart';
import '../../../shared/platform/link_opener.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/lazy_list_page.dart';
import '../../../shared/widgets/state_views.dart';
import '../data/learning_repository.dart';
import 'stories_tab.dart' show storyReadingMinutes;
import 'video_lock_screen.dart' show ensureVideoAllowance;
import 'widgets/video_actions.dart' show isChildSession;

/// Localised name for the categories the app ships with; any other category
/// an administrator adds shows the name the server sent.
String learningCategoryName(AppLocalizations l10n, LearningCategory category) =>
    switch (category.slug) {
      'learning' => l10n.learnCategoryLearning,
      'stories' => l10n.learnCategoryStories,
      'science' => l10n.learnCategoryScience,
      'creativity' => l10n.learnCategoryCreativity,
      'healthy-habits' => l10n.learnCategoryHealthyHabits,
      _ => category.name,
    };

String learningTypeName(AppLocalizations l10n, String type) => switch (type) {
  'video' => l10n.learnTypeVideo,
  'article' => l10n.learnTypeArticle,
  'document' => l10n.learnTypeDocument,
  'activity' => l10n.learnTypeActivity,
  _ => l10n.learnTypeLink,
};

IconData learningTypeIcon(String type) => switch (type) {
  'video' => Icons.play_circle_outline_rounded,
  'article' => Icons.menu_book_rounded,
  'document' => Icons.description_outlined,
  'activity' => Icons.extension_outlined,
  _ => Icons.link_rounded,
};

/// Learn & Watch: admin-curated content for the child's language.
class LearningScreen extends ConsumerStatefulWidget {
  const LearningScreen({super.key});

  @override
  ConsumerState<LearningScreen> createState() => _LearningScreenState();
}

class _LearningScreenState extends ConsumerState<LearningScreen> {
  String? _categoryId;

  Future<void> _refresh() async {
    ref
      ..invalidate(learningItemsProvider)
      ..invalidate(learningCategoriesProvider);
    await refreshQuietly(ref.read(learningItemsProvider.future));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = ref.watch(learningItemsProvider);
    final categories = ref.watch(learningCategoriesProvider).value ?? const [];

    return RefreshIndicator(
      onRefresh: _refresh,
      child: switch (items) {
        AsyncData(:final value) => _list(context, l10n, value, categories),
        AsyncError(:final error) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ErrorView(
              error: error,
              onRetry: () => ref.invalidate(learningItemsProvider),
            ),
          ],
        ),
        _ => const LoadingView(),
      },
    );
  }

  Widget _list(
    BuildContext context,
    AppLocalizations l10n,
    List<LearningItem> all,
    List<LearningCategory> categories,
  ) {
    final usedCategoryIds = {for (final i in all) ?i.categoryId};
    final filters = [
      for (final c in categories)
        if (usedCategoryIds.contains(c.id)) c,
    ];
    final visible = _categoryId == null
        ? all
        : all.where((i) => i.categoryId == _categoryId).toList();
    return LazyListPage(
      header: [
        if (filters.isNotEmpty)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ChoiceChip(
                key: const Key('learn.filter.all'),
                label: Text(l10n.learnAll),
                selected: _categoryId == null,
                onSelected: (_) => setState(() => _categoryId = null),
              ),
              for (final c in filters)
                ChoiceChip(
                  key: Key('learn.filter.${c.slug}'),
                  label: Text(learningCategoryName(l10n, c)),
                  selected: _categoryId == c.id,
                  onSelected: (_) => setState(() => _categoryId = c.id),
                ),
            ],
          ),
        if (visible.isEmpty)
          EmptyView(message: l10n.learnEmpty, image: AppImages.pandaDrawing),
      ],
      itemCount: visible.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: LearningCard(item: visible[index], categories: categories),
      ),
    );
  }
}

class LearningCard extends StatelessWidget {
  const LearningCard({
    required this.item,
    required this.categories,
    super.key,
  });

  final LearningItem item;
  final List<LearningCategory> categories;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final category = categories
        .where((c) => c.id == item.categoryId)
        .firstOrNull;
    return AppCard(
      key: Key('learn.${item.id}'),
      onTap: () => context.push(AppRoutes.childLearnItem(item.id), extra: item),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: colors.primaryFixed,
            child: Icon(
              learningTypeIcon(item.contentType),
              color: colors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                Text(item.title, style: context.text.titleMedium),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    EyebrowPill(
                      label: learningTypeName(l10n, item.contentType),
                    ),
                    if (category != null)
                      EyebrowPill(label: learningCategoryName(l10n, category)),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// Details for one item. The item is passed through navigation so the screen
/// works without another request; opening it is the only action.
class LearningDetailScreen extends ConsumerStatefulWidget {
  const LearningDetailScreen({required this.item, super.key});

  final LearningItem item;

  @override
  ConsumerState<LearningDetailScreen> createState() =>
      _LearningDetailScreenState();
}

class _LearningDetailScreenState extends ConsumerState<LearningDetailScreen> {
  bool _failed = false;

  /// A child tapped a YouTube link: it stays closed (see isChildSession).
  bool _blocked = false;

  /// A child tapped a website link: it stays closed until a grown-up opens it
  /// from parent mode (which needs the parent's sign-in).
  bool _needsGrownUp = false;

  // A story counts as read once the child has been on it for a fraction of its
  // reading time AND scrolled to the end. That only decides when the Panda
  // cheers: nothing is recorded or paid for reading (no policy exists yet).
  final _scroll = ScrollController();
  Timer? _readTimer;
  bool _timeMet = false;
  bool _storyCelebrated = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    final text = item.description?.trim();
    if (item.contentType == 'article' &&
        item.openableUri == null &&
        text != null &&
        text.isNotEmpty) {
      final seconds = (storyReadingMinutes(text) * 60 * 0.4).round().clamp(
        5,
        60,
      );
      _readTimer = Timer(Duration(seconds: seconds), () {
        _timeMet = true;
        _checkStoryDone();
      });
      _scroll.addListener(_checkStoryDone);
    }
  }

  @override
  void dispose() {
    _readTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _checkStoryDone() {
    if (_storyCelebrated || !_timeMet || !mounted || !_scroll.hasClients) {
      return;
    }
    if (_scroll.position.extentAfter > 32) return;
    _storyCelebrated = true;
    unawaited(
      showPandaCelebration(
        context,
        ActivityCompletion(kind: ActivityKind.story, title: widget.item.title),
      ),
    );
  }

  Future<void> _open(Uri uri) async {
    // Children never leave the app on their own (see isChildSession): YouTube
    // links stay closed, and any other website needs a grown-up in parent mode.
    if (await isChildSession(ref)) {
      final youTube = isYouTubeUri(uri);
      if (mounted) {
        setState(() {
          _failed = false;
          _blocked = youTube;
          _needsGrownUp = !youTube;
        });
      }
      return;
    }
    final opened = await ref.read(linkOpenerProvider).open(uri);
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final item = widget.item;
    final uri = item.openableUri;
    final description = item.description?.trim();
    // A story is read in the app: its text is the description, so it needs no
    // link and nothing opens outside BALKAVACH.
    final readable =
        item.contentType == 'article' &&
        uri == null &&
        description != null &&
        description.isNotEmpty;
    // A curated video plays only inside the app, metered like any feed video.
    // It never falls back to the browser or the YouTube app: that would be
    // unmetered viewing outside BALKAVACH.
    final blocker = item.requiresEntitlement
        ? l10n.learnLocked
        : item.isMetered && uri == null
        // The server withholds the link when today's video time is used up.
        ? l10n.videoTimeExhaustedBody
        : uri == null || (item.contentType == 'video' && !item.playsInApp)
        ? l10n.learnNotReady
        : null;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.learnTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: colors.primaryFixed,
                    child: Icon(
                      learningTypeIcon(item.contentType),
                      size: 32,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(item.title, style: context.text.headlineSmall),
                  ),
                ],
              ),
              EyebrowPill(label: learningTypeName(l10n, item.contentType)),
              if (readable)
                Text(
                  description,
                  key: const Key('story.text'),
                  style: context.text.bodyLarge?.copyWith(
                    fontSize: 20,
                    height: 1.6,
                  ),
                )
              else if (description != null && description.isNotEmpty)
                Text(description, style: context.text.bodyLarge),
              if (readable)
                const SizedBox.shrink()
              else if (blocker != null)
                InlineNotice(
                  key: const Key('learn.blocker'),
                  icon: Icons.lock_outline_rounded,
                  message: blocker,
                )
              else if (item.playsInApp) ...[
                // A curated video (direct link or YouTube) plays inside the
                // app; the external path is only for what cannot.
                PrimaryButton(
                  key: const Key('learn.play'),
                  label: l10n.videoWatchInApp,
                  icon: Icons.play_arrow_rounded,
                  childSized: true,
                  // Same pre-launch allowance check as the Watch page.
                  onPressed: () async {
                    if (!await ensureVideoAllowance(context, ref) ||
                        !context.mounted) {
                      return;
                    }
                    unawaited(
                      context.push(
                        AppRoutes.childLearnPlay(item.id),
                        extra: item,
                      ),
                    );
                  },
                ),
              ] else ...[
                PrimaryButton(
                  key: const Key('learn.open'),
                  label: l10n.learnOpen,
                  icon: Icons.open_in_new_rounded,
                  childSized: true,
                  onPressed: () => _open(uri!),
                ),
                Text(
                  l10n.learnOpensOutside,
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              if (_failed || _blocked || _needsGrownUp)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _blocked
                        ? l10n.youtubeLeaveBlocked
                        : _needsGrownUp
                        ? l10n.learnLinkNeedsGrownUp
                        : l10n.learnOpenFailed,
                    key: Key(
                      _blocked
                          ? 'learn.blocked'
                          : _needsGrownUp
                          ? 'learn.needsGrownUp'
                          : 'learn.failed',
                    ),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
