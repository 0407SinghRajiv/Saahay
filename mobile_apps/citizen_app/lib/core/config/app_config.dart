import 'package:flutter/foundation.dart';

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

  static const String _envApiBaseUrl = String.fromEnvironment(
    'SAHAAY_API_BASE_URL',
    defaultValue: '',
  );

  /// Resolves the SAHAAY FastAPI backend base URL.
  ///
  /// Uses `SAHAAY_API_BASE_URL` when supplied via `--dart-define`; otherwise
  /// targets the local FastAPI gateway (`10.0.2.2:8000` on Android emulator,
  /// `127.0.0.1:8000` on desktop/web) matching `frontend/vite.citizen.config.js`.
  static String get apiBaseUrl {
    final trimmed = _envApiBaseUrl.trim();
    if (trimmed.isNotEmpty) {
      return trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  /// Whether [apiBaseUrl] points to a local development host.
  static bool get isLocalDevBackend {
    final uri = Uri.tryParse(apiBaseUrl);
    if (uri == null) return false;
    return uri.host == 'localhost' ||
        uri.host == '127.0.0.1' ||
        uri.host == '10.0.2.2';
  }

  /// Network request timeout applied to authentication and profile requests.
  static const Duration requestTimeout = Duration(seconds: 15);

  /// Shorter timeout for backend telemetry/weather so the dashboard never stalls.
  static const Duration telemetryTimeout = Duration(seconds: 8);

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
