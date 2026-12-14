import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/network/secure_http_client.dart';
import 'core/security/secure_storage_service.dart';
import 'core/security/secure_supabase_storage.dart';
import 'features/authentication/data/models/auth_session_model.dart';
import 'features/authentication/data/models/citizen_user_model.dart';
import 'features/authentication/data/repositories/auth_repository_impl.dart';
import 'features/authentication/data/services/supabase_auth_service.dart';
import 'features/authentication/domain/repositories/auth_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppConfig.isSupabaseConfigValid) {
    throw StateError('Invalid SAHAAY Supabase HTTPS configuration.');
  }

  final secureStorage = SecureStorageService();
  final hostPrefix = Uri.parse(AppConfig.supabaseUrl).host.split('.').first;
  final persistKey = 'sb-$hostPrefix-auth-token';

  // Start Supabase initialization concurrently with first-frame rendering so
  // the branded Flutter splash appears immediately without blocking main().
  final repositoryFuture = _initializeSupabaseAndRepository(
    secureStorage: secureStorage,
    persistKey: persistKey,
  );

  runApp(
    SahaayCitizenApp(
      authRepository: _DeferredAuthRepository(repositoryFuture),
    ),
  );
}

Future<AuthRepository> _initializeSupabaseAndRepository({
  required SecureStorageService secureStorage,
  required String persistKey,
}) async {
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
  return AuthRepositoryImpl(authService: authService);
}

class _DeferredAuthRepository implements AuthRepository {
  _DeferredAuthRepository(this._repositoryFuture);

  final Future<AuthRepository> _repositoryFuture;

  @override
  Stream<AuthSessionEvent> get authStateChanges => Stream.fromFuture(
        _repositoryFuture,
      ).asyncExpand((repo) => repo.authStateChanges);

  @override
  Future<SessionRestoreResult> restoreAndValidateSession() async =>
      (await _repositoryFuture).restoreAndValidateSession();

  @override
  Future<SessionRestoreResult> refreshSessionIfNeeded() async =>
      (await _repositoryFuture).refreshSessionIfNeeded();

  @override
  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  }) async =>
      (await _repositoryFuture).signIn(
        identifier: identifier,
        password: password,
        rememberSession: rememberSession,
      );

  @override
  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String taluka,
    required String role,
    String shopName = '',
  }) async =>
      (await _repositoryFuture).register(
        fullName: fullName,
        email: email,
        phone: phone,
        password: password,
        taluka: taluka,
        role: role,
        shopName: shopName,
      );

  @override
  Future<CitizenUser> updateProfile({
    required String fullName,
    required String phone,
    required String taluka,
    String? shopName,
  }) async =>
      (await _repositoryFuture).updateProfile(
        fullName: fullName,
        phone: phone,
        taluka: taluka,
        shopName: shopName,
      );

  @override
  Future<void> resendVerificationEmail({required String email}) async =>
      (await _repositoryFuture).resendVerificationEmail(email: email);

  @override
  Future<void> sendPasswordResetEmail({required String email}) async =>
      (await _repositoryFuture).sendPasswordResetEmail(email: email);

  @override
  Future<void> signOut() async => (await _repositoryFuture).signOut();
}
