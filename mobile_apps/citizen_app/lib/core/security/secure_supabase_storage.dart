import 'package:supabase_flutter/supabase_flutter.dart';

import 'secure_storage_service.dart';

/// Supabase [LocalStorage] adapter backed by hardware-encrypted [SecureStorageService].
///
/// Replaces `supabase_flutter`'s default `SharedPreferencesLocalStorage` so
/// access tokens, refresh tokens, and session JSON are never written in
/// plain text.
class SecureSupabaseLocalStorage extends LocalStorage {
  SecureSupabaseLocalStorage({
    required this.secureStorage,
    required this.persistSessionKey,
  });

  final SecureKeyValueStore secureStorage;
  final String persistSessionKey;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    // Read once so the in-memory vault cache is warmed for the immediate
    // accessToken() call that follows in SupabaseAuth.initialize().
    final token = await secureStorage.read(persistSessionKey);
    return token != null && token.isNotEmpty;
  }

  @override
  Future<String?> accessToken() => secureStorage.read(persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      secureStorage.write(persistSessionKey, persistSessionString);

  @override
  Future<void> removePersistedSession() =>
      secureStorage.delete(persistSessionKey);
}

/// Encrypted PKCE code-verifier storage for Supabase GoTrue.
class SecureGotrueAsyncStorage extends GotrueAsyncStorage {
  SecureGotrueAsyncStorage({required this.secureStorage});

  final SecureKeyValueStore secureStorage;

  @override
  Future<String?> getItem({required String key}) => secureStorage.read(key);

  @override
  Future<void> removeItem({required String key}) => secureStorage.delete(key);

  @override
  Future<void> setItem({required String key, required String value}) =>
      secureStorage.write(key, value);
}
