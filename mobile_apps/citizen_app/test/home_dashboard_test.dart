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
import 'package:sahaay_citizen/core/utils/geo_utils.dart';
import 'package:sahaay_citizen/core/utils/greeting_utils.dart';
import 'package:sahaay_citizen/features/authentication/data/models/auth_session_model.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/authentication/domain/repositories/auth_repository.dart';
import 'package:sahaay_citizen/features/authentication/presentation/providers/auth_provider.dart';
import 'package:sahaay_citizen/models/flood_risk_model.dart';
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
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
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
          'forecast_7days': const [],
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

        // 8. Flood risk from backend (Moderate Risk, Bhatye / Kajali Basin)
        expect(find.text('Moderate Risk'), findsOneWidget);
        expect(find.text('Bhatye / Kajali Basin'), findsOneWidget);
        expect(find.text('62.5'), findsOneWidget);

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

        // 11. Quick Actions -> Emergency Contacts modal
        final contactsTile = find.text('Emergency Contacts');
        await tester.ensureVisible(contactsTile);
        await tester.tap(contactsTile);
        await tester.pumpAndSettle();
        expect(find.text('112'), findsOneWidget);
        expect(find.text('02352-222233'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded).last);
        await tester.pumpAndSettle();

        // 12. Bottom Navigation bar has all 5 required tabs
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Disaster Map'), findsWidgets);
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
        expect(find.text('No active alerts in your area.'), findsOneWidget);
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
  });
}
