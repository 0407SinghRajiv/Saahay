import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sahaay_citizen/app.dart';
import 'package:sahaay_citizen/core/constants/app_routes.dart';
import 'package:sahaay_citizen/core/errors/auth_exception.dart';
import 'package:sahaay_citizen/core/security/input_validator.dart';
import 'package:sahaay_citizen/core/security/role_guard.dart';
import 'package:sahaay_citizen/core/security/secure_storage_service.dart';
import 'package:sahaay_citizen/core/security/secure_supabase_storage.dart';
import 'package:sahaay_citizen/features/authentication/data/models/auth_session_model.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/authentication/data/services/supabase_auth_service.dart';
import 'package:sahaay_citizen/features/authentication/domain/repositories/auth_repository.dart';
import 'package:sahaay_citizen/features/authentication/presentation/providers/auth_provider.dart';
import 'package:sahaay_citizen/shared/widgets/primary_button.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthRepository implements AuthRepository {
  _MockAuthRepository({
    this.onSignIn,
    this.onRegister,
    this.onRestore,
    this.onRefreshIfNeeded,
  });

  final Future<SignInResult> Function(
    String identifier,
    String password,
    bool rememberSession,
  )? onSignIn;
  final Future<RegistrationResult> Function({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String taluka,
    required String role,
    required String shopName,
  })? onRegister;
  final Future<SessionRestoreResult> Function()? onRestore;
  final Future<SessionRestoreResult> Function()? onRefreshIfNeeded;

  final StreamController<AuthSessionEvent> controller =
      StreamController<AuthSessionEvent>.broadcast();
  bool signedOut = false;

  @override
  Stream<AuthSessionEvent> get authStateChanges => controller.stream;

  @override
  Future<SessionRestoreResult> restoreAndValidateSession() async {
    if (onRestore != null) return onRestore!();
    return const SessionRestoreResult.unauthenticated();
  }

  @override
  Future<SessionRestoreResult> refreshSessionIfNeeded() async {
    if (onRefreshIfNeeded != null) return onRefreshIfNeeded!();
    return restoreAndValidateSession();
  }

  @override
  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  }) async {
    if (onSignIn != null) {
      return onSignIn!(identifier, password, rememberSession);
    }
    throw const AppAuthException(
      type: AuthErrorType.invalidCredentials,
      message: 'Invalid email/mobile number or password.',
    );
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
    if (onRegister != null) {
      return onRegister!(
        fullName: fullName,
        email: email,
        phone: phone,
        password: password,
        taluka: taluka,
        role: role,
        shopName: shopName,
      );
    }
    return RegistrationResult(
      email: email,
      isEmailConfirmationRequired: true,
    );
  }

  @override
  Future<CitizenUser> updateProfile({
    required String fullName,
    required String phone,
    required String taluka,
    String? shopName,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> resendVerificationEmail({required String email}) async {}

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {}

  @override
  Future<void> signOut() async {
    signedOut = true;
    controller.add(
      const AuthSessionEvent(type: AuthSessionEventType.signedOut),
    );
  }
}

User _makeSupabaseUser({
  String id = 'user-1',
  String email = 'citizen@example.com',
  Map<String, dynamic>? userMetadata,
  Map<String, dynamic>? appMetadata,
}) {
  return User(
    id: id,
    appMetadata: appMetadata ?? <String, dynamic>{},
    userMetadata: userMetadata ?? <String, dynamic>{},
    aud: 'authenticated',
    createdAt: DateTime.now().toIso8601String(),
    email: email,
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('InputValidator & SQLi Defense', () {
    test('rejects invalid emails and SQL injection attempts', () {
      expect(InputValidator.validateEmail(''), isNotNull);
      expect(InputValidator.validateEmail('not-an-email'), isNotNull);
      expect(InputValidator.validateEmail("' OR 1=1--@evil.com"), isNotNull);
      expect(InputValidator.validateEmail('a' * 260 + '@gmail.com'), isNotNull);
      expect(InputValidator.validateEmail('ramesh.kadam@gmail.com'), isNull);
    });

    test('rejects invalid mobile numbers and SQL injection in identifier', () {
      expect(InputValidator.validateMobile('12345'), isNotNull);
      expect(InputValidator.validateMobile('1234567890'), isNotNull);
      expect(
        InputValidator.validateLoginIdentifier("admin' OR '1'='1"),
        isNotNull,
      );
      expect(
        InputValidator.validateLoginIdentifier('"; DROP TABLE profiles;--'),
        isNotNull,
      );
      expect(InputValidator.validateMobile('+91 98200 11223'), isNull);
      expect(InputValidator.validateLoginIdentifier('9820011223'), isNull);
    });

    test('normalizes identifiers identically to website normalizeAuthEmail', () {
      expect(
        InputValidator.normalizeAuthEmail('  Ramesh.Kadam@GMAIL.com '),
        equals('ramesh.kadam@gmail.com'),
      );
      expect(
        InputValidator.normalizeAuthEmail('+91 98200 11223'),
        equals('9820011223@sahaay.citizen.in'),
      );
    });

    test('enforces registration password strength and confirmation', () {
      expect(
        InputValidator.validateRegistrationPassword('weak1'),
        isNotNull,
      );
      expect(
        InputValidator.validateRegistrationPassword('lowercase1'),
        isNotNull,
      );
      expect(
        InputValidator.validateRegistrationPassword('NoDigitsHere'),
        isNotNull,
      );
      expect(
        InputValidator.validateRegistrationPassword('StrongPass1'),
        isNull,
      );
      expect(
        InputValidator.validateConfirmPassword('StrongPass2', 'StrongPass1'),
        isNotNull,
      );
      expect(
        InputValidator.validateConfirmPassword('StrongPass1', 'StrongPass1'),
        isNull,
      );
    });

    test('rejects SQLi or script payloads in full name', () {
      expect(
        InputValidator.validateFullName("Robert'); DROP TABLE profiles;--"),
        isNotNull,
      );
      expect(InputValidator.validateFullName('<script>alert(1)</script>'), isNotNull);
      expect(InputValidator.validateFullName('Ramesh G. Kadam'), isNull);
    });
  });

  group('RoleGuard Citizen Authorization', () {
    test('allows valid citizen roles', () {
      for (final role in ['resident', 'shopkeeper', 'volunteer']) {
        final user = _makeSupabaseUser(userMetadata: {'role': role});
        expect(
          RoleGuard.verifyCitizenAuthorization(user: user),
          equals(role),
        );
      }
    });

    test('rejects Authority roles from user_metadata, app_metadata, or profiles',
        () {
      final talukaOfficer = _makeSupabaseUser(
        userMetadata: {'role': 'TALUKA_AUTHORITY'},
      );
      expect(
        () => RoleGuard.verifyCitizenAuthorization(user: talukaOfficer),
        throwsA(
          isA<AppAuthException>().having(
            (e) => e.type,
            'type',
            AuthErrorType.unauthorizedRole,
          ),
        ),
      );

      final officialFlagUser = _makeSupabaseUser(
        userMetadata: {'role': 'resident', 'is_official_authority': true},
      );
      expect(
        () => RoleGuard.verifyCitizenAuthorization(user: officialFlagUser),
        throwsA(isA<AppAuthException>()),
      );

      final dbAuthorityUser = _makeSupabaseUser(
        userMetadata: {'role': 'resident'},
      );
      expect(
        () => RoleGuard.verifyCitizenAuthorization(
          user: dbAuthorityUser,
          dbProfile: {'role': 'DISTRICT_AUTHORITY'},
        ),
        throwsA(isA<AppAuthException>()),
      );
    });

    test('blocks privileged roles during citizen registration', () {
      expect(
        () => RoleGuard.sanitizeCitizenRegistrationRole('DISTRICT_AUTHORITY'),
        throwsA(isA<AppAuthException>()),
      );
      expect(
        () => RoleGuard.sanitizeCitizenRegistrationRole('admin'),
        throwsA(isA<AppAuthException>()),
      );
      expect(
        RoleGuard.sanitizeCitizenRegistrationRole('shopkeeper'),
        equals('shopkeeper'),
      );
    });
  });

  group('AuthErrorMapper API & Network Error Handling', () {
    test('maps network, timeout, and HTTP 400/401/403/404/422/429/500 safely',
        () {
      expect(
        AuthErrorMapper.fromError(const SocketException('No route to host'))
            .type,
        equals(AuthErrorType.networkError),
      );
      expect(
        AuthErrorMapper.fromError(TimeoutException('timed out')).type,
        equals(AuthErrorType.timeout),
      );
      expect(
        AuthErrorMapper.fromError(
          const AuthException('Invalid login credentials', statusCode: '400'),
        ).type,
        equals(AuthErrorType.invalidCredentials),
      );
      expect(
        AuthErrorMapper.fromError(
          const AuthException('jwt expired', statusCode: '401'),
        ).type,
        equals(AuthErrorType.sessionExpired),
      );
      expect(
        AuthErrorMapper.fromError(
          const AuthException('Forbidden', statusCode: '403'),
        ).type,
        equals(AuthErrorType.unauthorizedRole),
      );
      expect(
        AuthErrorMapper.fromError(
          const AuthException('Not found', statusCode: '404'),
        ).statusCode,
        equals(404),
      );
      expect(
        AuthErrorMapper.fromError(
          const AuthException('Unprocessable entity', statusCode: '422'),
        ).type,
        equals(AuthErrorType.validationError),
      );
      expect(
        AuthErrorMapper.fromError(
          const AuthException('Too many requests', statusCode: '429'),
        ).type,
        equals(AuthErrorType.rateLimited),
      );
      final serverErr = AuthErrorMapper.fromError(
        const AuthException('postgres internal error', statusCode: '500'),
      );
      expect(serverErr.type, equals(AuthErrorType.serverError));
      expect(serverErr.message.toLowerCase(), isNot(contains('postgres')));

      // Critical persistent-session classification checks
      expect(
        AuthErrorMapper.isNetworkOrTimeout(
          AuthRetryableFetchException(message: 'Failed host lookup', statusCode: null),
        ),
        isTrue,
      );
      expect(
        AuthErrorMapper.isGenuineSessionInvalidation(
          AuthRetryableFetchException(message: 'Failed host lookup', statusCode: null),
        ),
        isFalse,
      );
      expect(
        AuthErrorMapper.isGenuineSessionInvalidation(
          const AuthApiException(
            'Invalid Refresh Token: Refresh Token Not Found',
            statusCode: '400',
            code: 'refresh_token_not_found',
          ),
        ),
        isTrue,
      );
    });
  });

  group('SecureStorageService Token Security', () {
    test('stores session via encrypted platform channel when persistToDisk=true and purges when false',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final channelLog = <MethodCall>[];
      final backing = <String, String>{};
      const channel = MethodChannel('com.sahaay.citizen/secure_storage');

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        channelLog.add(call);
        final args = call.arguments as Map<dynamic, dynamic>?;
        switch (call.method) {
          case 'write':
            backing[args!['key'] as String] = args['value'] as String;
            return null;
          case 'read':
            return backing[args!['key'] as String];
          case 'containsKey':
            return backing.containsKey(args!['key'] as String);
          case 'delete':
            backing.remove(args!['key'] as String);
            return null;
          case 'deleteAll':
            backing.clear();
            return null;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final storage = SecureStorageService(channel: channel);
      final supabaseStorage = SecureSupabaseLocalStorage(
        secureStorage: storage,
        persistSessionKey: 'sb-test-auth-token',
      );

      await supabaseStorage.persistSession('{"access_token":"jwt-abc"}');
      expect(await supabaseStorage.hasAccessToken(), isTrue);
      expect(
        await supabaseStorage.accessToken(),
        equals('{"access_token":"jwt-abc"}'),
      );
      expect(channelLog.any((c) => c.method == 'write'), isTrue);

      // Disabling remember-session purges persisted disk tokens immediately
      await storage.setPersistToDisk(false);
      expect(backing, isEmpty);
    });
  });

  group('Widget Integration: Auth Flows, Route Guards, Verification & Session Expiry',
      () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    });
    testWidgets('unauthenticated user is blocked from protected /home route',
        (WidgetTester tester) async {
      final repo = _MockAuthRepository();

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: repo,
          initialRoute: AppRoutes.home,
          initialAuthStatus: AuthStatus.unauthenticated,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Emergency Quick Actions'), findsNothing);
      expect(find.text('Welcome Back'), findsOneWidget);
    });

    testWidgets(
        'authenticated user cannot access /login and is routed to Citizen Home',
        (WidgetTester tester) async {
      final repo = _MockAuthRepository();
      const citizen = CitizenUser(
        id: 'cit-1',
        email: 'citizen@gmail.com',
        fullName: 'Suresh Sawant',
        phone: '9820011223',
        taluka: 'Chiplun',
        role: 'resident',
        emailConfirmed: true,
      );

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: repo,
          initialRoute: AppRoutes.login,
          initialAuthenticatedUser: citizen,
          initialAuthStatus: AuthStatus.authenticated,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome Back'), findsNothing);
      expect(find.text('Emergency Quick Actions'), findsOneWidget);
    });

    testWidgets(
        'registration with email confirmation shows EmailVerificationScreen and does NOT authenticate',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      String? registeredRole;
      final repo = _MockAuthRepository(
        onRegister: ({
          required fullName,
          required email,
          required phone,
          required password,
          required taluka,
          required role,
          required shopName,
        }) async {
          registeredRole = role;
          return RegistrationResult(
            email: email,
            isEmailConfirmationRequired: true,
          );
        },
      );

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: repo,
          initialRoute: AppRoutes.register,
          initialAuthStatus: AuthStatus.unauthenticated,
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Meera Patil');
      await tester.enterText(fields.at(1), 'meera.patil@gmail.com');
      await tester.enterText(fields.at(2), '9820011223');
      await tester.enterText(fields.at(3), 'StrongPass1');
      await tester.enterText(fields.at(4), 'StrongPass1');

      final checkbox = find.byType(Checkbox);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pump();

      final submitBtn = find.widgetWithText(PrimaryButton, 'Create Account');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(registeredRole, equals('resident'));
      expect(find.text('Verification Email Sent'), findsOneWidget);
      expect(find.textContaining('meera.patil@gmail.com'), findsWidgets);
      expect(find.text('Emergency Quick Actions'), findsNothing);
    });

    testWidgets('incorrect credentials and authority role rejections display clear error',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      var attempt = 0;
      final repo = _MockAuthRepository(
        onSignIn: (_, _, _) async {
          attempt++;
          if (attempt == 1) {
            throw const AppAuthException(
              type: AuthErrorType.invalidCredentials,
              message: 'Invalid email/mobile number or password.',
            );
          }
          throw const AppAuthException(
            type: AuthErrorType.unauthorizedRole,
            message:
                'Authority accounts are not permitted in the Citizen App. Please use the SAHAAY Authority App.',
            statusCode: 403,
          );
        },
      );

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: repo,
          initialRoute: AppRoutes.login,
          initialAuthStatus: AuthStatus.unauthenticated,
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'citizen@gmail.com');
      await tester.enterText(fields.at(1), 'wrongpass');

      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(
        find.text('Invalid email/mobile number or password.'),
        findsOneWidget,
      );

      // Second attempt simulates Authority officer trying Citizen App
      await tester.enterText(fields.at(0), 'ddmo@ratnagiri.gov.in');
      await tester.enterText(fields.at(1), 'password123');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Authority accounts are not permitted'),
        findsOneWidget,
      );
      expect(find.text('Emergency Quick Actions'), findsNothing);
    });

    testWidgets('expired session redirects authenticated user back to Login',
        (WidgetTester tester) async {
      final repo = _MockAuthRepository();
      const citizen = CitizenUser(
        id: 'cit-2',
        email: 'citizen2@gmail.com',
        fullName: 'Anil Joshi',
        phone: '9820099887',
        taluka: 'Khed',
        role: 'shopkeeper',
        emailConfirmed: true,
      );

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: repo,
          initialRoute: AppRoutes.splash,
          autoNavigateSplash: true,
          initialAuthenticatedUser: citizen,
          initialAuthStatus: AuthStatus.authenticated,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Emergency Quick Actions'), findsOneWidget);

      // Simulate session expiration event from AuthRepository stream
      repo.controller.add(
        const AuthSessionEvent(
          type: AuthSessionEventType.sessionExpired,
          message: 'Your session has expired. Please sign in again.',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome Back'), findsOneWidget);
      expect(
        find.text('Your session has expired. Please sign in again.'),
        findsOneWidget,
      );
    });

    test('offline network failure preserves persistent session and recovers when online',
        () async {
      const citizen = CitizenUser(
        id: 'cit-offline',
        email: 'offline@gmail.com',
        fullName: 'Vikram Sawant',
        phone: '9820012345',
        taluka: 'Chiplun',
        role: 'resident',
        emailConfirmed: true,
      );

      var online = false;
      final repo = _MockAuthRepository(
        onRestore: () async => const SessionRestoreResult.networkUnavailable(
          user: citizen,
          message: 'Unable to reach server.',
        ),
        onRefreshIfNeeded: () async {
          if (!online) {
            return const SessionRestoreResult.networkUnavailable(
              user: citizen,
              message: 'Still offline.',
            );
          }
          return const SessionRestoreResult.authenticated(citizen);
        },
      );

      final provider = AuthProvider(repository: repo);
      expect(provider.status, equals(AuthStatus.initializing));

      await provider.initializeSession();
      expect(provider.status, equals(AuthStatus.networkUnavailable));
      expect(provider.isAuthenticated, isTrue);
      expect(provider.isOfflineSession, isTrue);
      expect(provider.currentUser?.id, equals('cit-offline'));
      expect(repo.signedOut, isFalse);

      // Simulate connectivity returning on app resume
      online = true;
      await provider.refreshSessionIfNeeded();
      expect(provider.status, equals(AuthStatus.authenticated));
      expect(provider.isAuthenticated, isTrue);
      expect(provider.isOfflineSession, isFalse);

      provider.dispose();
    });

    test('revoked refresh token transitions to sessionExpired state', () async {
      final repo = _MockAuthRepository(
        onRestore: () async => const SessionRestoreResult.sessionExpired(
          failureMessage: 'Your session has expired. Please sign in again.',
        ),
      );

      final provider = AuthProvider(repository: repo);
      await provider.initializeSession();

      expect(provider.status, equals(AuthStatus.sessionExpired));
      expect(provider.isAuthenticated, isFalse);
      expect(provider.currentUser, isNull);
      expect(
        provider.errorMessage,
        equals('Your session has expired. Please sign in again.'),
      );

      provider.dispose();
    });
  });

  group('Startup Session Restoration & Latency Benchmarks', () {
    String buildJwt({required int expiresAtEpochSeconds}) {
      String encodeSegment(Map<String, dynamic> map) =>
          base64Url.encode(utf8.encode(jsonEncode(map))).replaceAll('=', '');
      final header = encodeSegment({'alg': 'HS256', 'typ': 'JWT'});
      final payload = encodeSegment({
        'sub': 'cit-boot-1',
        'exp': expiresAtEpochSeconds,
      });
      return '$header.$payload.sig';
    }

    String encodeSessionJson({required int expiresAtEpochSeconds}) {
      return jsonEncode({
        'access_token': buildJwt(expiresAtEpochSeconds: expiresAtEpochSeconds),
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': expiresAtEpochSeconds,
        'refresh_token': 'refresh-token-xyz',
        'user': {
          'id': 'cit-boot-1',
          'aud': 'authenticated',
          'role': 'authenticated',
          'email': 'citizen.boot@gmail.com',
          'created_at': '2026-12-01T10:00:00Z',
          'user_metadata': {
            'name': 'Rajiv Sawant',
            'phone': '9820011223',
            'taluka': 'Chiplun',
            'role': 'resident',
          },
          'app_metadata': <String, dynamic>{},
        },
      });
    }

    test('fresh launch with empty storage completes immediately without network calls', () async {
      var networkCalls = 0;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((_) async {
          networkCalls++;
          return http.Response('{}', 500);
        }),
      );
      addTearDown(client.dispose);

      final storage = SecureStorageService();
      final service = SupabaseAuthService(
        client: client,
        secureStorage: storage,
        persistSessionKey: 'sb-example-auth-token',
      );

      final sw = Stopwatch()..start();
      final result = await service.restoreAndValidateSession();
      sw.stop();

      expect(result.isAuthenticated, isFalse);
      expect(result.wasExpired, isFalse);
      expect(networkCalls, equals(0));
      expect(sw.elapsedMilliseconds, lessThan(200));
    });

    test('expired access token refreshes fast without blocking on profiles query', () async {
      var profileCalls = 0;
      final futureExpiry =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      final refreshedPayload = encodeSessionJson(expiresAtEpochSeconds: futureExpiry);

      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((request) async {
          if (request.url.path.contains('/token')) {
            return http.Response(refreshedPayload, 200);
          }
          if (request.url.path.contains('/rest/v1/profiles')) {
            profileCalls++;
            await Future<void>.delayed(const Duration(seconds: 2));
            return http.Response('null', 200);
          }
          return http.Response('{}', 200);
        }),
      );
      addTearDown(client.dispose);

      final storage = SecureStorageService();
      final expiredEpoch =
          DateTime.now().subtract(const Duration(days: 2)).millisecondsSinceEpoch ~/
              1000;
      await storage.write(
        'sb-example-auth-token',
        encodeSessionJson(expiresAtEpochSeconds: expiredEpoch),
      );

      final service = SupabaseAuthService(
        client: client,
        secureStorage: storage,
        persistSessionKey: 'sb-example-auth-token',
      );

      final sw = Stopwatch()..start();
      final result = await service.restoreAndValidateSession();
      sw.stop();

      // Must authenticate right after /token without waiting 2s for /rest/v1/profiles.
      expect(result.isAuthenticated, isTrue);
      expect(result.isNetworkUnavailable, isFalse);
      expect(result.user?.id, equals('cit-boot-1'));
      expect(sw.elapsedMilliseconds, lessThan(500));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(profileCalls, equals(1));
    });

    test('slow network bounds startup refresh via startupRefreshTimeout and preserves session offline', () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((request) async {
          await Future<void>.delayed(const Duration(seconds: 3));
          return http.Response('{}', 503);
        }),
      );
      addTearDown(client.dispose);

      final storage = SecureStorageService();
      final expiredEpoch =
          DateTime.now().subtract(const Duration(hours: 6)).millisecondsSinceEpoch ~/
              1000;
      await storage.write(
        'sb-example-auth-token',
        encodeSessionJson(expiresAtEpochSeconds: expiredEpoch),
      );

      final service = SupabaseAuthService(
        client: client,
        secureStorage: storage,
        persistSessionKey: 'sb-example-auth-token',
        startupRefreshTimeout: const Duration(milliseconds: 120),
      );

      final sw = Stopwatch()..start();
      final result = await service.restoreAndValidateSession();
      sw.stop();

      expect(result.isAuthenticated, isTrue);
      expect(result.isNetworkUnavailable, isTrue);
      expect(result.user?.id, equals('cit-boot-1'));
      expect(sw.elapsedMilliseconds, lessThan(500));
      // Encrypted refresh payload must NOT be erased on slow network.
      expect(await storage.read('sb-example-auth-token'), isNotNull);
    });

    test('revoked refresh token clears session and returns sessionExpired', () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'error': 'invalid_grant',
              'error_description': 'Invalid Refresh Token: Refresh Token Not Found',
            }),
            400,
          );
        }),
      );
      addTearDown(client.dispose);

      final storage = SecureStorageService();
      final expiredEpoch =
          DateTime.now().subtract(const Duration(days: 5)).millisecondsSinceEpoch ~/
              1000;
      await storage.write(
        'sb-example-auth-token',
        encodeSessionJson(expiresAtEpochSeconds: expiredEpoch),
      );

      final service = SupabaseAuthService(
        client: client,
        secureStorage: storage,
        persistSessionKey: 'sb-example-auth-token',
      );

      final result = await service.restoreAndValidateSession();

      expect(result.isAuthenticated, isFalse);
      expect(result.wasExpired, isTrue);
      expect(await storage.read('sb-example-auth-token'), isNull);
    });
  });
}
