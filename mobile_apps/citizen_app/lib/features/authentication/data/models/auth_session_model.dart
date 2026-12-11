import 'citizen_user_model.dart';

/// Auth lifecycle events emitted by the repository stream.
enum AuthSessionEventType {
  signedIn,
  tokenRefreshed,
  signedOut,
  sessionExpired,
  networkUnavailable,
  userUpdated,
}

class AuthSessionEvent {
  const AuthSessionEvent({
    required this.type,
    this.user,
    this.message,
  });

  final AuthSessionEventType type;
  final CitizenUser? user;
  final String? message;
}

/// Result returned after a successful login.
class SignInResult {
  const SignInResult({
    required this.user,
    this.expiresAt,
  });

  final CitizenUser user;
  final DateTime? expiresAt;
}

/// Result returned after citizen registration.
class RegistrationResult {
  const RegistrationResult({
    required this.email,
    required this.isEmailConfirmationRequired,
    this.user,
  });

  final String email;
  final bool isEmailConfirmationRequired;
  final CitizenUser? user;
}

/// Result of session restoration on splash / app startup.
class SessionRestoreResult {
  const SessionRestoreResult._({
    required this.isAuthenticated,
    this.user,
    this.failureMessage,
    this.wasExpired = false,
    this.isNetworkUnavailable = false,
  });

  const SessionRestoreResult.authenticated(CitizenUser user)
      : this._(isAuthenticated: true, user: user);

  const SessionRestoreResult.networkUnavailable({
    required CitizenUser user,
    String? message,
  }) : this._(
          isAuthenticated: true,
          user: user,
          failureMessage: message,
          isNetworkUnavailable: true,
        );

  const SessionRestoreResult.sessionExpired({
    String? failureMessage,
  }) : this._(
          isAuthenticated: false,
          failureMessage: failureMessage,
          wasExpired: true,
        );

  const SessionRestoreResult.unauthenticated({
    String? failureMessage,
    bool wasExpiredOrRejected = false,
  }) : this._(
          isAuthenticated: false,
          failureMessage: failureMessage,
          wasExpired: wasExpiredOrRejected,
        );

  final bool isAuthenticated;
  final CitizenUser? user;
  final String? failureMessage;
  final bool wasExpired;
  final bool isNetworkUnavailable;
}
