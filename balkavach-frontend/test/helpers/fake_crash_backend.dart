import 'package:balkavach_app/core/diagnostics/crash_redactor.dart';
import 'package:balkavach_app/core/diagnostics/crash_reporter.dart';

/// One report handed to the backend.
class RecordedCrash {
  const RecordedCrash(this.error, this.stack, this.fatal, this.reason);

  final SanitizedError error;
  final StackTrace? stack;
  final bool fatal;
  final String reason;

  /// Everything that would leave the phone as text.
  String get payload => '$error | $reason';
}

/// In-memory [CrashBackend]: no Firebase needed.
class FakeCrashBackend implements CrashBackend {
  /// Calls in order, e.g. `enabled:false`, `deleteUnsent`, `key:build_mode=debug`.
  final calls = <String>[];
  final records = <RecordedCrash>[];
  final keys = <String, String>{};
  bool? collectionEnabled;
  var crashes = 0;

  /// Thrown synchronously by [recordError] when set.
  Object? throwOnRecord;

  /// Run inside [recordError] (to simulate a backend that itself errors).
  void Function()? onRecord;

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    calls.add('enabled:$enabled');
    collectionEnabled = enabled;
  }

  @override
  Future<void> deleteUnsentReports() async => calls.add('deleteUnsent');

  @override
  Future<void> recordError(
    SanitizedError error,
    StackTrace? stack, {
    required bool fatal,
    required String reason,
  }) async {
    final failure = throwOnRecord;
    if (failure != null) throw failure;
    onRecord?.call();
    calls.add('record:$reason');
    records.add(RecordedCrash(error, stack, fatal, reason));
  }

  @override
  Future<void> setCustomKey(String key, String value) async {
    calls.add('key:$key=$value');
    keys[key] = value;
  }

  @override
  void crash() => crashes++;
}
