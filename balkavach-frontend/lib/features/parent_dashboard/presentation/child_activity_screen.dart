import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../child_profile/domain/family_models.dart';
import '../../child_profile/presentation/family_providers.dart';
import '../../missions/data/missions_repository.dart';
import '../../missions/domain/mission_models.dart';

/// Parent-only chronological activity history across all children in the
/// family, with child-profile and category filters plus pagination.
class ChildActivityScreen extends ConsumerStatefulWidget {
  const ChildActivityScreen({this.initialChildId, super.key});

  final String? initialChildId;

  @override
  ConsumerState<ChildActivityScreen> createState() =>
      _ChildActivityScreenState();
}

class _ChildActivityScreenState extends ConsumerState<ChildActivityScreen> {
  static const _pageSize = 30;

  late String? _selectedChildId = widget.initialChildId;
  String _selectedCategory = 'all';

  List<ChildActivityItem> _items = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  Object? _error;
  String? _loadedForFamilyId;

  Future<void> _load({required String familyId, bool reset = true}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _loadedForFamilyId = familyId;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    final offset = reset ? 0 : _items.length;
    try {
      final page = await ref
          .read(missionsRepositoryProvider)
          .listFamilyChildActivities(
            familyId,
            childId: _selectedChildId,
            category: _selectedCategory,
            limit: _pageSize,
            offset: offset,
          );
      if (!mounted) return;
      setState(() {
        _items = reset ? page : [..._items, ...page];
        _hasMore = page.length >= _pageSize;
        _loading = false;
        _loadingMore = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  String _categoryLabel(AppLocalizations l10n, String category) =>
      switch (category) {
        'videos' => l10n.notifCatVideos,
        'missions' => l10n.notifCatMissions,
        'rewards' => l10n.notifCatRewards,
        'permissions' => l10n.parentActivityCatPermissions,
        _ => l10n.notifCatAll,
      };

  IconData _iconFor(String category) => switch (category) {
    'videos' => Icons.ondemand_video_rounded,
    'missions' => Icons.rocket_launch_rounded,
    'rewards' => Icons.emoji_events_rounded,
    'permissions' => Icons.shield_outlined,
    _ => Icons.history_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final family = ref.watch(currentFamilyProvider);
    final familyId = family.value?.id;
    final children = familyId == null
        ? const <ChildProfile>[]
        : (ref.watch(familyChildrenProvider(familyId)).value ?? const []);

    if (familyId != null && _loadedForFamilyId != familyId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _loadedForFamilyId != familyId) {
          _load(familyId: familyId);
        }
      });
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.parentActivityTitle)),
      body: switch (family) {
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(currentFamilyProvider),
        ),
        AsyncData(value: null) => EmptyView(message: l10n.parentActivityEmpty),
        AsyncData(value: final f?) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.xs,
                children: [
                  if (children.length > 1)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: AppSpacing.xs,
                        children: [
                          FilterChip(
                            key: const Key('activity.child.all'),
                            label: Text(l10n.parentActivityAllChildren),
                            selected: _selectedChildId == null,
                            onSelected: (_) {
                              setState(() => _selectedChildId = null);
                              _load(familyId: f.id);
                            },
                          ),
                          for (final child in children)
                            FilterChip(
                              key: Key('activity.child.${child.id}'),
                              label: Text(child.displayName),
                              selected: _selectedChildId == child.id,
                              onSelected: (_) {
                                setState(() => _selectedChildId = child.id);
                                _load(familyId: f.id);
                              },
                            ),
                        ],
                      ),
                    ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: AppSpacing.xs,
                      children: [
                        for (final cat in const [
                          'all',
                          'videos',
                          'missions',
                          'rewards',
                          'permissions',
                        ])
                          FilterChip(
                            key: Key('activity.cat.$cat'),
                            label: Text(_categoryLabel(l10n, cat)),
                            selected: _selectedCategory == cat,
                            onSelected: (_) {
                              setState(() => _selectedCategory = cat);
                              _load(familyId: f.id);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _load(familyId: f.id),
                child: _loading
                    ? const LoadingView()
                    : _error != null && _items.isEmpty
                    ? ErrorView(
                        error: _error!,
                        onRetry: () => _load(familyId: f.id),
                      )
                    : _items.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: AppSpacing.xl),
                          EmptyView(
                            key: const Key('activity.empty'),
                            message: l10n.parentActivityEmpty,
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: _items.length + (_hasMore ? 1 : 0),
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          if (index == _items.length) {
                            return Center(
                              child: OutlinedButton(
                                key: const Key('activity.loadMore'),
                                onPressed: _loadingMore
                                    ? null
                                    : () => _load(familyId: f.id, reset: false),
                                child: _loadingMore
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(l10n.parentActivityLoadMore),
                              ),
                            );
                          }
                          return _ActivityCard(
                            item: _items[index],
                            icon: _iconFor(_items[index].category),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.item, required this.icon});

  final ChildActivityItem item;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final initial = item.childName.trim().isEmpty
        ? '?'
        : item.childName.trim().characters.first.toUpperCase();
    final time = DateFormat.yMMMd().add_jm().format(item.occurredAt.toLocal());
    return AppCard(
      key: Key('activity.item.${item.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: colors.primaryFixed,
            child: Text(
              initial,
              style: context.text.titleSmall?.copyWith(color: colors.primary),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.childName,
                        style: context.text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(icon, size: 16, color: colors.onSurfaceVariant),
                  ],
                ),
                Text(item.title, style: context.text.titleSmall),
                Text(
                  item.description,
                  style: context.text.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  time,
                  style: context.text.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
