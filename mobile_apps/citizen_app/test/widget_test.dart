import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sahaay_citizen/app.dart';
import 'package:sahaay_citizen/core/config/app_config.dart';
import 'package:sahaay_citizen/core/constants/app_constants.dart';
import 'package:sahaay_citizen/core/constants/app_routes.dart';
import 'package:sahaay_citizen/core/theme/app_colors.dart';
import 'package:sahaay_citizen/features/authentication/data/models/auth_session_model.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/authentication/domain/repositories/auth_repository.dart';
import 'package:sahaay_citizen/features/authentication/presentation/screens/splash_screen.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({
    this.restoreResult = const SessionRestoreResult.unauthenticated(),
  });

  final SessionRestoreResult restoreResult;
  final StreamController<AuthSessionEvent> _controller =
      StreamController<AuthSessionEvent>.broadcast();

  bool signOutCalled = false;
  int restoreCallCount = 0;

  static const CitizenUser sampleCitizen = CitizenUser(
    id: 'cit-101',
    email: 'ramesh.kadam@gmail.com',
    fullName: 'Ramesh Kadam',
    phone: '9820011223',
    taluka: 'Chiplun',
    role: 'resident',
    emailConfirmed: true,
  );

  @override
  Stream<AuthSessionEvent> get authStateChanges => _controller.stream;

  @override
  Future<SessionRestoreResult> restoreAndValidateSession() async {
    restoreCallCount++;
    return restoreResult;
  }

  @override
  Future<SessionRestoreResult> refreshSessionIfNeeded() async => restoreResult;

  @override
  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  }) async {
    return const SignInResult(user: sampleCitizen);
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
      CitizenUser(
        id: sampleCitizen.id,
        email: sampleCitizen.email,
        fullName: fullName,
        phone: phone,
        taluka: taluka,
        role: sampleCitizen.role,
        shopName: shopName ?? sampleCitizen.shopName,
        emailConfirmed: sampleCitizen.emailConfirmed,
      );

  @override
  Future<void> resendVerificationEmail({required String email}) async {}

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {}

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    _controller.add(const AuthSessionEvent(type: AuthSessionEventType.signedOut));
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
  });

  testWidgets('Citizen App phone layout, branding, login, and logout smoke test',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _FakeAuthRepository();

    await tester.pumpWidget(
      SahaayCitizenApp(
        authRepository: repo,
        initialRoute: AppRoutes.splash,
        autoNavigateSplash: true,
      ),
    );

    // Frame 1 shows only the centered logo on solid SAHAAY background
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(Text), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    // Enter valid credentials and sign in
    await tester.enterText(
      find.byType(TextFormField).first,
      'ramesh.kadam@gmail.com',
    );
    await tester.enterText(find.byType(TextFormField).last, 'SecurePass1');

    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('River Level Trend'), findsOneWidget);
    expect(find.text('Emergency Quick Actions'), findsOneWidget);

    await tester.tap(find.text('Safe Zones'));
    await tester.pumpAndSettle();
    expect(find.text('Nearby Safe Zones'), findsOneWidget);

    await tester.tap(find.text('Map').last);
    await tester.pumpAndSettle();
    expect(find.text('Monitored Talukas & River Basins'), findsOneWidget);

    await tester.tap(find.text('Report').last);
    await tester.pumpAndSettle();
    expect(find.text('New Incident Report'), findsOneWidget);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    expect(find.text('My Profile'), findsOneWidget);
    expect(find.text('Ramesh Kadam'), findsOneWidget);
    expect(find.text('"${AppConstants.appTagline}"'), findsOneWidget);

    // Sign out clears session and returns cleanly to LoginScreen
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    expect(repo.signOutCalled, isTrue);
    expect(find.text('Welcome Back'), findsOneWidget);
  });

  testWidgets(
      'Minimal splash shows only centered logo on SAHAAY background across screen sizes',
      (WidgetTester tester) async {
    for (final screenSize in const [
      Size(320, 568),
      Size(390, 844),
      Size(768, 1024),
    ]) {
      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: _FakeAuthRepository(),
          initialRoute: AppRoutes.splash,
          autoNavigateSplash: false,
        ),
      );
      await tester.pump();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, equals(AppColors.background));
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(Text), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(Card), findsNothing);

      final imageCenter = tester.getCenter(find.byType(Image));
      expect(imageCenter.dx, closeTo(screenSize.width / 2, 0.5));
      expect(imageCenter.dy, closeTo(screenSize.height / 2, 0.5));
    }
    tester.view.resetPhysicalSize();
  });

  testWidgets('Splash fast-routes returning authenticated user directly to Dashboard', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      SahaayCitizenApp(
        authRepository: _FakeAuthRepository(
          restoreResult: const SessionRestoreResult.authenticated(
            _FakeAuthRepository.sampleCitizen,
          ),
        ),
        enableDashboardAutoInit: false,
        initialRoute: AppRoutes.splash,
        autoNavigateSplash: true,
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Emergency Quick Actions'), findsOneWidget);
    expect(find.text('Welcome Back'), findsNothing);
  });

  testWidgets('Splash fast-routes offline returning user directly to Dashboard without login prompt', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      SahaayCitizenApp(
        authRepository: _FakeAuthRepository(
          restoreResult: const SessionRestoreResult.networkUnavailable(
            user: _FakeAuthRepository.sampleCitizen,
            message: 'Offline',
          ),
        ),
        enableDashboardAutoInit: false,
        initialRoute: AppRoutes.splash,
        autoNavigateSplash: true,
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Emergency Quick Actions'), findsOneWidget);
    expect(find.text('Welcome Back'), findsNothing);
  });

  testWidgets('Register screen renders cleanly on compact phones', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      SahaayCitizenApp(
        authRepository: _FakeAuthRepository(),
        enableDashboardAutoInit: false,
        initialRoute: AppRoutes.splash,
        autoNavigateSplash: true,
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsOneWidget);

    await tester.ensureVisible(find.text('Register'));
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    expect(find.text('Create Account'), findsWidgets);
    expect(find.text('Join SAHAAY for safer communities'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('All Citizen feature screens, filters, dialogs, and buttons render without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      SahaayCitizenApp(
        authRepository: _FakeAuthRepository(),
        enableDashboardAutoInit: false,
        initialRoute: AppRoutes.home,
        initialAuthenticatedUser: _FakeAuthRepository.sampleCitizen,
      ),
    );
    await tester.pumpAndSettle();

    // Dashboard River Level Trend, Quick Actions, and Safety Tips
    expect(find.text('River Level Trend'), findsOneWidget);
    expect(find.text('Emergency Quick Actions'), findsOneWidget);
    expect(find.text('Stay Safe, Stay Prepared'), findsOneWidget);

    // Notifications bell -> Disaster Alerts screen
    await tester.tap(find.byIcon(Icons.notifications_none_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Disaster Alerts'), findsOneWidget);
    expect(find.text('No active alerts in your area'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    // SOS quick action & confirmation dialog
    final detailsLink = find.text('Situation Details & Helplines');
    await tester.ensureVisible(detailsLink);
    await tester.tap(detailsLink);
    await tester.pumpAndSettle();
    expect(find.text('Emergency SOS'), findsOneWidget);
    final sosButton = find.widgetWithText(FilledButton, 'Send SOS').last;
    await tester.ensureVisible(sosButton);
    await tester.tap(sosButton);
    await tester.pumpAndSettle();
    expect(find.text('Confirm Emergency SOS'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    // Safe Zones tab & search empty state
    await tester.tap(find.text('Safe Zones'));
    await tester.pumpAndSettle();
    expect(find.text('Chiplun Evacuation Shelters'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'NonexistentZone');
    await tester.pumpAndSettle();
    expect(find.text('No safe zones match "NonexistentZone"'), findsOneWidget);

    // Report tab
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    expect(find.text('New Incident Report'), findsOneWidget);

    // Disaster Map tab
    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(find.text('Monitored Talukas & River Basins'), findsOneWidget);
  });

  testWidgets(
      'App defaults to live Render backend and launches directly to Home without SplashScreen',
      (WidgetTester tester) async {
    expect(
      AppConfig.apiBaseUrl,
      equals('https://sahaay-backend-eofb.onrender.com'),
    );

    final repo = _FakeAuthRepository(
      restoreResult: const SessionRestoreResult.authenticated(
        _FakeAuthRepository.sampleCitizen,
      ),
    );

    await tester.pumpWidget(
      SahaayCitizenApp(
        authRepository: repo,
        enableDashboardAutoInit: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('River Level Trend'), findsOneWidget);
    expect(find.text('Ramesh Kadam'), findsOneWidget);
  });
}
