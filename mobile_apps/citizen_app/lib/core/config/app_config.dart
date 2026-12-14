/// Environment and security configuration for SAHAAY Citizen App.
///
/// Mirrors the existing website Supabase configuration (`frontend/.env.example`)
/// using ONLY the public anon key. Service-role credentials or private keys
/// are NEVER included in the mobile client.
abstract final class AppConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://xqjimzcjfbmlrlvglgov.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InhxamltemNqZmJtbHJsdmdsZ292Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1NzEyMjQsImV4cCI6MjEwNTE0NzIyNH0.Ycd1NIHwyOHpqp-S4LesT_Jnthe7joWXHARQfLugqbM',
  );

  /// Default production SAHAAY FastAPI backend hosted on Render.
  static const String defaultLiveApiBaseUrl =
      'https://sahaay-backend-eofb.onrender.com';

  static const String _envApiBaseUrl = String.fromEnvironment(
    'SAHAAY_API_BASE_URL',
    defaultValue: defaultLiveApiBaseUrl,
  );

  /// Resolves the SAHAAY FastAPI backend base URL.
  ///
  /// Uses `SAHAAY_API_BASE_URL` when supplied via `--dart-define`; otherwise
  /// targets the live Render deployment (`defaultLiveApiBaseUrl`).
  static String get apiBaseUrl {
    final trimmed = _envApiBaseUrl.trim();
    if (trimmed.isNotEmpty) {
      return trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
    }
    return defaultLiveApiBaseUrl;
  }

  /// Whether [apiBaseUrl] points to a local or private LAN development host.
  static bool get isLocalDevBackend => isLocalOrPrivateUri(Uri.tryParse(apiBaseUrl));

  /// Checks if [uri] targets localhost, Android emulator host, or RFC1918 LAN IP.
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

  /// Network request timeout applied to authentication and profile requests.
  static const Duration requestTimeout = Duration(seconds: 15);

  /// Timeout for FastAPI weather/GloFAS endpoints (allows Render free-tier cold starts).
  static const Duration telemetryTimeout = Duration(seconds: 45);

  /// Minimum cooldown between verification email resend requests.
  static const Duration resendVerificationCooldown = Duration(seconds: 45);

  /// Validates that the configured Supabase endpoint uses HTTPS.
  static bool get isSupabaseConfigValid {
    final uri = Uri.tryParse(supabaseUrl);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        supabaseAnonKey.isNotEmpty;
  }
}
