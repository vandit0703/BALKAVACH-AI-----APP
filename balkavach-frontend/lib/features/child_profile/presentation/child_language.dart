import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_preferences.dart';
import '../../authentication/domain/session.dart';
import '../../authentication/presentation/session_controller.dart';
import '../../onboarding/presentation/onboarding_controller.dart';
import '../../settings/presentation/settings_providers.dart';

/// The language saved for the child using this device, or `null` outside child
/// mode (and for a language this app does not have).
///
/// The server's `preferred_language` decides, so each child keeps their own
/// language and the phone's (the parent's) is never changed from here.
class ChildLanguage extends Notifier<String?> {
  @override
  String? build() {
    final session = ref.watch(sessionControllerProvider);
    final prefs = ref.watch(appPreferencesProvider);
    final user = _childOf(session.value);
    final change = prefs.childLanguageChange;
    if (change != null) {
      // The session still carries the language from before the change: use the
      // new one. Any other session is newer than the note, which is done with.
      if (user != null &&
          user.id == change.userId &&
          user.preferredLanguage == change.from) {
        return _supported(change.to);
      }
      if (session.hasValue) unawaited(prefs.clearChildLanguageChange());
    }
    return user == null ? null : _supported(user.preferredLanguage);
  }

  /// Saves [code] to the child's account, then switches to it. Nothing changes
  /// when the server refuses; the `ApiException` is rethrown.
  Future<void> choose(String code) async {
    final user = _childOf(ref.read(sessionControllerProvider).value);
    if (user == null || ref.read(settingsSavingProvider)) return;
    await ref.read(userSettingsProvider.notifier).save(languageCode: code);
    if (!ref.mounted) return;
    // The child may have left child mode while the change was being saved.
    final now = _childOf(ref.read(sessionControllerProvider).value);
    if (now?.id != user.id) return;
    await ref.read(appPreferencesProvider).setChildLanguageChange((
      userId: user.id,
      from: now!.preferredLanguage,
      to: code,
    ));
    if (ref.mounted) ref.invalidateSelf();
  }

  static AppUser? _childOf(Session? session) =>
      session != null && session.isChild ? session.user : null;

  static String? _supported(String saved) {
    final code = saved.toLowerCase().split(RegExp('[-_]')).first;
    return kSupportedLanguageCodes.contains(code) ? code : null;
  }
}

final childLanguageProvider = NotifierProvider<ChildLanguage, String?>(
  ChildLanguage.new,
);
