import '../../../../core/errors/auth_exception.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/auth_session_model.dart';
import '../models/citizen_user_model.dart';
import '../services/supabase_auth_service.dart';

/// Concrete [AuthRepository] delegating to [SupabaseAuthService] and
/// normalizing all errors through [AuthErrorMapper].
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({required this._authService});

  final SupabaseAuthService _authService;

  @override
  Stream<AuthSessionEvent> get authStateChanges => _authService.authStateChanges;

  @override
  Future<SessionRestoreResult> restoreAndValidateSession() async {
    try {
      return await _authService.restoreAndValidateSession();
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
        return SessionRestoreResult.sessionExpired(
          failureMessage: mapped.message,
        );
      }
      return SessionRestoreResult.unauthenticated(
        failureMessage: mapped.message,
        wasExpiredOrRejected: false,
      );
    }
  }

  @override
  Future<SessionRestoreResult> refreshSessionIfNeeded() async {
    try {
      return await _authService.refreshSessionIfNeeded();
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
        return SessionRestoreResult.sessionExpired(
          failureMessage: mapped.message,
        );
      }
      return SessionRestoreResult.unauthenticated(
        failureMessage: mapped.message,
        wasExpiredOrRejected: false,
      );
    }
  }

  @override
  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  }) async {
    try {
      return await _authService.signIn(
        identifier: identifier,
        password: password,
        rememberSession: rememberSession,
      );
    } catch (err) {
      throw AuthErrorMapper.fromError(err);
    }
  }

  @override
  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String taluka,
    required String role,
    String shopName = '',
  }) async {
    try {
      return await _authService.register(
        fullName: fullName,
        email: email,
        phone: phone,
        password: password,
        taluka: taluka,
        role: role,
        shopName: shopName,
      );
    } catch (err) {
      throw AuthErrorMapper.fromError(err);
    }
  }

  @override
  Future<CitizenUser> updateProfile({
    required String fullName,
    required String phone,
    required String taluka,
    String? shopName,
  }) async {
    try {
      return await _authService.updateProfile(
        fullName: fullName,
        phone: phone,
        taluka: taluka,
        shopName: shopName,
      );
    } catch (err) {
      throw AuthErrorMapper.fromError(err);
    }
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {
    try {
      await _authService.resendVerificationEmail(email: email);
    } catch (err) {
      throw AuthErrorMapper.fromError(err);
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _authService.sendPasswordResetEmail(email: email);
    } catch (err) {
      throw AuthErrorMapper.fromError(err);
    }
  }

  @override
  Future<void> signOut() async {
    await _authService.signOut();
  }
}
