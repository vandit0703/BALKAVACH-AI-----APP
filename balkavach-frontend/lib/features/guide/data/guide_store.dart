import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_preferences.dart';
import '../domain/guide_models.dart';

/// Device-local tour progress, one value per [GuideIdentity]. Nothing is sent
/// anywhere and nothing but the mode and an id is stored.
class GuideStore {
  const GuideStore(this._prefs);

  final AppPreferences _prefs;

  GuideProgress read(GuideIdentity identity) {
    final raw = _prefs.guideProgress(identity.storageKey);
    final progress = GuideProgress.values.where((p) => p.name == raw);
    if (progress.isEmpty) return GuideProgress.unseen;
    // A tour that was running when the app stopped is not resumed and must
    // not interrupt again: it counts as dismissed.
    return progress.first == GuideProgress.inProgress
        ? GuideProgress.dismissed
        : progress.first;
  }

  Future<void> write(GuideIdentity identity, GuideProgress progress) =>
      _prefs.setGuideProgress(identity.storageKey, progress.name);
}

final guideStoreProvider = Provider<GuideStore>(
  (ref) => GuideStore(ref.watch(appPreferencesProvider)),
);

/// Whether the welcome is offered automatically on first entry. Always true in
/// the app; the shared test harness turns it off so unrelated screen tests are
/// not covered by a first-run welcome. Replay from the App Guide still works.
final guideAutoOfferProvider = Provider<bool>((ref) => true);
