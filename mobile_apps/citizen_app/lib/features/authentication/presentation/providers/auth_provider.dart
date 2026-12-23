import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/errors/auth_exception.dart';
import '../../data/models/auth_session_model.dart';
import '../../data/models/citizen_user_model.dart';
import '../../domain/repositories/auth_repository.dart';

/// Authentication lifecycle state for the SAHAAY Citizen App.
enum AuthStatus {
  initializing,
  authenticated,
  unauthenticated,
  loading,
  sessionRefreshing,
  sessionExpired,
  networkUnavailable,
  emailVerificationRequired,
}

/// Manages authentication state, secure session restoration, token refresh
/// updates, offline resilience, citizen role validation, and recovery flows.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required this._repository,
    CitizenUser? initialUser,
    AuthStatus initialStatus = AuthStatus.initializing,
  })  : _currentUser = initialUser,
        _status = initialStatus;

  final AuthRepository _repository;
  StreamSubscription<AuthSessionEvent>? _authSubscription;

  AuthStatus _status;
  CitizenUser? _currentUser;
  bool _isBusy = false;
  bool _isInitializing = false;
  bool _isRefreshing = false;
  bool _disposed = false;
  bool _rememberSession = true;
  String? _errorMessage;
  String? _infoMessage;
  String? _pendingVerificationEmail;
  AuthErrorType? _lastErrorType;

  AuthStatus get status => _status;
  CitizenUser? get currentUser => _currentUser;
  bool get isLoading => _isBusy || _status == AuthStatus.loading;
  bool get isInitializing => _isInitializing;
  bool get isRefreshing => _isRefreshing || _status == AuthStatus.sessionRefreshing;
  bool get isOfflineSession => _status == AuthStatus.networkUnavailable;
  bool get isInitialized => _status != AuthStatus.initializing;
  bool get isAuthenticated =>
      _currentUser != null &&
      (_status == AuthStatus.authenticated ||
          _status == AuthStatus.networkUnavailable ||
          _status == AuthStatus.sessionRefreshing);
  bool get rememberSession => _rememberSession;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;
  String? get pendingVerificationEmail => _pendingVerificationEmail;
  AuthErrorType? get lastErrorType => _lastErrorType;

  void setRememberSession(bool value) {
    if (_rememberSession == value) return;
    _rememberSession = value;
    notifyListeners();
  }

  void clearMessages() {
    if (_errorMessage == null &&
        _infoMessage == null &&
        _lastErrorType == null) {
      return;
    }
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorType = null;
    notifyListeners();
  }

  void returnToLoginFromVerification() {
    _pendingVerificationEmail = null;
    _status = AuthStatus.unauthenticated;
    _errorMessage = null;
    _infoMessage =
        'Once you click the confirmation link in your email, sign in below.';
    notifyListeners();
  }

  /// Restores and validates any persisted session on startup.
  /// Idempotent when already initialized or in progress.
  Future<void> initializeSession() async {
    if (_isInitializing) return;
    if (isAuthenticated) {
      _ensureAuthListener();
      return;
    }

    _isInitializing = true;
    _status = _currentUser != null
        ? AuthStatus.sessionRefreshing
        : AuthStatus.initializing;
    notifyListeners();

    try {
      _ensureAuthListener();
      final result = await _repository.restoreAndValidateSession();
      _applyRestoreResult(result);
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      if (AuthErrorMapper.isNetworkOrTimeout(err) && _currentUser != null) {
        _status = AuthStatus.networkUnavailable;
        _lastErrorType = AuthErrorType.networkError;
      } else if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
        _currentUser = null;
        _status = AuthStatus.sessionExpired;
        _errorMessage = mapped.message;
        _lastErrorType = AuthErrorType.sessionExpired;
      } else {
        _currentUser = null;
        _status = AuthStatus.unauthenticated;
        _errorMessage = mapped.message;
        _lastErrorType = mapped.type;
      }
    } finally {
      _isInitializing = false;
      _safeNotify();
    }
  }

  /// Refreshes an expired or offline-deferred session when app returns from
  /// background or network becomes available.
  Future<void> refreshSessionIfNeeded() async {
    if (_isInitializing || _isRefreshing || _isBusy || _currentUser == null) {
      return;
    }

    _isRefreshing = true;
    final previousStatus = _status;
    _status = AuthStatus.sessionRefreshing;
    notifyListeners();

    try {
      final result = await _repository.refreshSessionIfNeeded();
      if (result.isAuthenticated && result.user != null) {
        _applyRestoreResult(result);
      } else if (result.wasExpired) {
        _currentUser = null;
        _status = AuthStatus.sessionExpired;
        _errorMessage = result.failureMessage ??
            'Your session has expired. Please sign in again.';
        _lastErrorType = AuthErrorType.sessionExpired;
      } else if (_currentUser != null) {
        _status = previousStatus == AuthStatus.networkUnavailable
            ? AuthStatus.networkUnavailable
            : AuthStatus.authenticated;
      } else {
        _status = AuthStatus.unauthenticated;
      }
    } catch (err) {
      if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
        final mapped = AuthErrorMapper.fromError(err);
        _currentUser = null;
        _status = AuthStatus.sessionExpired;
        _errorMessage = mapped.message;
        _lastErrorType = AuthErrorType.sessionExpired;
      } else if (_currentUser != null) {
        _status = AuthStatus.networkUnavailable;
      }
    } finally {
      _isRefreshing = false;
      _safeNotify();
    }
  }

  void _applyRestoreResult(SessionRestoreResult result) {
    if (result.isAuthenticated && result.user != null) {
      _currentUser = result.user;
      if (result.isNetworkUnavailable) {
        _status = AuthStatus.networkUnavailable;
        _errorMessage = null;
        _lastErrorType = AuthErrorType.networkError;
      } else {
        _status = AuthStatus.authenticated;
        _errorMessage = null;
        _infoMessage = null;
        _lastErrorType = null;
      }
      return;
    }

    _currentUser = null;
    if (result.wasExpired) {
      _status = AuthStatus.sessionExpired;
      _errorMessage = result.failureMessage ??
          'Your session has expired. Please sign in again.';
      _lastErrorType = AuthErrorType.sessionExpired;
    } else {
      _status = AuthStatus.unauthenticated;
      if (result.failureMessage != null && result.wasExpired) {
        _errorMessage = result.failureMessage;
      }
    }
  }

  void _ensureAuthListener() {
    _authSubscription ??= _repository.authStateChanges.listen(
      (event) {
        switch (event.type) {
          case AuthSessionEventType.signedIn:
          case AuthSessionEventType.tokenRefreshed:
          case AuthSessionEventType.userUpdated:
            if (event.user != null) {
              _currentUser = event.user;
              _status = AuthStatus.authenticated;
              _errorMessage = null;
              _lastErrorType = null;
              _safeNotify();
            }
          case AuthSessionEventType.networkUnavailable:
            if (_currentUser != null) {
              _status = AuthStatus.networkUnavailable;
              _lastErrorType = AuthErrorType.networkError;
              _safeNotify();
            }
          case AuthSessionEventType.sessionExpired:
            if (_currentUser != null) {
              _currentUser = null;
              _status = AuthStatus.sessionExpired;
              _errorMessage = event.message ??
                  'Your session has expired. Please sign in again.';
              _lastErrorType = AuthErrorType.sessionExpired;
              _safeNotify();
            }
          case AuthSessionEventType.signedOut:
            if (_status != AuthStatus.emailVerificationRequired) {
              _currentUser = null;
              _status = AuthStatus.unauthenticated;
              if (event.message != null) {
                _errorMessage = event.message;
              }
              _safeNotify();
            }
        }
      },
      onError: (_) {
        // Guard against unhandled stream errors.
      },
    );
  }

  /// Authenticates an existing citizen with email or mobile number + password.
  Future<bool> signIn({
    required String identifier,
    required String password,
  }) async {
    if (_isBusy) return false;
    _isBusy = true;
    _status = AuthStatus.loading;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorType = null;
    notifyListeners();

    try {
      final result = await _repository.signIn(
        identifier: identifier,
        password: password,
        rememberSession: _rememberSession,
      );
      _currentUser = result.user;
      _status = AuthStatus.authenticated;
      _pendingVerificationEmail = null;
      _errorMessage = null;
      _lastErrorType = null;
      _ensureAuthListener();
      return true;
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      _currentUser = null;
      _status = AuthStatus.unauthenticated;
      _errorMessage = mapped.message;
      _lastErrorType = mapped.type;
      if (mapped.type == AuthErrorType.emailNotVerified &&
          identifier.contains('@')) {
        _pendingVerificationEmail = identifier.trim().toLowerCase();
      }
      return false;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  /// Registers a new Citizen account via the existing Supabase Auth flow.
  ///
  /// When email confirmation is required by Supabase (`session == null`),
  /// transitions to [AuthStatus.emailVerificationRequired] instead of
  /// authenticating an unverified user.
  Future<RegistrationResult?> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String taluka,
    required String role,
    String shopName = '',
  }) async {
    if (_isBusy) return null;
    _isBusy = true;
    final previousStatus = _status;
    _status = AuthStatus.loading;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorType = null;
    notifyListeners();

    try {
      final result = await _repository.register(
        fullName: fullName,
        email: email,
        phone: phone,
        password: password,
        taluka: taluka,
        role: role,
        shopName: shopName,
      );

      if (result.isEmailConfirmationRequired) {
        _currentUser = null;
        _pendingVerificationEmail = result.email;
        _status = AuthStatus.emailVerificationRequired;
      } else if (result.user != null) {
        _currentUser = result.user;
        _pendingVerificationEmail = null;
        _status = AuthStatus.authenticated;
        _ensureAuthListener();
      } else {
        _status = previousStatus == AuthStatus.loading
            ? AuthStatus.unauthenticated
            : previousStatus;
      }

      return result;
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      _status = AuthStatus.unauthenticated;
      _errorMessage = mapped.message;
      _lastErrorType = mapped.type;
      return null;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  /// Updates permitted citizen profile fields (name, phone, taluka, shopName).
  /// Role changes are never permitted from client-side updates.
  Future<bool> updateProfile({
    required String fullName,
    required String phone,
    required String taluka,
    String? shopName,
  }) async {
    if (_isBusy) return false;
    _isBusy = true;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorType = null;
    notifyListeners();

    try {
      final updated = await _repository.updateProfile(
        fullName: fullName,
        phone: phone,
        taluka: taluka,
        shopName: shopName,
      );
      _currentUser = updated;
      _infoMessage = 'Profile updated and synced.';
      return true;
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      _errorMessage = mapped.message;
      _lastErrorType = mapped.type;
      return false;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  /// Resends the signup verification email for [email] (or pending email).
  Future<bool> resendVerificationEmail({String? email}) async {
    final target = (email ?? _pendingVerificationEmail ?? '').trim();
    if (_isBusy || target.isEmpty) return false;

    _isBusy = true;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorType = null;
    notifyListeners();

    try {
      await _repository.resendVerificationEmail(email: target);
      _infoMessage = 'Verification email sent again to $target.';
      return true;
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      _errorMessage = mapped.message;
      _lastErrorType = mapped.type;
      return false;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  /// Triggers a password reset email through Supabase Auth.
  Future<bool> sendPasswordResetEmail({required String email}) async {
    if (_isBusy) return false;

    _isBusy = true;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorType = null;
    notifyListeners();

    try {
      await _repository.sendPasswordResetEmail(email: email);
      _infoMessage =
          'If an account exists for ${email.trim().toLowerCase()}, a password reset link has been sent.';
      return true;
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      _errorMessage = mapped.message;
      _lastErrorType = mapped.type;
      return false;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  /// Signs out and clears all encrypted local tokens and session state.
  Future<void> signOut() async {
    if (_isBusy) return;
    _isBusy = true;
    notifyListeners();

    try {
      await _repository.signOut();
    } finally {
      _currentUser = null;
      _pendingVerificationEmail = null;
      _errorMessage = null;
      _infoMessage = null;
      _lastErrorType = null;
      _status = AuthStatus.unauthenticated;
      _isBusy = false;
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _authSubscription?.cancel();
    super.dispose();
  }
}
