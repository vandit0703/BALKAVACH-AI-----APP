import '../../../l10n/app_localizations.dart';

/// Which side of the app a tour belongs to. A tour never crosses modes.
enum GuideMode { parent, child }

/// What happened to a mode's welcome and tour for one identity.
enum GuideProgress {
  /// Never offered on this device: the welcome is shown on first entry.
  unseen,

  /// "Maybe Later": nothing is offered automatically again.
  dismissed,

  /// A tour is running (read back as [dismissed] after a restart).
  inProgress,

  /// The tour was skipped or interrupted by navigation.
  skipped,

  /// The tour reached its last step.
  completed,
}

/// The mode and the stable id a tour's progress is stored under: the parent's
/// user id or the child's profile id. Never a name, email or other detail.
class GuideIdentity {
  const GuideIdentity(this.mode, this.id);

  final GuideMode mode;
  final String id;

  /// Bumped only if the tours change so much that the welcome should be
  /// offered again (owner decision).
  static const version = 'v1';

  String get storageKey => '${mode.name}.$version.$id';

  @override
  bool operator ==(Object other) =>
      other is GuideIdentity && other.mode == mode && other.id == id;

  @override
  int get hashCode => Object.hash(mode, id);
}

typedef GuideText = String Function(AppLocalizations l10n);

/// One tour step: the registered target it points at and its text.
class GuideStep {
  const GuideStep({
    required this.id,
    required this.target,
    required this.title,
    required this.body,
  });

  /// Stable step id (`p1`…, `c1`…), used for keys and tests.
  final String id;

  /// The [GuideTarget] id to highlight. A step whose target is not on screen
  /// is skipped.
  final String target;
  final GuideText title;
  final GuideText body;
}
