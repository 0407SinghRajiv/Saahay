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
import 'package:sahaay_citizen/core/offline/connectivity_service.dart';
import 'package:sahaay_citizen/core/offline/offline_database_service.dart';
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/features/authentication/data/models/auth_session_model.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/authentication/domain/repositories/auth_repository.dart';
import 'package:sahaay_citizen/features/authentication/presentation/providers/auth_provider.dart';
import 'package:sahaay_citizen/features/safe_zones/data/safe_zone_repository.dart';
import 'package:sahaay_citizen/models/alert_model.dart';
import 'package:sahaay_citizen/models/flood_risk_model.dart';
import 'package:sahaay_citizen/models/module_sync_state.dart';
import 'package:sahaay_citizen/models/safe_zone_model.dart';
import 'package:sahaay_citizen/models/weather_model.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';
import 'package:sahaay_citizen/widgets/offline_sync_banner.dart';

const _citizen = CitizenUser(
  id: 'ux-sync-user-1',
  email: 'meera@sahaay.test',
  fullName: 'Meera Joshi',
  phone: '9820011122',
  taluka: 'Chiplun',
  role: 'resident',
  emailConfirmed: true,
);

class _StubAuthRepo implements AuthRepository {
  final _ctrl = StreamController<AuthSessionEvent>.broadcast();
  @override
  Stream<AuthSessionEvent> get authStateChanges => _ctrl.stream;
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

class _StubLocation implements LocationService {
  @override
  Future<LocationFetchResult?> getLastKnownPosition() async => null;
  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async =>
      const LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: 17.5325,
        longitude: 73.5082,
      );
  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}

class _StubSafeZoneRepo implements SafeZoneRepository {
  @override
  Future<List<SafeZone>> fetchActiveShelters({
    String? taluka,
    int limit = 100,
    int offset = 0,
  }) async =>
      [
        SafeZone.fromSupabase({
          'id': 'sz-1',
          'name': 'Parshuram Relief Camp',
          'taluka': 'Chiplun',
          'address': 'High Ground',
          'latitude': 17.53,
          'longitude': 73.51,
          'capacity': 150,
          'current_occupancy': 20,
          'status': 'Active',
        }),
      ];

  @override
  void Function() subscribeToUpdates(VoidCallback onChanged) => () {};
}

Map<String, dynamic> _weatherJson(String taluka, {double temp = 28.4}) => {
      'taluka': taluka,
      'lat': 17.53,
      'long': 73.52,
      'current': {
        'temperature': temp,
        'humidity': 82.0,
        'rainfall_24h': 14.5,
        'wind_speed': 15.0,
        'time': '2026-12-24T12:00',
      },
      'forecast_72h': const [],
    };

Map<String, dynamic> _riverJson(
  String taluka, {
  double? discharge = 52.3,
  String status = 'WARNING',
  bool includeHistory = true,
}) =>
    {
      'taluka': taluka,
      'river_basin': 'Vashishti River Basin',
      'description': 'Basin telemetry',
      'current_peak_discharge': discharge,
      'current_liters_per_sec': discharge != null ? (discharge * 1000).round() : null,
      'current_status': status,
      'max_risk_level': status,
      'warning_threshold_m3s': 40.0,
      'danger_threshold_m3s': 95.0,
      'danger_percentage': 55.0,
      'provider': 'ECMWF GloFAS',
      'last_updated': DateTime.now().toIso8601String(),
      'historical_unavailable': !includeHistory,
      'historical_6hours': includeHistory
          ? [
              {'observed_at': '2026-12-24T09:00', 'time_label': '09:00', 'discharge_m3s': 44.0, 'status': 'WARNING'},
              {'observed_at': '2026-12-24T10:00', 'time_label': '10:00', 'discharge_m3s': 52.3, 'status': 'WARNING'},
            ]
          : const [],
      'historical_7days': includeHistory
          ? [
              {'date': '2026-12-23', 'discharge_max_m3s': 48.0, 'discharge_mean_m3s': 40.0, 'status': 'WARNING', 'is_observed': true},
              {'date': '2026-12-24', 'discharge_max_m3s': 52.3, 'discharge_mean_m3s': 44.0, 'status': 'WARNING', 'is_observed': true},
            ]
          : const [],
      'forecast_7days': const [],
    };

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('OfflineSyncBanner calm UX rules', () {
    testWidgets('Never displays Reconnecting to SAHAAY..., background sync spinner, or cached bar during normal operation', (tester) async {
      for (final scenario in [
        (NetworkStatus.online, BackendAvailability.available, false, 0, 0, false),
        (NetworkStatus.online, BackendAvailability.waking, true, 0, 0, false),
        (NetworkStatus.online, BackendAvailability.available, false, 0, 0, true),
        (NetworkStatus.reconnecting, BackendAvailability.waking, true, 0, 0, true),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: OfflineSyncBanner(
                networkStatus: scenario.$1,
                backendAvailability: scenario.$2,
                isSyncing: scenario.$3,
                pendingCount: scenario.$4,
                failedCount: scenario.$5,
                isShowingCachedData: scenario.$6,
                lastSyncAt: DateTime.now(),
              ),
            ),
          ),
        );
        expect(find.text('Reconnecting to SAHAAY...'), findsNothing);
        expect(find.text('Syncing latest updates...'), findsNothing);
        expect(find.text('Showing cached data'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }
    });

    testWidgets('Omits misleading "Last sync: just now" when server is unavailable', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: OfflineSyncBanner(
              networkStatus: NetworkStatus.reconnecting,
              backendAvailability: BackendAvailability.unavailable,
              isSyncing: false,
              pendingCount: 0,
              failedCount: 0,
              lastSyncAt: DateTime.now(),
            ),
          ),
        ),
      );
      expect(
        find.text('Server temporarily unavailable • Cached data'),
        findsOneWidget,
      );
      expect(find.textContaining('just now'), findsNothing);
    });
  });

  group('Silent health probe & independent 6-module state management', () {
    test('Silent startup wake-up probe does not flip NetworkStatus into reconnecting', () async {
      final connectivity = ConnectivityService(
        initialOnline: true,
        wakeUpBaseDelay: const Duration(milliseconds: 20),
        wakeUpMaxDelay: const Duration(milliseconds: 40),
        maxWakeUpAttempts: 2,
        reachabilityProbe: () async => false,
      );

      final result = await connectivity.startBackgroundWakeUpProbe(
        force: true,
        enterReconnectingOnFailure: false,
      );
      expect(result, isFalse);
      expect(connectivity.isOnline, isTrue);
      expect(connectivity.isReconnecting, isFalse);
      expect(connectivity.backendAvailability, BackendAvailability.waking);

      connectivity.dispose();
    });

    test('Slow weather API does not block river monitoring & independent modules update immediately', () async {
      final weatherCompleter = Completer<http.Response>();
      final cache = DashboardCacheService(
        database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
      );

      final client = MockClient((req) async {
        if (req.url.path == '/health') {
          return http.Response(jsonEncode({'status': 'online'}), 200);
        }
        if (req.url.path.startsWith('/weather/')) {
          return weatherCompleter.future;
        }
        if (req.url.path.startsWith('/river-telemetry/')) {
          return http.Response(jsonEncode(_riverJson('Chiplun')), 200);
        }
        if (req.url.path == '/predict') {
          return http.Response(
            jsonEncode({'taluka': 'Chiplun', 'risk_level': 'Medium', 'probability': 56}),
            200,
          );
        }
        if (req.url.path == '/alerts/active') {
          return http.Response(jsonEncode(const []), 200);
        }
        return http.Response('{}', 200);
      });

      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          client: client,
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
        ),
        locationService: _StubLocation(),
        cacheService: cache,
        safeZoneRepository: _StubSafeZoneRepo(),
        enableAutoInit: true,
      );
      provider.syncAuthenticatedUser(_citizen);

      // Start weather & flood risk concurrently (do NOT await weather).
      final weatherFuture = provider.loadWeather('Chiplun');
      final floodFuture = provider.loadFloodRisk('Chiplun');
      await floodFuture;

      // River & flood are already FRESH while weather is still loading!
      expect(provider.riverDischargeModuleState.status, ModuleSyncStatus.fresh);
      expect(provider.floodRiskModuleState.status, ModuleSyncStatus.fresh);
      expect(provider.riverHistoryModuleState.status, ModuleSyncStatus.fresh);
      expect(provider.weatherModuleState.status, ModuleSyncStatus.initialLoading);

      weatherCompleter.complete(http.Response(jsonEncode(_weatherJson('Chiplun')), 200));
      await weatherFuture;
      expect(provider.weatherModuleState.status, ModuleSyncStatus.fresh);
      expect(provider.weather?.temperatureC, 28.4);

      provider.dispose();
    });

    test('Empty UNAVAILABLE river shell does NOT overwrite cached valid flood assessment', () async {
      final cache = DashboardCacheService(
        database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
      );
      final cachedTime = DateTime.now().subtract(const Duration(minutes: 15));
      await cache.saveFloodRisk(
        'Chiplun',
        CombinedFloodRisk(
          riverTelemetry: RiverTelemetry.fromJson(_riverJson('Chiplun', discharge: 61.5, status: 'WARNING')),
          mlPrediction: const MlFloodPrediction(taluka: 'Chiplun', riskLevel: 'Medium', probability: 58),
          fetchedAt: cachedTime,
        ),
      );

      final client = MockClient((req) async {
        if (req.url.path.startsWith('/river-telemetry/')) {
          return http.Response(
            jsonEncode(_riverJson('Chiplun', discharge: null, status: 'UNAVAILABLE', includeHistory: false)),
            200,
          );
        }
        if (req.url.path == '/predict') {
          return http.Response('{"detail":"down"}', 500);
        }
        return http.Response('{}', 200);
      });

      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          client: client,
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
        ),
        locationService: _StubLocation(),
        cacheService: cache,
        enableAutoInit: true,
      );
      provider.syncAuthenticatedUser(_citizen);
      await provider.initializeDashboard();

      // Valid cached assessment is preserved and marked CACHED (never overwritten with INSUFFICIENT DATA).
      expect(provider.floodRisk?.resolvedRiskLevel, FloodRiskLevel.moderate);
      expect(provider.floodRisk?.riverTelemetry?.currentPeakDischargeM3s, 61.5);
      expect(provider.floodRiskModuleState.status, ModuleSyncStatus.cached);
      expect(provider.riverDischargeModuleState.status, ModuleSyncStatus.cached);

      provider.dispose();
    });

    test('Weather fails while river works, and river history unavailable does not affect weather or discharge', () async {
      final cache = DashboardCacheService(
        database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
      );
      final client = MockClient((req) async {
        if (req.url.path.startsWith('/weather/') || req.url.host == 'api.open-meteo.com') {
          return http.Response('{"detail":"fail"}', 500);
        }
        if (req.url.path.startsWith('/river-telemetry/')) {
          return http.Response(
            jsonEncode(_riverJson('Chiplun', discharge: 47.0, status: 'WARNING', includeHistory: false)),
            200,
          );
        }
        if (req.url.path == '/predict') {
          return http.Response(
            jsonEncode({'taluka': 'Chiplun', 'risk_level': 'Medium', 'probability': 50}),
            200,
          );
        }
        if (req.url.path == '/alerts/active') {
          return http.Response(jsonEncode(const []), 200);
        }
        return http.Response('{}', 200);
      });

      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          client: client,
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
        ),
        locationService: _StubLocation(),
        cacheService: cache,
        safeZoneRepository: _StubSafeZoneRepo(),
        enableAutoInit: true,
      );
      provider.syncAuthenticatedUser(_citizen);
      await provider.initializeDashboard();

      expect(provider.weatherModuleState.status, ModuleSyncStatus.failed);
      expect(provider.riverDischargeModuleState.status, ModuleSyncStatus.fresh);
      expect(provider.floodRiskModuleState.status, ModuleSyncStatus.fresh);
      expect(provider.riverHistoryModuleState.status, ModuleSyncStatus.unavailable);
      expect(provider.alertsModuleState.status, ModuleSyncStatus.fresh);
      expect(provider.emergencyInfoModuleState.status, ModuleSyncStatus.fresh);

      provider.dispose();
    });

    test('Cached Supabase shelters do not falsely advance monitoring dashboardLastSyncAt', () async {
      final cache = DashboardCacheService(
        database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
      );
      final client = MockClient((req) async {
        throw TimeoutException('Monitoring backend unreachable');
      });

      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          client: client,
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
        ),
        locationService: _StubLocation(),
        cacheService: cache,
        safeZoneRepository: _StubSafeZoneRepo(),
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(_citizen);

      await provider.loadShelters(force: true);
      expect(provider.sheltersState, DataLoadState.loaded);
      expect(provider.dashboardLastSyncAt, isNull);
      expect(provider.lastSyncAt, isNull);

      provider.dispose();
    });
  });

  group('End-to-end Home UX with cached data, partial failures, navigation, and SOS', () {
    testWidgets('Home renders cached data immediately without Reconnecting banner and keeps navigation & SOS usable', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final cache = DashboardCacheService(
        database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
      );
      final oldTime = DateTime.now().subtract(const Duration(minutes: 25));
      await cache.saveWeather(
        'Chiplun',
        TalukaWeather.fromJson(_weatherJson('Chiplun', temp: 27.6), fetchedAt: oldTime),
      );
      await cache.saveFloodRisk(
        'Chiplun',
        CombinedFloodRisk(
          riverTelemetry: RiverTelemetry.fromJson(_riverJson('Chiplun', discharge: 48.2, status: 'WARNING', includeHistory: false)),
          mlPrediction: const MlFloodPrediction(taluka: 'Chiplun', riskLevel: 'Medium', probability: 51),
          fetchedAt: oldTime,
        ),
      );
      await cache.saveAlerts(
        taluka: 'Chiplun',
        matchingAlerts: [
          DisasterAlert(
            id: 'alt-1',
            title: 'River Watch Advisory',
            description: 'Monitor river levels near low-lying roads.',
            taluka: 'Chiplun',
            basin: 'Vashishti Basin',
            severity: AlertSeverity.warning,
            issuedAtLabel: '25m ago',
            guidance: 'Stay alert',
          ),
        ],
        districtAlerts: const [],
      );

      final backendDownClient = MockClient((req) async {
        if (req.url.path == '/reverse-geocode') {
          return http.Response(
            jsonEncode({
              'display_name': 'Chiplun, Maharashtra',
              'address': {'town': 'Chiplun', 'state': 'Maharashtra'},
            }),
            200,
          );
        }
        return http.Response('{"detail":"Service sleeping"}', 503);
      });

      await tester.pumpWidget(
        SahaayCitizenApp(
          authRepository: _StubAuthRepo(),
          apiService: SahaayApiService(
            client: backendDownClient,
            baseUrl: 'https://test.sahaay.local',
            maxGetRetries: 0,
          ),
          locationService: _StubLocation(),
          cacheService: cache,
          safeZoneRepository: _StubSafeZoneRepo(),
          clock: () => DateTime(2026, 12, 24, 15, 0),
          initialRoute: AppRoutes.home,
          initialAuthenticatedUser: _citizen,
          initialAuthStatus: AuthStatus.authenticated,
        ),
      );

      // Flush microtasks for instant local hydration without blocking on network.
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Reconnecting to SAHAAY...'), findsNothing);
      expect(find.text('27.6°C'), findsOneWidget);
      expect(find.text('MODERATE RISK'), findsOneWidget);
      expect(find.text('48.2 m³/s'), findsOneWidget);
      expect(find.text('River Watch Advisory'), findsOneWidget);
      expect(
        find.textContaining('Unable to load 7-day river observations for Chiplun'),
        findsOneWidget,
      );

      // Navigate across tabs smoothly during poor backend connectivity
      await tester.tap(find.text('Safe Zones'));
      await tester.pumpAndSettle();
      expect(find.text('Nearby Safe Zones'), findsOneWidget);

      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(find.text('Select Incident Type'), findsOneWidget);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('My Profile'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();

      // SOS remains immediately accessible
      final sosBtn = find.text('SOS');
      await tester.ensureVisible(sosBtn);
      await tester.tap(sosBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Emergency SOS'), findsOneWidget);
      expect(find.text('Reconnecting to SAHAAY...'), findsNothing);
    });
  });
}
