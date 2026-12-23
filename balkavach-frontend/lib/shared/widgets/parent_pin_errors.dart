import '../../core/errors/api_exception.dart';
import '../../l10n/app_localizations.dart';
import 'state_views.dart';

/// [describeError] plus the answers only the Parent PIN endpoints (and the
/// sign-in lockout they share) give.
String describePinError(AppLocalizations l10n, ApiException error) =>
    switch (error) {
      LockedException(:final retryAfter) => l10n.parentGateLocked(
        (retryAfter.inSeconds / 60).ceil().clamp(1, 1440),
      ),
      ApiException(statusCode: 429) => l10n.parentPinTooManyAttempts,
      ApiException(code: 'weak_pin') => l10n.parentPinTooEasy,
      ApiException(code: 'invalid_reset_token') => l10n.parentPinResetInvalid,
      _ => describeError(l10n, error),
    };
