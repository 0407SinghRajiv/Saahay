/// Environment and API configuration for the SAHAAY Authority Command Portal.
abstract final class AuthorityAppConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://xqjimzcjfbmlrlvglgov.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InhxamltemNqZmJtbHJsdmdsZ292Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1NzEyMjQsImV4cCI6MjEwNTE0NzIyNH0.Ycd1NIHwyOHpqp-S4LesT_Jnthe7joWXHARQfLugqbM',
  );

  static const String defaultLiveApiBaseUrl =
      'https://sahaay-backend-eofb.onrender.com';

  static const String _envApiBaseUrl = String.fromEnvironment(
    'SAHAAY_API_BASE_URL',
    defaultValue: defaultLiveApiBaseUrl,
  );

  static String get apiBaseUrl {
    final trimmed = _envApiBaseUrl.trim();
    if (trimmed.isNotEmpty) {
      return trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
    }
    return defaultLiveApiBaseUrl;
  }

  static bool isLocalOrPrivateUri(Uri? uri) {
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2') {
      return true;
    }
    if (host.startsWith('192.168.') || host.startsWith('10.')) {
      return true;
    }
    final match172 = RegExp(r'^172\.(\d+)\.').firstMatch(host);
    if (match172 != null) {
      final secondOctet = int.tryParse(match172.group(1) ?? '') ?? 0;
      return secondOctet >= 16 && secondOctet <= 31;
    }
    return false;
  }

  /// Timeout accommodating Render cold starts on command/telemetry endpoints.
  static const Duration telemetryTimeout = Duration(seconds: 45);
  static const Duration mutationTimeout = Duration(seconds: 25);
  static const Duration healthTimeout = Duration(seconds: 8);
}
