import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/network/secure_http_client.dart';
import 'core/security/secure_storage_service.dart';
import 'core/security/secure_supabase_storage.dart';
import 'features/authentication/data/repositories/auth_repository_impl.dart';
import 'features/authentication/data/services/supabase_auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppConfig.isSupabaseConfigValid) {
    throw StateError('Invalid SAHAAY Supabase HTTPS configuration.');
  }

  final secureStorage = SecureStorageService();
  final hostPrefix = Uri.parse(AppConfig.supabaseUrl).host.split('.').first;
  final persistKey = 'sb-$hostPrefix-auth-token';

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
    httpClient: SecureHttpClient(),
    // Never log tokens or authentication payloads in console logs.
    debug: false,
    authOptions: FlutterAuthClientOptions(
      autoRefreshToken: true,
      localStorage: SecureSupabaseLocalStorage(
        secureStorage: secureStorage,
        persistSessionKey: persistKey,
      ),
      pkceAsyncStorage: SecureGotrueAsyncStorage(
        secureStorage: secureStorage,
      ),
    ),
  );

  final authService = SupabaseAuthService(
    client: Supabase.instance.client,
    secureStorage: secureStorage,
    persistSessionKey: persistKey,
  );
  final authRepository = AuthRepositoryImpl(authService: authService);

  runApp(SahaayCitizenApp(authRepository: authRepository));
}
