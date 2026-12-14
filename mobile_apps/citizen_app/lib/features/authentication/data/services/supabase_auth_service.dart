import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/errors/auth_exception.dart';
import '../../../../core/security/input_validator.dart';
import '../../../../core/security/role_guard.dart';
import '../../../../core/security/secure_storage_service.dart';
import '../models/auth_session_model.dart';
import '../models/citizen_user_model.dart';

/// Supabase-backed authentication service reusing the exact SAHAAY website
/// Supabase Auth project, `public.profiles` schema, and user metadata contract.
class SupabaseAuthService {
  SupabaseAuthService({
    required this._client,
    required this._secureStorage,
    String? persistSessionKey,
    this.startupRefreshTimeout = const Duration(seconds: 3),
  }) : _persistSessionKey = persistSessionKey ?? _defaultPersistSessionKey();

  final SupabaseClient _client;
  final SecureStorageService _secureStorage;
  final String _persistSessionKey;
  final Duration startupRefreshTimeout;
  final StreamController<AuthSessionEvent> _backgroundEvents =
      StreamController<AuthSessionEvent>.broadcast();

  Completer<SessionRestoreResult>? _activeRefreshCompleter;
  bool _backgroundVerificationInFlight = false;

  static String _defaultPersistSessionKey() {
    final hostPrefix = Uri.parse(AppConfig.supabaseUrl).host.split('.').first;
    return 'sb-$hostPrefix-auth-token';
  }

  Stream<AuthSessionEvent> get authStateChanges {
    final mappedAuthStream = _client.auth.onAuthStateChange.transform(
      StreamTransformer<AuthState, AuthSessionEvent>.fromHandlers(
        handleData: (authState, sink) async {
          final event = authState.event;
          final session = authState.session;

          if (event == AuthChangeEvent.signedOut) {
            final reason = authState.signOutReason;
            if (reason == SignOutReason.sessionExpired ||
                reason == SignOutReason.sessionMissing) {
              sink.add(
                const AuthSessionEvent(
                  type: AuthSessionEventType.sessionExpired,
                  message: 'Your session has expired. Please sign in again.',
                ),
              );
              return;
            }
            sink.add(
              const AuthSessionEvent(type: AuthSessionEventType.signedOut),
            );
            return;
          }

          if (session == null) {
            return;
          }

          if (event == AuthChangeEvent.signedIn ||
              event == AuthChangeEvent.tokenRefreshed ||
              event == AuthChangeEvent.userUpdated) {
            await _persistSession(session);
            try {
              final citizen = await _verifyUserAndLoadProfile(session.user);
              sink.add(
                AuthSessionEvent(
                  type: event == AuthChangeEvent.tokenRefreshed
                      ? AuthSessionEventType.tokenRefreshed
                      : (event == AuthChangeEvent.userUpdated
                          ? AuthSessionEventType.userUpdated
                          : AuthSessionEventType.signedIn),
                  user: citizen,
                ),
              );
            } on AppAuthException catch (err) {
              if (err.type == AuthErrorType.unauthorizedRole) {
                await signOut();
                sink.add(
                  AuthSessionEvent(
                    type: AuthSessionEventType.signedOut,
                    message: err.message,
                  ),
                );
              } else if (err.type == AuthErrorType.sessionExpired) {
                sink.add(
                  AuthSessionEvent(
                    type: AuthSessionEventType.sessionExpired,
                    message: err.message,
                  ),
                );
              }
            } catch (err) {
              final mapped = AuthErrorMapper.fromError(err);
              if (AuthErrorMapper.isNetworkOrTimeout(err)) {
                try {
                  final fallbackRole = RoleGuard.verifyCitizenAuthorization(
                    user: session.user,
                  );
                  sink.add(
                    AuthSessionEvent(
                      type: AuthSessionEventType.tokenRefreshed,
                      user: CitizenUser.fromSupabase(
                        user: session.user,
                        verifiedRole: fallbackRole,
                      ),
                    ),
                  );
                } catch (_) {}
                return;
              }
              if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
                sink.add(
                  AuthSessionEvent(
                    type: AuthSessionEventType.sessionExpired,
                    message: mapped.message,
                  ),
                );
              }
            }
          }
        },
        handleError: (error, _, sink) {
          final mapped = AuthErrorMapper.fromError(error);
          if (AuthErrorMapper.isNetworkOrTimeout(error)) {
            sink.add(
              AuthSessionEvent(
                type: AuthSessionEventType.networkUnavailable,
                message: mapped.message,
              ),
            );
            return;
          }
          if (AuthErrorMapper.isGenuineSessionInvalidation(error)) {
            sink.add(
              AuthSessionEvent(
                type: AuthSessionEventType.sessionExpired,
                message: mapped.message,
              ),
            );
          }
        },
      ),
    );

    return _mergeStreams(mappedAuthStream, _backgroundEvents.stream);
  }

  Stream<AuthSessionEvent> _mergeStreams(
    Stream<AuthSessionEvent> primary,
    Stream<AuthSessionEvent> secondary,
  ) {
    late final StreamController<AuthSessionEvent> controller;
    StreamSubscription<AuthSessionEvent>? subA;
    StreamSubscription<AuthSessionEvent>? subB;

    controller = StreamController<AuthSessionEvent>(
      onListen: () {
        subA = primary.listen(
          controller.add,
          onError: controller.addError,
        );
        subB = secondary.listen(
          controller.add,
          onError: controller.addError,
        );
      },
      onCancel: () async {
        await subA?.cancel();
        await subB?.cancel();
      },
    );
    return controller.stream;
  }

  Future<void> _persistSession(Session session) async {
    if (!_secureStorage.persistToDisk) return;
    try {
      await _secureStorage.write(
        _persistSessionKey,
        jsonEncode(session.toJson()),
      );
    } catch (_) {
      // Non-fatal: Supabase's own localStorage adapter also handles storage.
    }
  }

  Future<Session?> _resolveLocalSession() async {
    final inMemory = _client.auth.currentSession;
    if (inMemory != null) return inMemory;

    final raw = await _secureStorage.read(_persistSessionKey);
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }

    // Parse encrypted local session JSON without triggering an eager
    // blocking network refresh inside GoTrue's recoverSession().
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final parsed = Session.fromJson(decoded);
        if (parsed != null) {
          return parsed;
        }
      }
    } catch (_) {
      // Ignore malformed JSON; treat as unauthenticated.
    }

    return _client.auth.currentSession;
  }

  /// Restores persisted encrypted session with fast local validation so the
  /// splash screen never stalls on network round-trips or sequential profile
  /// queries when a valid session exists.
  Future<SessionRestoreResult> restoreAndValidateSession() async {
    try {
      final session = await _resolveLocalSession();
      if (session == null) {
        return const SessionRestoreResult.unauthenticated();
      }

      if (!session.isExpired) {
        try {
          final verifiedRole = RoleGuard.verifyCitizenAuthorization(
            user: session.user,
          );
          final localUser = CitizenUser.fromSupabase(
            user: session.user,
            verifiedRole: verifiedRole,
          );
          unawaited(_verifySessionInBackground(session));
          return SessionRestoreResult.authenticated(localUser);
        } on AppAuthException catch (roleErr) {
          await signOut();
          return SessionRestoreResult.unauthenticated(
            failureMessage: roleErr.message,
            wasExpiredOrRejected: true,
          );
        }
      }

      return await _refreshAndValidateSession(session, isStartup: true);
    } on AppAuthException catch (err) {
      if (err.type == AuthErrorType.unauthorizedRole) {
        await signOut();
      }
      return SessionRestoreResult.sessionExpired(failureMessage: err.message);
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      return SessionRestoreResult.unauthenticated(
        failureMessage: mapped.message,
        wasExpiredOrRejected: false,
      );
    }
  }

  /// Refreshes an expired or offline-deferred session when network connectivity
  /// becomes available or when the app resumes from background.
  Future<SessionRestoreResult> refreshSessionIfNeeded() async {
    final session = await _resolveLocalSession();
    if (session == null) {
      return const SessionRestoreResult.unauthenticated();
    }

    if (!session.isExpired) {
      try {
        final verifiedRole = RoleGuard.verifyCitizenAuthorization(
          user: session.user,
        );
        unawaited(_verifySessionInBackground(session));
        return SessionRestoreResult.authenticated(
          CitizenUser.fromSupabase(
            user: session.user,
            verifiedRole: verifiedRole,
          ),
        );
      } on AppAuthException catch (roleErr) {
        await signOut();
        return SessionRestoreResult.sessionExpired(
          failureMessage: roleErr.message,
        );
      }
    }

    return _refreshAndValidateSession(session, isStartup: false);
  }

  Future<SessionRestoreResult> _refreshAndValidateSession(
    Session localSession, {
    bool isStartup = false,
  }) async {
    final existingCompleter = _activeRefreshCompleter;
    if (existingCompleter != null) {
      return existingCompleter.future;
    }

    final completer = Completer<SessionRestoreResult>();
    _activeRefreshCompleter = completer;

    try {
      final result = await _performRefreshAndValidate(
        localSession,
        isStartup: isStartup,
      );
      completer.complete(result);
      return result;
    } catch (err) {
      final mapped = AuthErrorMapper.fromError(err);
      final fallback = SessionRestoreResult.unauthenticated(
        failureMessage: mapped.message,
      );
      completer.complete(fallback);
      return fallback;
    } finally {
      _activeRefreshCompleter = null;
    }
  }

  Future<SessionRestoreResult> _performRefreshAndValidate(
    Session localSession, {
    bool isStartup = false,
  }) async {
    final refreshToken = localSession.refreshToken;
    if (refreshToken == null || refreshToken.trim().isEmpty) {
      await signOut();
      return const SessionRestoreResult.sessionExpired(
        failureMessage: 'Your session has expired. Please sign in again.',
      );
    }

    // Enforce local citizen role check immediately before waiting on network.
    try {
      RoleGuard.verifyCitizenAuthorization(user: localSession.user);
    } on AppAuthException catch (roleErr) {
      await signOut();
      return SessionRestoreResult.sessionExpired(failureMessage: roleErr.message);
    }

    final timeout =
        isStartup ? startupRefreshTimeout : AppConfig.requestTimeout;
    final refreshFuture = _client.auth.refreshSession(refreshToken);

    try {
      final refreshed = await refreshFuture.timeout(timeout);
      final nextSession = refreshed.session ?? _client.auth.currentSession;
      if (nextSession == null) {
        await signOut();
        return const SessionRestoreResult.sessionExpired(
          failureMessage: 'Your session has expired. Please sign in again.',
        );
      }

      await _persistSession(nextSession);

      final verifiedRole = RoleGuard.verifyCitizenAuthorization(
        user: nextSession.user,
      );

      if (isStartup) {
        // Verify public.profiles & server user silently after navigating
        // so splash transition is never delayed by a second network round-trip.
        final quickUser = CitizenUser.fromSupabase(
          user: nextSession.user,
          verifiedRole: verifiedRole,
        );
        unawaited(_verifyUserProfileInBackground(nextSession.user));
        return SessionRestoreResult.authenticated(quickUser);
      }

      final citizen =
          await _verifyUserAndLoadProfile(nextSession.user).catchError(
        (Object err) {
          if (err is AppAuthException &&
              err.type == AuthErrorType.unauthorizedRole) {
            throw err;
          }
          return CitizenUser.fromSupabase(
            user: nextSession.user,
            verifiedRole: verifiedRole,
          );
        },
      );
      return SessionRestoreResult.authenticated(citizen);
    } on TimeoutException catch (err) {
      // On slow networks, let the citizen into Home with their verified local
      // session and keep monitoring the in-flight refresh outcome silently.
      if (isStartup) {
        unawaited(_awaitBackgroundRefreshOutcome(refreshFuture));
      }
      return _offlineFallbackResult(localSession, err.message);
    } on AppAuthException catch (err) {
      if (err.type == AuthErrorType.unauthorizedRole ||
          err.type == AuthErrorType.sessionExpired) {
        await signOut();
        return SessionRestoreResult.sessionExpired(failureMessage: err.message);
      }
      return _offlineFallbackResult(localSession, err.message);
    } catch (err) {
      if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
        final mapped = AuthErrorMapper.fromError(err);
        await signOut();
        return SessionRestoreResult.sessionExpired(
          failureMessage: mapped.message,
        );
      }

      // Network offline, DNS error, timeout, or transient server error:
      // NEVER wipe stored tokens or sign out. Keep the user signed in
      // offline until connectivity recovers.
      final mapped = AuthErrorMapper.fromError(err);
      return _offlineFallbackResult(localSession, mapped.message);
    }
  }

  Future<void> _awaitBackgroundRefreshOutcome(
    Future<AuthResponse> refreshFuture,
  ) async {
    try {
      final refreshed = await refreshFuture;
      final nextSession = refreshed.session ?? _client.auth.currentSession;
      if (nextSession == null) {
        await signOut();
        _backgroundEvents.add(
          const AuthSessionEvent(
            type: AuthSessionEventType.sessionExpired,
            message: 'Your session has expired. Please sign in again.',
          ),
        );
        return;
      }

      await _persistSession(nextSession);
      final citizen = await _verifyUserAndLoadProfile(nextSession.user);
      _backgroundEvents.add(
        AuthSessionEvent(
          type: AuthSessionEventType.tokenRefreshed,
          user: citizen,
        ),
      );
    } on AppAuthException catch (err) {
      if (err.type == AuthErrorType.unauthorizedRole ||
          err.type == AuthErrorType.sessionExpired) {
        await signOut();
        _backgroundEvents.add(
          AuthSessionEvent(
            type: AuthSessionEventType.sessionExpired,
            message: err.message,
          ),
        );
      }
    } catch (err) {
      if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
        final mapped = AuthErrorMapper.fromError(err);
        await signOut();
        _backgroundEvents.add(
          AuthSessionEvent(
            type: AuthSessionEventType.sessionExpired,
            message: mapped.message,
          ),
        );
      }
    }
  }

  Future<void> _verifyUserProfileInBackground(User user) async {
    try {
      final citizenUser = await _verifyUserAndLoadProfile(user);
      _backgroundEvents.add(
        AuthSessionEvent(
          type: AuthSessionEventType.userUpdated,
          user: citizenUser,
        ),
      );
    } on AppAuthException catch (err) {
      if (err.type == AuthErrorType.unauthorizedRole ||
          err.type == AuthErrorType.sessionExpired) {
        await signOut();
        _backgroundEvents.add(
          AuthSessionEvent(
            type: AuthSessionEventType.sessionExpired,
            message: err.message,
          ),
        );
      }
    } catch (_) {
      // Transient profile lookup failure does not revoke a valid session.
    }
  }

  Future<SessionRestoreResult> _offlineFallbackResult(
    Session localSession,
    String? networkMessage,
  ) async {
    try {
      final verifiedRole = RoleGuard.verifyCitizenAuthorization(
        user: localSession.user,
      );
      return SessionRestoreResult.networkUnavailable(
        user: CitizenUser.fromSupabase(
          user: localSession.user,
          verifiedRole: verifiedRole,
        ),
        message: networkMessage,
      );
    } on AppAuthException catch (roleErr) {
      await signOut();
      return SessionRestoreResult.sessionExpired(
        failureMessage: roleErr.message,
      );
    }
  }

  Future<void> _verifySessionInBackground(Session session) async {
    if (_backgroundVerificationInFlight) return;
    _backgroundVerificationInFlight = true;
    try {
      final userResponse =
          await _client.auth.getUser().timeout(AppConfig.requestTimeout);
      final serverUser = userResponse.user;
      if (serverUser == null) {
        await signOut();
        _backgroundEvents.add(
          const AuthSessionEvent(
            type: AuthSessionEventType.sessionExpired,
            message: 'Your session is no longer valid. Please sign in again.',
          ),
        );
        return;
      }

      final citizenUser = await _verifyUserAndLoadProfile(serverUser);
      _backgroundEvents.add(
        AuthSessionEvent(
          type: AuthSessionEventType.userUpdated,
          user: citizenUser,
        ),
      );
    } on AppAuthException catch (err) {
      if (err.type == AuthErrorType.unauthorizedRole ||
          err.type == AuthErrorType.sessionExpired) {
        await signOut();
        _backgroundEvents.add(
          AuthSessionEvent(
            type: AuthSessionEventType.sessionExpired,
            message: err.message,
          ),
        );
      }
    } catch (err) {
      if (AuthErrorMapper.isGenuineSessionInvalidation(err)) {
        final mapped = AuthErrorMapper.fromError(err);
        await signOut();
        _backgroundEvents.add(
          AuthSessionEvent(
            type: AuthSessionEventType.sessionExpired,
            message: mapped.message,
          ),
        );
      }
      // Transient offline/timeout during background check is ignored safely.
    } finally {
      _backgroundVerificationInFlight = false;
    }
  }

  /// Signs in an existing citizen via email or 10-digit mobile number + password.
  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  }) async {
    final identifierError = InputValidator.validateLoginIdentifier(identifier);
    if (identifierError != null) {
      throw AppAuthException(
        type: AuthErrorType.validationError,
        message: identifierError,
        statusCode: 400,
      );
    }
    final passwordError = InputValidator.validateLoginPassword(password);
    if (passwordError != null) {
      throw AppAuthException(
        type: AuthErrorType.validationError,
        message: passwordError,
        statusCode: 400,
      );
    }

    await _secureStorage.setPersistToDisk(rememberSession);

    final authEmail = InputValidator.normalizeAuthEmail(identifier);
    final response = await _client.auth
        .signInWithPassword(email: authEmail, password: password)
        .timeout(AppConfig.requestTimeout);

    final user = response.user;
    final session = response.session;
    if (user == null || session == null) {
      throw const AppAuthException(
        type: AuthErrorType.invalidCredentials,
        message: 'Unable to establish an authenticated session. Please try again.',
        statusCode: 401,
      );
    }

    await _persistSession(session);

    // Re-verify with server and enforce Citizen-only role authorization.
    final fallbackPhone = identifier.contains('@')
        ? ''
        : InputValidator.normalizePhoneDigits(identifier);
    final citizenUser = await _verifyUserAndLoadProfile(
      user,
      fallbackPhone: fallbackPhone,
      syncMissingProfile: true,
    );

    final expiresAt = session.expiresAt != null
        ? DateTime.fromMillisecondsSinceEpoch(session.expiresAt! * 1000)
        : null;

    return SignInResult(user: citizenUser, expiresAt: expiresAt);
  }

  /// Registers a new Citizen (Resident / Shopkeeper / Volunteer) matching
  /// the website's `signUpCitizen` contract.
  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String taluka,
    required String role,
    String shopName = '',
  }) async {
    final cleanName = InputValidator.sanitizeText(fullName);
    final cleanEmail = InputValidator.sanitizeText(email).toLowerCase();
    final cleanPhone = InputValidator.sanitizeText(phone);
    final cleanTaluka = InputValidator.sanitizeText(taluka);
    final cleanShop = InputValidator.sanitizeText(shopName);
    final citizenRole = RoleGuard.sanitizeCitizenRegistrationRole(role);

    final errors = <String?>[
      InputValidator.validateFullName(cleanName),
      InputValidator.validateEmail(cleanEmail),
      InputValidator.validateMobile(cleanPhone),
      InputValidator.validateTaluka(cleanTaluka),
      InputValidator.validateShopName(
        cleanShop,
        required: citizenRole == 'shopkeeper',
      ),
      InputValidator.validateRegistrationPassword(password),
    ].whereType<String>().toList();

    if (errors.isNotEmpty) {
      throw AppAuthException(
        type: AuthErrorType.validationError,
        message: errors.first,
        statusCode: 400,
      );
    }

    final response = await _client.auth
        .signUp(
          email: cleanEmail,
          password: password,
          data: <String, dynamic>{
            'name': cleanName,
            'phone': cleanPhone,
            'taluka': cleanTaluka,
            'role': citizenRole,
            'shopName': citizenRole == 'shopkeeper' ? cleanShop : '',
          },
        )
        .timeout(AppConfig.requestTimeout);

    final user = response.user;
    final session = response.session;

    if (user == null) {
      throw const AppAuthException(
        type: AuthErrorType.serverError,
        message: 'Registration failed. Please try again.',
      );
    }

    // Supabase returns user != null and session == null when email confirmation
    // is required. Do NOT authenticate unverified accounts.
    final isEmailConfirmationRequired = session == null;
    if (isEmailConfirmationRequired) {
      // Best-effort profile insert only if RLS permits public insert; never fail registration.
      await _bestEffortProfileUpsert(
        userId: user.id,
        fullName: cleanName,
        phone: cleanPhone,
        email: cleanEmail,
        taluka: cleanTaluka,
        role: citizenRole,
        shopName: citizenRole == 'shopkeeper' ? cleanShop : '',
      );

      return RegistrationResult(
        email: cleanEmail,
        isEmailConfirmationRequired: true,
      );
    }

    // If Supabase auto-confirms email (session returned), validate citizen role,
    // persist encrypted tokens synchronously, and sync profile.
    await _secureStorage.setPersistToDisk(true);
    await _persistSession(session);
    final verifiedRole = RoleGuard.verifyCitizenAuthorization(user: user);
    await _bestEffortProfileUpsert(
      userId: user.id,
      fullName: cleanName,
      phone: cleanPhone,
      email: cleanEmail,
      taluka: cleanTaluka,
      role: verifiedRole,
      shopName: citizenRole == 'shopkeeper' ? cleanShop : '',
    );

    return RegistrationResult(
      email: cleanEmail,
      isEmailConfirmationRequired: false,
      user: CitizenUser.fromSupabase(
        user: user,
        verifiedRole: verifiedRole,
      ),
    );
  }

  /// Resends the Supabase signup email confirmation link.
  Future<void> resendVerificationEmail({required String email}) async {
    final cleanEmail = InputValidator.sanitizeText(email).toLowerCase();
    final emailErr = InputValidator.validateEmail(cleanEmail);
    if (emailErr != null) {
      throw AppAuthException(
        type: AuthErrorType.validationError,
        message: emailErr,
        statusCode: 400,
      );
    }

    await _client.auth
        .resend(type: OtpType.signup, email: cleanEmail)
        .timeout(AppConfig.requestTimeout);
  }

  /// Sends a password recovery email via Supabase Auth.
  Future<void> sendPasswordResetEmail({required String email}) async {
    final cleanEmail = InputValidator.sanitizeText(email).toLowerCase();
    final emailErr = InputValidator.validateEmail(cleanEmail);
    if (emailErr != null) {
      throw AppAuthException(
        type: AuthErrorType.validationError,
        message: emailErr,
        statusCode: 400,
      );
    }

    await _client.auth
        .resetPasswordForEmail(cleanEmail)
        .timeout(AppConfig.requestTimeout);
  }

  /// Clears server session (best-effort) and purges encrypted local tokens.
  Future<void> signOut() async {
    try {
      await _client.auth.signOut().timeout(const Duration(seconds: 6));
    } catch (_) {
      // Always continue clearing local encrypted session even if offline.
    } finally {
      await _secureStorage.deleteAll();
    }
  }

  Future<CitizenUser> updateProfile({
    required String fullName,
    required String phone,
    required String taluka,
    String? shopName,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppAuthException(
        type: AuthErrorType.sessionExpired,
        message: 'Your session has expired. Please sign in again.',
        statusCode: 401,
      );
    }

    final cleanName = InputValidator.sanitizeText(fullName);
    final cleanPhone = InputValidator.sanitizeText(phone);
    final cleanTaluka = InputValidator.sanitizeText(taluka);
    final cleanShop =
        shopName != null ? InputValidator.sanitizeText(shopName) : null;

    final errors = <String?>[
      InputValidator.validateFullName(cleanName),
      InputValidator.validateMobile(cleanPhone),
      InputValidator.validateTaluka(cleanTaluka),
    ].whereType<String>().toList();

    if (errors.isNotEmpty) {
      throw AppAuthException(
        type: AuthErrorType.validationError,
        message: errors.first,
        statusCode: 400,
      );
    }

    // Never allow client-side modification of role.
    final updateColumns = <String, dynamic>{
      'full_name': cleanName,
      'phone': cleanPhone,
      'taluka': cleanTaluka,
      'shop_name': ?cleanShop,
    };

    await _client
        .from('profiles')
        .update(updateColumns)
        .eq('id', user.id)
        .timeout(AppConfig.requestTimeout);

    final userResponse = await _client.auth
        .updateUser(
          UserAttributes(
            data: <String, dynamic>{
              'name': cleanName,
              'phone': cleanPhone,
              'taluka': cleanTaluka,
              'shopName': ?cleanShop,
            },
          ),
        )
        .timeout(AppConfig.requestTimeout);

    final updatedUser = userResponse.user ?? user;
    final currentSession = _client.auth.currentSession;
    if (currentSession != null) {
      await _persistSession(currentSession);
    }

    return _verifyUserAndLoadProfile(
      updatedUser,
      fallbackPhone: cleanPhone,
    );
  }

  Future<CitizenUser> _verifyUserAndLoadProfile(
    User user, {
    String fallbackPhone = '',
    bool syncMissingProfile = false,
  }) async {
    // Parameterized PostgREST query to `public.profiles` (no raw SQL).
    // Note: live `public.profiles` columns are id, full_name, phone, role, taluka, shop_name, created_at.
    Map<String, dynamic>? dbProfile;
    try {
      dbProfile = await _client
          .from('profiles')
          .select('id, full_name, phone, taluka, role, shop_name')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(AppConfig.requestTimeout);
    } catch (_) {
      // Gracefully rely on verified auth metadata if `profiles` table
      // is unavailable or restricted by RLS, matching website `supabaseClient.js`.
      dbProfile = null;
    }

    // Enforce Citizen-only authorization before granting access.
    try {
      final verifiedRole = RoleGuard.verifyCitizenAuthorization(
        user: user,
        dbProfile: dbProfile,
      );

      final citizenUser = CitizenUser.fromSupabase(
        user: user,
        verifiedRole: verifiedRole,
        dbProfile: dbProfile,
        fallbackPhone: fallbackPhone,
      );

      // If user verified email and logged in for the first time, sync `profiles`
      // row if missing.
      if (syncMissingProfile && dbProfile == null) {
        await _bestEffortProfileUpsert(
          userId: citizenUser.id,
          fullName: citizenUser.fullName,
          phone: citizenUser.phone,
          email: citizenUser.email,
          taluka: citizenUser.taluka,
          role: verifiedRole,
          shopName: citizenUser.shopName,
        );
      }

      return citizenUser;
    } on AppAuthException catch (err) {
      if (err.type == AuthErrorType.unauthorizedRole) {
        await signOut();
      }
      rethrow;
    }
  }

  Future<void> _bestEffortProfileUpsert({
    required String userId,
    required String fullName,
    required String phone,
    required String email,
    required String taluka,
    required String role,
    required String shopName,
  }) async {
    try {
      await _client
          .from('profiles')
          .upsert(
            <String, dynamic>{
              'id': userId,
              'full_name': fullName,
              'phone': phone,
              'taluka': taluka,
              'role': role,
              'shop_name': shopName,
            },
            onConflict: 'id',
          )
          .timeout(AppConfig.requestTimeout);
    } catch (_) {
      // Rely on verified auth metadata if `profiles` table/policy denies anon upsert.
    }
  }
}
