import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../errors/api_exception.dart';

/// Longest diagnostic text that leaves the phone.
const crashMessageMaxLength = 200;

/// Strips anything that could identify a person from [input]: URLs and query
/// strings, email addresses, phone numbers and long digit runs (OTPs, link
/// codes), tokens (JWT, bearer, long random strings), UUIDs, `key=value`
/// pairs for sensitive keys, quoted text and JSON-like payloads. The result
/// is single-line and at most [maxLength] characters.
///
/// This is the last line of defence. Callers must still never pass personal
/// data on purpose: [SanitizedError.from] already drops the message of every
/// [Exception], because those carry server or user text.
String redactDiagnostic(String input, {int maxLength = crashMessageMaxLength}) {
  var text = input;
  text = text.replaceAll(_bearer, 'Bearer <redacted>');
  text = text.replaceAll(_jwt, '<token>');
  text = text.replaceAll(_url, '<url>');
  text = text.replaceAll(_email, '<email>');
  text = text.replaceAllMapped(
    _sensitivePair,
    (m) => '${m.group(1)}=<redacted>',
  );
  text = text.replaceAll(_query, '<query>');
  text = text.replaceAll(_uuid, '<id>');
  text = text.replaceAll(_json, '{…}');
  text = text.replaceAll(_doubleQuoted, '"…"');
  text = text.replaceAll(_singleQuoted, "'…'");
  text = text.replaceAllMapped(
    _longToken,
    (m) => _looksRandom(m.group(0)!) ? '<token>' : m.group(0)!,
  );
  text = text.replaceAll(_phone, '<number>');
  text = text.replaceAll(_longDigits, '<number>');
  text = text.replaceAll(_whitespace, ' ').trim();
  if (text.length > maxLength) text = '${text.substring(0, maxLength - 1)}…';
  return text;
}

final _bearer = RegExp(r'bearer\s+\S+', caseSensitive: false);
final _jwt = RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]*');
final _url = RegExp(r'[a-zA-Z][a-zA-Z0-9+.-]*://\S+');
final _email = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
final _sensitivePair = RegExp(
  r'\b(password|passwd|pwd|pass|secret|token|access_token|refresh_token|'
  r'id_token|api_key|apikey|otp|code|pin|email|phone|mobile|name|full_name|'
  r'display_name|first_name|last_name|username|authorization|cookie|session)'
  r'''\b\s*[=:]\s*("[^"]*"|'[^']*'|[^\s,;&)}\]]+)''',
  caseSensitive: false,
);
final _query = RegExp(r'\?[^\s]+');
final _uuid = RegExp(
  r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{12}\b',
);
final _json = RegExp(r'\{[^{}]*\}');
final _doubleQuoted = RegExp(r'"[^"]*"');
final _singleQuoted = RegExp(r"'[^']*'");
final _longToken = RegExp(r'[A-Za-z0-9_\-+/=]{20,}');
final _phone = RegExp(r'\+?\d[\d \-]{7,}\d');
final _longDigits = RegExp(r'\d{5,}');
final _whitespace = RegExp(r'\s+');

/// Long strings mixing digits with letters look like tokens or ids; plain
/// identifiers such as `setCrashlyticsCollectionEnabled` are kept.
bool _looksRandom(String s) =>
    s.contains(RegExp(r'\d')) && s.contains(RegExp(r'[A-Za-z]'));

/// Only constant, lower-case values ever become Crashlytics custom keys.
final _safeKeyValue = RegExp(r'^[a-z0-9_.-]{1,32}$');

/// [value] when it is a short constant such as `release` or `true`, else
/// `null` (and the key is not sent).
String? safeCustomKeyValue(String value) =>
    _safeKeyValue.hasMatch(value) ? value : null;

/// The only shape an error has when it leaves the phone: the original type
/// name plus, for errors the runtime itself words, a redacted one-line message.
@immutable
class SanitizedError implements Exception {
  const SanitizedError(this.typeName, [this.message]);

  /// Builds the safe form of [error]. By default only the type name leaves
  /// the phone: messages written by our own code or by the server can contain
  /// names, emails or payloads, and free text cannot be reliably scrubbed.
  ///
  /// A redacted one-line message is kept only where the Dart runtime or
  /// Flutter writes it: [TypeError], [RangeError], [NoSuchMethodError],
  /// [ConcurrentModificationError], the summary line of a [FlutterError]
  /// (never the widget or render-tree dump after it), and the core library's
  /// fixed [StateError] texts such as "No element". An [ApiException] keeps
  /// its HTTP status and a [PlatformException] its code when that is a plain
  /// constant.
  factory SanitizedError.from(Object error) {
    if (error is SanitizedError) return error;
    final type = error.runtimeType.toString();
    if (error is ApiException) {
      return SanitizedError(type, 'status ${error.statusCode ?? '-'}');
    }
    if (error is PlatformException) {
      final code = safeCustomKeyValue(error.code.toLowerCase());
      return SanitizedError(type, code == null ? null : 'code $code');
    }
    final String? raw = switch (error) {
      FlutterError() => _firstLine(error.message),
      StateError(:final message) when _coreStateMessages.contains(message) =>
        error.toString(),
      TypeError() ||
      RangeError() ||
      NoSuchMethodError() ||
      ConcurrentModificationError() => _firstLine(error.toString()),
      _ => null,
    };
    if (raw == null) return SanitizedError(type);
    final text = redactDiagnostic(raw);
    return SanitizedError(type, text.isEmpty ? null : text);
  }

  final String typeName;
  final String? message;

  @override
  String toString() => message == null ? typeName : '$typeName: $message';
}

/// [StateError] messages written by the Dart core libraries (never data).
const _coreStateMessages = {
  'No element',
  'Too many elements',
  'Too few elements',
  'Future already completed',
  'Stream has already been listened to.',
  'Cannot add new events after calling close',
};

String _firstLine(String text) {
  final newline = text.indexOf('\n');
  return newline < 0 ? text : text.substring(0, newline);
}
