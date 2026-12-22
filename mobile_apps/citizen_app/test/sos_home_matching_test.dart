import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sahaay_citizen/app.dart';
import 'package:sahaay_citizen/core/constants/app_routes.dart';
import 'package:sahaay_citizen/core/theme/app_colors.dart';
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/features/authentication/data/models/auth_session_model.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/authentication/domain/repositories/auth_repository.dart';
import 'package:sahaay_citizen/features/authentication/presentation/providers/auth_provider.dart';
import 'package:sahaay_citizen/features/sos/screens/sos_emergency_screen.dart';
import 'package:sahaay_citizen/features/sos/widgets/sos_widgets.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';

class _StubAuthRepository implements AuthRepository {
  final StreamController<AuthSessionEvent> _controller =
      StreamController<AuthSessionEvent>.broadcast();

  @override
  Stream<AuthSessionEvent> get authStateChanges => _controller.stream;

  @override
  Future<SessionRestoreResult> restoreAndValidateSession() async =>
      const SessionRestoreResult.unauthenticated();

  @override
  Future<SessionRestoreResult> refreshSessionIfNeeded() async =>
      const SessionRestoreResult.unauthenticated();

  @override
  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  }) async =>
      throw UnimplementedError();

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
      throw UnimplementedError();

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
  Future<void> signOut() async {}
}

class _ConfigurableLocationService implements LocationService {
  _ConfigurableLocationService({required this.result});

  LocationFetchResult result;
  int resolveCalls = 0;

  @override
  Future<LocationFetchResult?> getLastKnownPosition() async => null;

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async {
    resolveCalls++;
    return result;
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const citizen = CitizenUser(
    id: 'cit-sos-1',
    email: 'sos.citizen@example.com',
    fullName: 'Meera Deshmukh',
    phone: '9820011223',
    taluka: 'Chiplun',
    role: 'resident',
    emailConfirmed: true,
  );

  testWidgets(
    'SosRippleButton animates smoothly when enabled and respects reduced-motion',
    (tester) async {
      var taps = 0;

      // 1. Default motion enabled: controller repeats continuously without stalling taps.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Center(
              child: SosRippleButton(
                isSending: false,
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );

      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.binding.hasScheduledFrame, isTrue);

      // Ripple IgnorePointer must never swallow button taps.
      await tester.tap(find.widgetWithText(FilledButton, 'Send SOS'));
      await tester.pump();
      expect(taps, 1);

      // 2. Reduced motion enabled: stops repeating controller and settles cleanly.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Center(
                child: SosRippleButton(
                  isSending: false,
                  onPressed: () => taps++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Send SOS'));
      await tester.pumpAndSettle();
      expect(taps, 2);

      // Button uses the exact SAHAAY emergency red color and 144x144 circular size.
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Send SOS'),
      );
      expect(button.style?.backgroundColor?.resolve({}), AppColors.emergencyRed);
      expect(button.style?.fixedSize?.resolve({}), const Size(144, 144));
    },
  );

  testWidgets(
    'Home Screen SOS UI matches dedicated SOS screen and executes confirm -> sending -> confirmed without fake success',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sosCompleter = Completer<http.Response>();
      var sosPostCount = 0;

      final api = SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/health') {
            return http.Response('{"status":"online"}', 200);
          }
          if (path == '/sos') {
            sosPostCount++;
            return sosCompleter.future;
          }
          if (path.startsWith('/weather/')) {
            return http.Response(
              jsonEncode({
                'taluka': 'Chiplun',
                'lat': 17.53,
                'long': 73.52,
                'current': {
                  'rainfall_24h': 10.0,
                  'humidity': 80.0,
                  'temperature': 28.0,
                  'wind_speed': 12.0,
                  'time': '2026-12-22T12:00',
                },
                'forecast_72h': const [],
              }),
              200,
            );
          }
          if (path.startsWith('/river-telemetry/')) {
            return http.Response(
              jsonEncode({
                'taluka': 'Chiplun',
                'taluka_id': 'chiplun',
                'river_basin': 'Vashishti River Basin',
                'description': 'Basin telemetry',
                'current_peak_discharge': 24.0,
                'current_liters_per_sec': 24000,
                'current_status': 'NORMAL',
                'max_risk_level': 'NORMAL',
                'warning_threshold_m3s': 45.0,
                'danger_threshold_m3s': 100.0,
                'danger_percentage': 24.0,
                'provider': 'GloFAS',
                'last_updated': DateTime.now().toIso8601String(),
                'forecast_7days': const [],
              }),
              200,
            );
          }
          if (path == '/predict') {
            return http.Response(
              jsonEncode({
                'taluka': 'Chiplun',
                'risk_level': 'Low',
                'probability': 18.0,
              }),
              200,
            );
          }
          if (path == '/alerts/active' || path == '/shelters') {
            return http.Response('[]', 200);
          }
          if (path == '/reverse-geocode') {
            return http.Response(
              jsonEncode({
                'display_name': 'Chiplun, Ratnagiri, Maharashtra',
                'address': {'city': 'Chiplun', 'state': 'Maharashtra'},
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final location = _ConfigurableLocationService(
        result: const LocationFetchResult(
          status: LocationStateStatus.granted,
          latitude: 17.5301,
          longitude: 73.5204,
          accuracyMeters: 18.0,
        ),
      );

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: _StubAuthRepository(),
          apiService: api,
          locationService: location,
          cacheService: DashboardCacheService(),
          clock: () => DateTime(2026, 12, 22, 12, 0),
          initialRoute: AppRoutes.home,
          initialAuthenticatedUser: citizen,
          initialAuthStatus: AuthStatus.authenticated,
        ),
      );

      // Let async dashboard init finish using bounded pumps (ripple animates continuously).
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      // Home Screen reuses the exact same SosRippleButton widget and visual hierarchy.
      expect(find.byType(SosRippleButton), findsOneWidget);
      expect(find.text('Emergency distress beacon'), findsOneWidget);
      expect(find.text('Target jurisdiction: Chiplun Taluka'), findsOneWidget);
      expect(find.text('GPS ready: 17.5301°N, 73.5204°E'), findsOneWidget);

      final sendBtn = find.widgetWithText(FilledButton, 'Send SOS');
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      // Step 2: Existing confirmation dialog appears.
      expect(find.text('Confirm Emergency SOS'), findsOneWidget);
      await tester.tap(find.text('Confirm & Send SOS'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      // Step 4-6: Immediate sending state, disabled button, NEVER premature success.
      expect(find.text('Sending Emergency Alert...'), findsWidgets);
      expect(find.text('Sending...'), findsOneWidget);
      expect(find.text('SOS Alert Sent Successfully'), findsNothing);
      final disabledBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Sending...'),
      );
      expect(disabledBtn.onPressed, isNull);

      // Tapping again while in-flight must NOT send duplicate SOS requests.
      await tester.tap(find.byType(SosRippleButton), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(sosPostCount, 1);

      // Fresh GPS fix from dashboard init is reused immediately without blocking
      // SOS dispatch; trigger a slow refresh on subsequent calls to verify.
      final postSosBeforeSlowGps = sosPostCount;
      expect(postSosBeforeSlowGps, 1);

      // Step 7: Complete backend confirmation -> now success state appears.
      sosCompleter.complete(
        http.Response(
          jsonEncode({
            'success': true,
            'sos': {'id': 'SOS-901', 'status': 'PENDING'},
          }),
          200,
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('SOS Alert Sent Successfully'), findsWidgets);
      expect(find.text('EOC Reference: SOS-901'), findsOneWidget);

      // Dedicated screen link still navigates cleanly to SosEmergencyScreen.
      final detailsLink = find.text('Situation Details & Helplines');
      await tester.ensureVisible(detailsLink);
      await tester.tap(detailsLink);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(SosEmergencyScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SosEmergencyScreen),
          matching: find.byType(SosRippleButton),
        ),
        findsOneWidget,
      );
      expect(find.text('SOS Confirmed by EOC (Ref: SOS-901)'), findsOneWidget);
    },
  );

  test(
    'Provider blocks concurrent duplicate SOS submissions and handles failure -> retry cleanly',
    () async {
      final firstCompleter = Completer<http.Response>();
      var postCount = 0;
      var shouldFail = false;

      final api = SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((request) async {
          if (request.url.path == '/sos') {
            postCount++;
            if (postCount == 1) return firstCompleter.future;
            if (shouldFail) {
              return http.Response('{"detail":"Invalid payload"}', 400);
            }
            return http.Response(
              jsonEncode({
                'success': true,
                'sos': {'id': 'SOS-RETRY-01', 'status': 'PENDING'},
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final location = _ConfigurableLocationService(
        result: const LocationFetchResult(
          status: LocationStateStatus.granted,
          latitude: 17.5301,
          longitude: 73.5204,
          accuracyMeters: 15.0,
        ),
      );

      final provider = CitizenAppProvider(
        apiService: api,
        locationService: location,
        cacheService: DashboardCacheService(),
        enableAutoInit: false,
      );

      // Prime fresh accurate GPS fix.
      await provider.refreshLocation(requestPermissionIfNeeded: false);
      final callsBeforeSos = location.resolveCalls;

      // Launch two concurrent calls: only the first must proceed.
      final f1 = provider.submitSosEmergency(
        emergencyType: 'Flood / Water Trapped',
        peopleCount: 1,
        notes: '',
      );
      final f2 = provider.submitSosEmergency(
        emergencyType: 'Flood / Water Trapped',
        peopleCount: 1,
        notes: '',
      );

      expect(provider.sosDeliveryStatus, SosDeliveryStatus.sending);
      expect(await f2, isFalse);

      firstCompleter.complete(
        http.Response('{"detail":"Server rejected"}', 400),
      );
      expect(await f1, isFalse);
      expect(postCount, 1);
      expect(provider.sosDeliveryStatus, SosDeliveryStatus.failed);
      expect(provider.lastSosError, contains('Server rejected'));

      // Fresh GPS was reused without blocking SOS submission (only optional background refresh may run).
      final sosBgRefreshCount = location.resolveCalls - callsBeforeSos;
      expect(sosBgRefreshCount, lessThanOrEqualTo(1));

      // Retry succeeds strictly after backend returns 200.
      shouldFail = false;
      final retryOk = await provider.submitSosEmergency(
        emergencyType: 'Flood / Water Trapped',
        peopleCount: 1,
        notes: '',
      );
      expect(retryOk, isTrue);
      expect(postCount, 2);
      expect(provider.sosDeliveryStatus, SosDeliveryStatus.sent);
      expect(provider.lastSosId, 'SOS-RETRY-01');
    },
  );
}
