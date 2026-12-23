import 'package:flutter/foundation.dart';

/// Severity levels for structured diagnostic logging.
enum AppLogLevel { debug, info, warn, error }

/// Lightweight structured logger for SAHAAY Citizen App diagnostics.
///
/// Security invariant:
/// Sensitive values (authentication tokens, passwords, email addresses,
/// phone numbers, and exact private GPS coordinates) are automatically
/// redacted before writing to logs.
abstract final class AppLogger {
  static const Set<String> _sensitiveKeys = {
    'token',
    'access_token',
    'refresh_token',
    'accesstoken',
    'refreshtoken',
    'authorization',
    'bearer',
    'password',
    'secret',
    'apikey',
    'api_key',
    'anon_key',
    'cookie',
    'set-cookie',
    'email',
    'phone',
    'mobile',
    'contact',
    'contact_phone',
    'contactphone',
    'lat',
    'lon',
    'lng',
    'long',
    'latitude',
    'longitude',
    'coords',
    'coordinates',
    'address',
  };

  /// Optional test hook to capture emitted sanitized log lines.
  @visibleForTesting
  static void Function(String line)? testSink;

  static void debug(
    String tag,
    String event, [
    Map<String, Object?> fields = const {},
  ]) =>
      _log(AppLogLevel.debug, tag, event, fields);

  static void info(
    String tag,
    String event, [
    Map<String, Object?> fields = const {},
  ]) =>
      _log(AppLogLevel.info, tag, event, fields);

  static void warn(
    String tag,
    String event, [
    Map<String, Object?> fields = const {},
  ]) =>
      _log(AppLogLevel.warn, tag, event, fields);

  static void error(
    String tag,
    String event, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> fields = const {},
  }) {
    final merged = <String, Object?>{
      ...fields,
      if (error != null) 'errorType': error.runtimeType.toString(),
      if (error != null) 'error': _sanitizeText(error.toString()),
    };
    _log(AppLogLevel.error, tag, event, merged);
    if (kDebugMode && stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }

  /// Redacts sensitive keys and truncates overly long values.
  @visibleForTesting
  static Map<String, String> sanitizeFields(Map<String, Object?> fields) {
    final out = <String, String>{};
    for (final entry in fields.entries) {
      final rawKey = entry.key.trim();
      final lowerKey = rawKey.toLowerCase();
      if (_isSensitiveKey(lowerKey)) {
        out[rawKey] = '[REDACTED]';
      } else {
        final rawValue = entry.value?.toString() ?? 'null';
        out[rawKey] = _sanitizeText(rawValue);
      }
    }
    return out;
  }

  static bool _isSensitiveKey(String lowerKey) {
    if (_sensitiveKeys.contains(lowerKey)) return true;
    return lowerKey.contains('token') ||
        lowerKey.contains('password') ||
        lowerKey.contains('secret') ||
        lowerKey.contains('auth') ||
        lowerKey.contains('email') ||
        lowerKey.contains('phone') ||
        lowerKey.contains('latitude') ||
        lowerKey.contains('longitude');
  }

  static String _sanitizeText(String input) {
    var sanitized = input
        .replaceAll(
          RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false),
          'Bearer [REDACTED]',
        )
        .replaceAll(
          RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
          '[EMAIL]',
        )
        // Redact likely decimal coordinate pairs if embedded in free text.
        .replaceAll(
          RegExp(r'\b-?\d{1,3}\.\d{3,}\s*,\s*-?\d{1,3}\.\d{3,}\b'),
          '[COORDS]',
        )
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim();

    if (sanitized.length > 180) {
      sanitized = '${sanitized.substring(0, 177)}...';
    }
    return sanitized;
  }

  static void _log(
    AppLogLevel level,
    String tag,
    String event,
    Map<String, Object?> fields,
  ) {
    final ts = DateTime.now().toUtc().toIso8601String();
    final lvl = level.name.toUpperCase();
    final cleanFields = sanitizeFields(fields);
    final suffix = cleanFields.isEmpty
        ? ''
        : ' ${cleanFields.entries.map((e) => '${e.key}=${e.value}').join(' ')}';
    final line = '[$ts][$lvl][$tag] $event$suffix';

    final sink = testSink;
    if (sink != null) {
      sink(line);
      return;
    }

    if (kDebugMode || level == AppLogLevel.warn || level == AppLogLevel.error) {
      debugPrint(line);
    }
  }
}
