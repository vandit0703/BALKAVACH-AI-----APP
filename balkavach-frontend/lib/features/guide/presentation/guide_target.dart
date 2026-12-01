import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where each tour target is on screen right now, by stable id.
class GuideTargetRegistry {
  final _keys = <String, GlobalKey>{};

  void register(String id, GlobalKey key) => _keys[id] = key;

  /// Removes [id] only if it still points at [key] (a newer widget with the
  /// same id, e.g. after switching bar and rail, keeps its entry).
  void unregister(String id, GlobalKey key) {
    if (identical(_keys[id], key)) _keys.remove(id);
  }

  BuildContext? contextOf(String id) => _keys[id]?.currentContext;

  /// The laid-out render box of [id], or null when it is not on screen.
  RenderBox? boxOf(String id) {
    final object = contextOf(id)?.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return null;
    }
    return object;
  }
}

final guideTargetRegistryProvider = Provider<GuideTargetRegistry>(
  (ref) => GuideTargetRegistry(),
);

/// Marks [child] as the tour target [id]. Adds no visible change and keeps the
/// child's own `Key`s untouched.
class GuideTarget extends ConsumerStatefulWidget {
  const GuideTarget({required this.id, required this.child, super.key});

  final String id;
  final Widget child;

  @override
  ConsumerState<GuideTarget> createState() => _GuideTargetState();
}

class _GuideTargetState extends ConsumerState<GuideTarget> {
  final _key = GlobalKey(debugLabel: 'guideTarget');
  late final GuideTargetRegistry _registry;

  @override
  void initState() {
    super.initState();
    _registry = ref.read(guideTargetRegistryProvider)
      ..register(widget.id, _key);
  }

  @override
  void didUpdateWidget(GuideTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _registry
        ..unregister(oldWidget.id, _key)
        ..register(widget.id, _key);
    }
  }

  @override
  void dispose() {
    _registry.unregister(widget.id, _key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: _key, child: widget.child);
}
