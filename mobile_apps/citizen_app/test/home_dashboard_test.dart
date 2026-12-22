import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sahaay_citizen/app.dart';
import 'package:sahaay_citizen/core/constants/app_constants.dart';
import 'package:sahaay_citizen/core/constants/app_routes.dart';
import 'package:sahaay_citizen/core/utils/geo_utils.dart';
import 'package:sahaay_citizen/core/utils/greeting_utils.dart';
import 'package:sahaay_citizen/features/authentication/data/models/auth_session_model.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/authentication/domain/repositories/auth_repository.dart';
import 'package:sahaay_citizen/features/authentication/presentation/providers/auth_provider.dart';
import 'package:sahaay_citizen/features/dashboard/widgets/active_alerts_section.dart';
import 'package:sahaay_citizen/features/dashboard/widgets/safety_tips_section.dart';
import 'package:sahaay_citizen/features/dashboard/widgets/weather_flood_section.dart';
import 'package:sahaay_citizen/models/flood_risk_model.dart';
import 'package:sahaay_citizen/models/safety_tip_model.dart';
import 'package:sahaay_citizen/models/weather_model.dart';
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

class _FakeLocationService implements LocationService {
  _FakeLocationService(this.result);

  LocationFetchResult result;
  int callCount = 0;

  @override
  Future<LocationFetchResult?> getLastKnownPosition() async => null;

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async {
    callCount++;
    return result;
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

SahaayApiService _buildMockApiService({
  bool failWeather = false,
  bool failFlood = false,
  bool failAlerts = false,
  String riverStatus = 'WARNING',
  String mlRiskLevel = 'Medium',
  List<Map<String, dynamic>>? activeAlerts,
}) {
  final mockClient = MockClient((request) async {
    final path = request.url.path;

    if (path.startsWith('/weather/')) {
      if (failWeather) {
        return http.Response('{"detail":"Weather error"}', 502);
      }
      final taluka = Uri.decodeComponent(path.replaceFirst('/weather/', ''));
      return http.Response(
        jsonEncode({
          'taluka': taluka,
          'lat': 16.99,
          'long': 73.30,
          'current': {
            'rainfall_24h': 42.5,
            'humidity': 88.0,
            'temperature': 27.4,
            'wind_speed': 19.0,
            'time': '2026-12-10T10:00',
          },
          'forecast_72h': const [],
        }),
        200,
      );
    }

    if (path.startsWith('/river-telemetry/')) {
      if (failFlood) {
        return http.Response('{"detail":"River unavailable"}', 503);
      }
      final taluka =
          Uri.decodeComponent(path.replaceFirst('/river-telemetry/', ''));
      return http.Response(
        jsonEncode({
          'taluka': taluka,
          'taluka_id': taluka.toLowerCase(),
          'river_basin': taluka.toLowerCase() == 'ratnagiri'
              ? 'Bhatye / Kajali Basin'
              : 'Vashishti River Basin',
          'description': 'Basin telemetry',
          'current_peak_discharge': riverStatus == 'DANGER' ? 128.4 : 62.5,
          'current_liters_per_sec': 62500,
          'current_status': riverStatus,
          'max_risk_level': riverStatus,
          'warning_threshold_m3s': 40.0,
          'danger_threshold_m3s': 95.0,
          'danger_percentage': 65.8,
          'provider': 'Copernicus GloFAS / ECMWF via Open-Meteo',
          'last_updated': DateTime.now().toIso8601String(),
          'forecast_7days': [
            {
              'date': '2026-12-10',
              'discharge_max_m3s': riverStatus == 'DANGER' ? 128.4 : 62.5,
              'discharge_mean_m3s': 55.0,
              'status': riverStatus,
              'is_peak': true,
            },
            {
              'date': '2026-12-11',
              'discharge_max_m3s': 58.2,
              'discharge_mean_m3s': 50.0,
              'status': 'WARNING',
              'is_peak': false,
            },
          ],
        }),
        200,
      );
    }

    if (path == '/predict') {
      if (failFlood) {
        return http.Response('{"detail":"Model unavailable"}', 503);
      }
      return http.Response(
        jsonEncode({
          'taluka': 'Ratnagiri',
          'risk_level': mlRiskLevel,
          'probability': mlRiskLevel == 'High' ? 84.0 : 52.0,
        }),
        200,
      );
    }

    if (path == '/alerts/active') {
      if (failAlerts) {
        return http.Response('{"detail":"Alerts unavailable"}', 500);
      }
      return http.Response(jsonEncode(activeAlerts ?? const []), 200);
    }

    if (path == '/reverse-geocode') {
      return http.Response(
        jsonEncode({
          'display_name': 'Ratnagiri, Ratnagiri District, Maharashtra, India',
          'address': {
            'city': 'Ratnagiri',
            'state_district': 'Ratnagiri',
            'state': 'Maharashtra',
          },
        }),
        200,
      );
    }

    if (path == '/all-talukas') {
      return http.Response(
        jsonEncode({
          'talukas': {
            'Ratnagiri': {
              'weather': {
                'taluka': 'Ratnagiri',
                'lat': 16.99,
                'long': 73.30,
                'current': {
                  'rainfall_24h': 42.5,
                  'humidity': 88.0,
                  'temperature': 27.4,
                  'wind_speed': 19.0,
                  'time': '2026-12-10T10:00',
                },
              },
              'risk': {
                'taluka': 'Ratnagiri',
                'risk_level': 'Medium',
                'probability': 52.0,
              },
            },
          },
        }),
        200,
      );
    }

    if (path == '/shelters') {
      return http.Response(jsonEncode(const []), 200);
    }

    if (path == '/sos') {
      return http.Response(
        jsonEncode({
          'success': true,
          'sos': {'id': 'SOS-001', 'status': 'PENDING'},
        }),
        200,
      );
    }

    return http.Response('{}', 404);
  });

  return SahaayApiService(client: mockClient, baseUrl: 'https://test.sahaay.local');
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

  group('Time-based Greeting & Geo Mapping Unit Checks', () {
    test('greetingForTime covers all 4 local time ranges accurately', () {
      expect(greetingForTime(DateTime(2026, 12, 10, 5, 0)), 'Good Morning');
      expect(greetingForTime(DateTime(2026, 12, 10, 11, 59)), 'Good Morning');
      expect(greetingForTime(DateTime(2026, 12, 10, 12, 0)), 'Good Afternoon');
      expect(greetingForTime(DateTime(2026, 12, 10, 16, 59)), 'Good Afternoon');
      expect(greetingForTime(DateTime(2026, 12, 10, 17, 0)), 'Good Evening');
      expect(greetingForTime(DateTime(2026, 12, 10, 20, 59)), 'Good Evening');
      expect(greetingForTime(DateTime(2026, 12, 10, 21, 0)), 'Good Night');
      expect(greetingForTime(DateTime(2026, 12, 10, 4, 59)), 'Good Night');
    });

    test('GeoUtils town mapping & Haversine match website townMap.js', () {
      expect(GeoUtils.lookupTalukaByTown('Dhamandevi, Maharashtra'), 'Khed');
      expect(GeoUtils.lookupTalukaByTown('Parshuram Hill'), 'Chiplun');
      expect(
        GeoUtils.findNearestTaluka(16.99, 73.30).taluka.name,
        'Ratnagiri',
      );
    });

    test('CombinedFloodRisk maps backend states without frontend invention', () {
      expect(
        CombinedFloodRisk(
          riverTelemetry: RiverTelemetry(
            taluka: 'Chiplun',
            riverBasin: 'Vashishti River Basin',
            description: '',
            currentPeakDischargeM3s: 130,
            currentLitersPerSec: 130000,
            currentStatus: 'DANGER',
            maxRiskLevel: 'DANGER',
            warningThresholdM3s: 50,
            dangerThresholdM3s: 120,
            dangerPercentage: 100,
            provider: 'GloFAS',
            lastUpdated: DateTime.now(),
          ),
          fetchedAt: DateTime.now(),
        ).resolvedRiskLevel,
        FloodRiskLevel.critical,
      );
    });
  });

  group('SAHAAY Citizen Home Dashboard Integration Tests', () {
    const citizen = CitizenUser(
      id: 'cit-rajiv',
      email: 'rajiv@example.com',
      fullName: 'Rajiv Sawant',
      phone: '9820012345',
      taluka: 'Chiplun',
      role: 'resident',
      emailConfirmed: true,
    );

    testWidgets(
      'Renders dynamic greeting, authenticated name, reverse-geocoded location, weather, flood risk, active alerts, quick actions, and safety tips',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final fakeLocation = _FakeLocationService(
          const LocationFetchResult(
            status: LocationStateStatus.granted,
            latitude: 16.9902,
            longitude: 73.3120,
          ),
        );

        final apiService = _buildMockApiService(
          riverStatus: 'WARNING',
          mlRiskLevel: 'Medium',
          activeAlerts: [
            {
              'id': 'ALT-201',
              'taluka': 'Ratnagiri',
              'title': 'Heavy Rainfall & Estuary Tide Alert',
              'severity': 'CRITICAL',
              'message':
                  'High tide coinciding with heavy rainfall along Bhatye estuary.',
              'created_at': DateTime.now().toIso8601String(),
              'shelter_destination': 'Ratnagiri Municipal Indoor Stadium',
              'helpline': '02352-222233',
            },
          ],
        );

        await tester.pumpWidget(
          SahaayCitizenApp(
            authRepository: _StubAuthRepository(),
            apiService: apiService,
            locationService: fakeLocation,
            cacheService: DashboardCacheService(),
            clock: () => DateTime(2026, 12, 10, 9, 30),
            initialRoute: AppRoutes.home,
            initialAuthenticatedUser: citizen,
            initialAuthStatus: AuthStatus.authenticated,
          ),
        );
        await tester.pumpAndSettle();

        // 1 & 2. Time-based greeting & authenticated user name
        expect(find.text('Good Morning,'), findsOneWidget);
        expect(find.text('Rajiv Sawant'), findsOneWidget);

        // 3. Notification badge for 1 unread alert
        expect(find.text('1'), findsOneWidget);

        // 4 & 5. Reverse-geocoded location + permission requested only once
        expect(find.text('Ratnagiri, Maharashtra'), findsOneWidget);
        expect(fakeLocation.callCount, equals(1));

        // 6 & 7. Weather from backend (temp, condition, humidity, rainfall, wind)
        expect(find.text('27.4°C'), findsOneWidget);
        expect(find.text('Moderate Rain'), findsOneWidget);
        expect(find.text('88%'), findsOneWidget);
        expect(find.text('42.5 mm'), findsOneWidget);
        expect(find.text('19 km/h'), findsOneWidget);

        // 8. Flood risk & river trend from backend
        expect(find.text('MODERATE RISK'), findsOneWidget);
        expect(find.text('Bhatye / Kajali Basin'), findsOneWidget);
        expect(find.text('62.5 m³/s'), findsOneWidget);
        expect(find.text('River Level Trend'), findsOneWidget);

        // 9. Active Alert card + View Details modal
        expect(
          find.text('Heavy Rainfall & Estuary Tide Alert'),
          findsOneWidget,
        );
        final viewDetails = find.text('View Details');
        await tester.ensureVisible(viewDetails);
        await tester.tap(viewDetails);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Ratnagiri Municipal Indoor Stadium'),
          findsOneWidget,
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // 10. Safety tips ("Stay Safe, Stay Prepared", What to Do / What Not to Do)
        final safetyHeader = find.text('Stay Safe, Stay Prepared');
        await tester.ensureVisible(safetyHeader);
        expect(safetyHeader, findsOneWidget);
        expect(
          find.textContaining('elevated relief centers'),
          findsOneWidget,
        );
        await tester.tap(find.text('What Not to Do'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Do not walk, swim, or drive'),
          findsOneWidget,
        );

        // View All opens SafetyTipsScreen
        await tester.tap(find.text('View All').last);
        await tester.pumpAndSettle();
        expect(find.text('What to Do'), findsOneWidget);
        expect(find.text('What Not to Do'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();

        // 11. Quick Actions -> Emergency Contacts shows clean description & full modal
        final contactsTile = find.text('Emergency\nContacts');
        await tester.ensureVisible(contactsTile);
        await tester.tap(contactsTile);
        await tester.pumpAndSettle();
        expect(find.text('112'), findsOneWidget);
        expect(find.text('02352-222233'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded).last);
        await tester.pumpAndSettle();

        // 12. Bottom Navigation bar has all 5 required tabs
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Map'), findsOneWidget);
        expect(find.text('Report'), findsOneWidget);
        expect(find.text('Safe Zones'), findsOneWidget);
        expect(find.text('Profile'), findsOneWidget);
      },
    );

    testWidgets(
      'Shows empty alerts state, unavailable flood state on API failure, and handles denied location permission',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final deniedLocation = _FakeLocationService(
          const LocationFetchResult(
            status: LocationStateStatus.denied,
            errorMessage:
                'Location permission denied. Select your taluka manually or retry.',
          ),
        );

        final apiService = _buildMockApiService(
          failFlood: true,
          activeAlerts: const [],
        );

        await tester.pumpWidget(
          SahaayCitizenApp(
            authRepository: _StubAuthRepository(),
            apiService: apiService,
            locationService: deniedLocation,
            cacheService: DashboardCacheService(),
            clock: () => DateTime(2026, 12, 10, 22, 15),
            initialRoute: AppRoutes.home,
            initialAuthenticatedUser: citizen,
            initialAuthStatus: AuthStatus.authenticated,
          ),
        );
        await tester.pumpAndSettle();

        // Night greeting
        expect(find.text('Good Night,'), findsOneWidget);

        // Permission denied state offers Retry GPS & Select Taluka without blocking dashboard
        expect(find.text('Retry GPS'), findsOneWidget);
        expect(find.text('Select Taluka'), findsOneWidget);

        // Flood unavailable state when backend fails (never invented!)
        expect(find.text('Flood risk unavailable'), findsOneWidget);

        // Weather still loads independently!
        expect(find.text('27.4°C'), findsOneWidget);

        // Empty alerts state (no dummy alerts!)
        expect(find.text('No active alerts in your area'), findsOneWidget);
      },
    );

    testWidgets(
      'Jurisdiction-aware helplines adapt to Chiplun vs outside Ratnagiri and handle timeouts cleanly',
      (WidgetTester tester) async {
        // 1. Verify Chiplun jurisdiction helpline mapping
        final chiplunContacts = AppConstants.helplinesForJurisdiction(
          taluka: 'Chiplun',
          isRatnagiriDistrict: true,
        );
        expect(chiplunContacts.containsKey('Chiplun Flood Cell'), isTrue);
        expect(chiplunContacts['Chiplun Flood Cell'], equals('02355-252028'));
        expect(
          AppConstants.sosSubtitleForLocation(
            locationLabel: 'Chiplun, Maharashtra',
            taluka: 'Chiplun',
            isRatnagiriDistrict: true,
          ),
          contains('Chiplun Flood Cell'),
        );

        // 2. Verify outside-district coordinates fall back to general emergency contacts
        final outsideContacts = AppConstants.helplinesForJurisdiction(
          taluka: 'Chiplun',
          isRatnagiriDistrict: false,
        );
        expect(outsideContacts.containsKey('Ratnagiri District EOC'), isFalse);
        expect(outsideContacts.containsKey('Chiplun Flood Cell'), isFalse);
        expect(outsideContacts['National Emergency (Police)'], equals('112'));

        // 3. Verify outside-district reverse geocode + API timeout UI states
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final timeoutClient = MockClient((request) async {
          if (request.url.path == '/reverse-geocode') {
            return http.Response(
              jsonEncode({
                'display_name': 'Shivajinagar, Pune, Maharashtra, India',
                'address': {
                  'city': 'Pune',
                  'state_district': 'Pune',
                  'state': 'Maharashtra',
                },
              }),
              200,
            );
          }
          throw TimeoutException('Simulated timeout');
        });

        await tester.pumpWidget(
          SahaayCitizenApp(
            authRepository: _StubAuthRepository(),
            apiService: SahaayApiService(
              client: timeoutClient,
              baseUrl: 'https://test.sahaay.local',
            ),
            locationService: _FakeLocationService(
              const LocationFetchResult(
                status: LocationStateStatus.granted,
                latitude: 18.5204,
                longitude: 73.8567,
              ),
            ),
            cacheService: DashboardCacheService(),
            clock: () => DateTime(2026, 12, 10, 14, 0),
            initialRoute: AppRoutes.home,
            initialAuthenticatedUser: citizen,
            initialAuthStatus: AuthStatus.authenticated,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pune, Maharashtra'), findsOneWidget);
        expect(find.text('Weather unavailable • Request timed out'), findsOneWidget);
        expect(find.text('Flood risk unavailable • Request timed out'), findsOneWidget);
        expect(find.text('Unable to load alerts'), findsOneWidget);
        expect(find.text('No active alerts in your area'), findsNothing);
        expect(find.text('Server URL'), findsOneWidget);

        // Verify outside-district Emergency Contacts modal drops Ratnagiri EOC
        final contactsBtn = find.text('Emergency\nContacts');
        await tester.ensureVisible(contactsBtn);
        await tester.tap(contactsBtn);
        await tester.pumpAndSettle();
        expect(
          find.text('24x7 National & State Emergency Helplines'),
          findsOneWidget,
        );
        expect(find.text('Ratnagiri District EOC'), findsNothing);
        expect(find.text('112'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded).last);
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Dashboard renders cleanly across compact phone and tablet sizes',
      (WidgetTester tester) async {
        for (final size in const [
          Size(320, 568),
          Size(412, 915),
          Size(768, 1024),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            SahaayCitizenApp(
              authRepository: _StubAuthRepository(),
              apiService: _buildMockApiService(),
              locationService: _FakeLocationService(
                const LocationFetchResult(
                  status: LocationStateStatus.granted,
                  latitude: 17.53,
                  longitude: 73.52,
                ),
              ),
              cacheService: DashboardCacheService(),
              clock: () => DateTime(2026, 12, 10, 14, 0),
              initialRoute: AppRoutes.home,
              initialAuthenticatedUser: citizen,
              initialAuthStatus: AuthStatus.authenticated,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Good Afternoon,'), findsOneWidget);
          expect(find.text('Rajiv Sawant'), findsOneWidget);
        }
        tester.view.resetPhysicalSize();
      },
    );

    testWidgets(
      'SafetyTipsSection prevents text overlap across sequential & rapid tab switches and wraps long tips without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const longDoTip = SafetyTipItem(
          id: 'do-long',
          category: SafetyDisasterCategory.flood,
          isDo: true,
          text:
              'DO_TIP_MARKER: Move your family, elderly relatives, pets, essential documents, and emergency medical supplies to the nearest elevated relief shelter before floodwaters rise above road level.',
        );
        const secondDoTip = SafetyTipItem(
          id: 'do-2',
          category: SafetyDisasterCategory.flood,
          isDo: true,
          text: 'Switch off main electrical circuit breaker and gas valve.',
        );
        const longDontTip = SafetyTipItem(
          id: 'dont-long',
          category: SafetyDisasterCategory.flood,
          isDo: false,
          text:
              'DONT_TIP_MARKER: Never walk, wade, swim, or drive any vehicle across submerged bridges, culverts, or fast-moving floodwaters even if the road appears shallow.',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SafetyTipsSection(
                  selectedCategory: SafetyDisasterCategory.flood,
                  doTips: const [longDoTip, secondDoTip],
                  dontTips: const [longDontTip],
                  onSelectCategory: (_) {},
                  onViewAll: () {},
                ),
              ),
            ),
          ),
        );

        expect(find.textContaining('DO_TIP_MARKER'), findsOneWidget);
        expect(find.textContaining('DONT_TIP_MARKER'), findsNothing);

        // Switch What to Do -> What Not to Do and verify frame-by-frame no overlap
        await tester.tap(find.text('What Not to Do'));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 25));
          final hasDo = find.textContaining('DO_TIP_MARKER').evaluate().isNotEmpty;
          final hasDont =
              find.textContaining('DONT_TIP_MARKER').evaluate().isNotEmpty;
          expect(
            hasDo && hasDont,
            isFalse,
            reason: 'Old and new safety tips overlapped at frame $i',
          );
        }
        await tester.pumpAndSettle();
        expect(find.textContaining('DONT_TIP_MARKER'), findsOneWidget);
        expect(find.textContaining('DO_TIP_MARKER'), findsNothing);

        // Switch back What Not to Do -> What to Do
        await tester.tap(find.text('What to Do'));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 25));
          final hasDo = find.textContaining('DO_TIP_MARKER').evaluate().isNotEmpty;
          final hasDont =
              find.textContaining('DONT_TIP_MARKER').evaluate().isNotEmpty;
          expect(hasDo && hasDont, isFalse);
        }
        await tester.pumpAndSettle();
        expect(find.textContaining('DO_TIP_MARKER'), findsOneWidget);

        // Rapid switching multiple times
        for (var i = 0; i < 6; i++) {
          await tester.tap(
            find.text(i.isEven ? 'What Not to Do' : 'What to Do'),
          );
          await tester.pump(const Duration(milliseconds: 30));
          final hasDo = find.textContaining('DO_TIP_MARKER').evaluate().isNotEmpty;
          final hasDont =
              find.textContaining('DONT_TIP_MARKER').evaluate().isNotEmpty;
          expect(hasDo && hasDont, isFalse);
        }
        await tester.pumpAndSettle();
        // Last tap (i = 5, odd) was 'What to Do'
        expect(find.textContaining('DO_TIP_MARKER'), findsOneWidget);
        expect(find.textContaining('DONT_TIP_MARKER'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'WeatherAndFloodSection distinguishes Live, Cached, and Stale data without fabricating missing timestamps',
      (WidgetTester tester) async {
        final fixedNow = DateTime(2026, 12, 11, 12, 0);

        // 1. Live recent reading
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WeatherAndFloodSection(
                taluka: 'Chiplun',
                weatherState: DataLoadState.loaded,
                weather: TalukaWeather(
                  taluka: 'Chiplun',
                  lat: 17.53,
                  long: 73.52,
                  temperatureC: 29.2,
                  humidityPercent: 78,
                  rainfall24hMm: 12.0,
                  windSpeedKmh: 14,
                  observationTime: '2026-12-11T11:55',
                  fetchedAt: fixedNow.subtract(const Duration(minutes: 2)),
                  isCached: false,
                ),
                weatherError: null,
                floodRiskState: DataLoadState.loaded,
                floodRisk: CombinedFloodRisk(
                  riverTelemetry: RiverTelemetry(
                    taluka: 'Chiplun',
                    riverBasin: 'Vashishti River Basin',
                    description: '',
                    currentPeakDischargeM3s: 34.5,
                    currentLitersPerSec: 34500,
                    currentStatus: 'NORMAL',
                    maxRiskLevel: 'NORMAL',
                    warningThresholdM3s: 45,
                    dangerThresholdM3s: 100,
                    dangerPercentage: 34.5,
                    provider: 'GloFAS',
                    lastUpdated: fixedNow.subtract(const Duration(minutes: 3)),
                  ),
                  fetchedAt: fixedNow.subtract(const Duration(minutes: 3)),
                ),
                floodRiskError: null,
                clock: () => fixedNow,
                onRetryWeather: () {},
                onRetryFlood: () {},
              ),
            ),
          ),
        );
        expect(find.text('LIVE'), findsOneWidget);
        expect(find.text('Live'), findsOneWidget);
        expect(find.text('Updated 2m ago'), findsOneWidget);
        expect(find.text('Updated 3m ago'), findsOneWidget);

        // 2. Cached reading with missing timestamp does NOT fabricate "Updated just now"
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WeatherAndFloodSection(
                taluka: 'Chiplun',
                weatherState: DataLoadState.loaded,
                weather: TalukaWeather.fromJson(
                  {
                    'taluka': 'Chiplun',
                    'lat': 17.53,
                    'long': 73.52,
                    'current': {
                      'temperature': 26.8,
                      'humidity': 82,
                      'rainfall_24h': 4.0,
                      'wind_speed': 10,
                      'time': '2026-12-11T08:00',
                    },
                  },
                  fetchedAt: null,
                  isCached: true,
                ),
                weatherError: null,
                floodRiskState: DataLoadState.loaded,
                floodRisk: CombinedFloodRisk.fromJson(
                  {
                    'ml_prediction': {
                      'taluka': 'Chiplun',
                      'risk_level': 'Low',
                      'probability': 18,
                    },
                  },
                  isCached: true,
                ),
                floodRiskError: null,
                clock: () => fixedNow,
                onRetryWeather: () {},
                onRetryFlood: () {},
              ),
            ),
          ),
        );
        expect(find.text('CACHED'), findsOneWidget);
        expect(find.text('Cached'), findsOneWidget);
        expect(find.text('Timestamp unavailable'), findsNWidgets(2));
        expect(find.textContaining('Updated just now'), findsNothing);

        // 3. Stale non-cached reading (>30m old)
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WeatherAndFloodSection(
                taluka: 'Chiplun',
                weatherState: DataLoadState.loaded,
                weather: TalukaWeather(
                  taluka: 'Chiplun',
                  lat: 17.53,
                  long: 73.52,
                  temperatureC: 28.0,
                  humidityPercent: 80,
                  rainfall24hMm: 0.0,
                  windSpeedKmh: 12,
                  observationTime: '2026-12-11T10:30',
                  fetchedAt: fixedNow.subtract(const Duration(minutes: 45)),
                  isCached: false,
                ),
                weatherError: null,
                floodRiskState: DataLoadState.loaded,
                floodRisk: CombinedFloodRisk(
                  mlPrediction: const MlFloodPrediction(
                    taluka: 'Chiplun',
                    riskLevel: 'Low',
                    probability: 10,
                  ),
                  fetchedAt: fixedNow.subtract(const Duration(minutes: 45)),
                ),
                floodRiskError: null,
                clock: () => fixedNow,
                onRetryWeather: () {},
                onRetryFlood: () {},
              ),
            ),
          ),
        );
        expect(find.text('STALE'), findsOneWidget);
        expect(find.text('Stale'), findsOneWidget);
        expect(find.text('Updated 45m ago'), findsNWidgets(2));
      },
    );

    testWidgets(
      'ActiveAlertsSection error state retries cleanly to positive empty state without mixing states',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        var shouldFailAlerts = true;
        final mockClient = MockClient((request) async {
          final path = request.url.path;
          if (path == '/alerts/active') {
            if (shouldFailAlerts) {
              return http.Response('{"detail":"Down"}', 503);
            }
            return http.Response(jsonEncode(const []), 200);
          }
          if (path.startsWith('/weather/')) {
            return http.Response(
              jsonEncode({
                'taluka': 'Chiplun',
                'lat': 17.53,
                'long': 73.52,
                'current': {
                  'temperature': 27.0,
                  'humidity': 80,
                  'rainfall_24h': 1.0,
                  'wind_speed': 10,
                  'time': '2026-12-11T10:00',
                },
              }),
              200,
            );
          }
          if (path.startsWith('/river-telemetry/')) {
            return http.Response('{"detail":"Unavailable"}', 503);
          }
          if (path == '/predict') {
            return http.Response('{"detail":"Unavailable"}', 503);
          }
          if (path == '/reverse-geocode') {
            return http.Response(
              jsonEncode({
                'display_name': 'Chiplun, Maharashtra',
                'address': {'town': 'Chiplun', 'state': 'Maharashtra'},
              }),
              200,
            );
          }
          return http.Response('[]', 200);
        });

        await tester.pumpWidget(
          SahaayCitizenApp(
            authRepository: _StubAuthRepository(),
            apiService: SahaayApiService(
              client: mockClient,
              baseUrl: 'https://test.sahaay.local',
            ),
            locationService: _FakeLocationService(
              const LocationFetchResult(
                status: LocationStateStatus.denied,
                errorMessage: 'Denied',
              ),
            ),
            cacheService: DashboardCacheService(),
            initialRoute: AppRoutes.home,
            initialAuthenticatedUser: citizen,
            initialAuthStatus: AuthStatus.authenticated,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Unable to load alerts'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ActiveAlertsSection),
            matching: find.byIcon(Icons.warning_amber_rounded),
          ),
          findsOneWidget,
        );
        expect(find.text('No active alerts in your area'), findsNothing);

        // Retry after backend recovers
        shouldFailAlerts = false;
        final retryButtons = find.text('Retry');
        await tester.ensureVisible(retryButtons.last);
        await tester.tap(retryButtons.last);
        await tester.pumpAndSettle();

        expect(find.text('Unable to load alerts'), findsNothing);
        expect(find.text('No active alerts in your area'), findsOneWidget);
      },
    );

    testWidgets(
      'Bottom navigation switches smoothly across all 5 tabs and preserves tab state',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          SahaayCitizenApp(
            authRepository: _StubAuthRepository(),
            apiService: _buildMockApiService(),
            locationService: _FakeLocationService(
              const LocationFetchResult(
                status: LocationStateStatus.granted,
                latitude: 17.53,
                longitude: 73.52,
              ),
            ),
            cacheService: DashboardCacheService(),
            clock: () => DateTime(2026, 12, 11, 10, 0),
            initialRoute: AppRoutes.home,
            initialAuthenticatedUser: citizen,
            initialAuthStatus: AuthStatus.authenticated,
          ),
        );
        await tester.pumpAndSettle();

        // Enter text on Report tab and verify it survives tab switches
        expect(tester.takeException(), isNull, reason: 'Home initial');
        await tester.tap(find.text('Report'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Report tab');
        expect(find.text('New Incident Report'), findsOneWidget);
        await tester.enterText(
          find.byType(TextFormField).first,
          'Bridge Ward 4',
        );

        await tester.tap(find.text('Map').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Disaster Map tab');
        expect(find.text('Monitored Talukas & River Basins'), findsOneWidget);

        await tester.tap(find.text('Safe Zones'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Safe Zones tab');
        expect(find.text('Nearby Safe Zones'), findsOneWidget);

        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Profile tab');
        expect(find.text('My Profile'), findsOneWidget);

        await tester.tap(find.text('Report'));
        await tester.pumpAndSettle();
        expect(find.text('Bridge Ward 4'), findsOneWidget);

        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(find.text('Good Morning,'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Return to Home');
      },
    );

    testWidgets(
      'CombinedFloodRisk reports INSUFFICIENT DATA when telemetry & ML are unavailable, and Heatwave tips render on selection',
      (WidgetTester tester) async {
        expect(
          CombinedFloodRisk(fetchedAt: DateTime.now()).resolvedRiskLevel,
          FloodRiskLevel.insufficientData,
        );

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          SahaayCitizenApp(
            authRepository: _StubAuthRepository(),
            apiService: _buildMockApiService(),
            locationService: _FakeLocationService(
              const LocationFetchResult(
                status: LocationStateStatus.granted,
                latitude: 17.53,
                longitude: 73.52,
              ),
            ),
            cacheService: DashboardCacheService(),
            clock: () => DateTime(2026, 12, 11, 10, 0),
            initialRoute: AppRoutes.home,
            initialAuthenticatedUser: citizen,
            initialAuthStatus: AuthStatus.authenticated,
          ),
        );
        await tester.pumpAndSettle();

        final heatwaveChip = find.text('Heatwave');
        await tester.ensureVisible(heatwaveChip);
        await tester.tap(heatwaveChip);
        await tester.pumpAndSettle();
        expect(find.text('Heatwave Safety Tips'), findsOneWidget);
        expect(find.textContaining('ORS or buttermilk'), findsOneWidget);
      },
    );

    testWidgets(
      'SOS workflow asks confirmation, captures GPS, and confirms backend delivery',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          SahaayCitizenApp(
            authRepository: _StubAuthRepository(),
            apiService: _buildMockApiService(),
            locationService: _FakeLocationService(
              const LocationFetchResult(
                status: LocationStateStatus.granted,
                latitude: 17.53,
                longitude: 73.52,
              ),
            ),
            cacheService: DashboardCacheService(),
            clock: () => DateTime(2026, 12, 11, 10, 0),
            initialRoute: AppRoutes.home,
            initialAuthenticatedUser: citizen,
            initialAuthStatus: AuthStatus.authenticated,
          ),
        );
        await tester.pumpAndSettle();

        final detailsLink = find.text('Situation Details & Helplines');
        await tester.ensureVisible(detailsLink);
        await tester.tap(detailsLink);
        await tester.pumpAndSettle();

        final sendSosBtn = find.widgetWithText(FilledButton, 'Send SOS').last;
        await tester.ensureVisible(sendSosBtn);
        await tester.tap(sendSosBtn);
        await tester.pumpAndSettle();

        expect(find.text('Confirm Emergency SOS'), findsOneWidget);
        await tester.tap(find.text('Confirm & Send SOS'));
        await tester.pumpAndSettle();

        expect(find.text('SOS Confirmed by EOC (Ref: SOS-001)'), findsOneWidget);
      },
    );
  });
}
