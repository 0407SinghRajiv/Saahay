import '../../data/models/auth_session_model.dart';

/// Domain contract for SAHAAY Citizen authentication operations.
abstract class AuthRepository {
  Stream<AuthSessionEvent> get authStateChanges;

  Future<SessionRestoreResult> restoreAndValidateSession();

  Future<SessionRestoreResult> refreshSessionIfNeeded();

  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  });

  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String taluka,
    required String role,
    String shopName = '',
  });

  Future<void> resendVerificationEmail({required String email});

  Future<void> sendPasswordResetEmail({required String email});

  Future<void> signOut();
}
