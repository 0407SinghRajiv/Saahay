import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sahaay_citizen/core/camera/camera_capture_service.dart';
import 'package:sahaay_citizen/core/offline/connectivity_service.dart';
import 'package:sahaay_citizen/core/offline/offline_database_service.dart';
import 'package:sahaay_citizen/core/offline/offline_sync_engine.dart';
import 'package:sahaay_citizen/core/offline/sync_queue_models.dart';
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/incidents/data/repositories/incident_repository.dart';
import 'package:sahaay_citizen/features/lost_found/data/repositories/lost_found_repository.dart';
import 'package:sahaay_citizen/features/safe_zones/data/safe_zone_repository.dart';
import 'package:sahaay_citizen/models/alert_model.dart';
import 'package:sahaay_citizen/models/flood_risk_model.dart';
import 'package:sahaay_citizen/models/incident_report_model.dart';
import 'package:sahaay_citizen/models/lost_found_model.dart';
import 'package:sahaay_citizen/models/safe_zone_model.dart';
import 'package:sahaay_citizen/models/weather_model.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';
import 'package:sahaay_citizen/widgets/offline_sync_banner.dart';

class _StubLocationService implements LocationService {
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
        accuracyMeters: 10,
      );

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _FakeSafeZoneRepo implements SafeZoneRepository {
  @override
  Future<List<SafeZone>> fetchActiveShelters({
    String? taluka,
    int limit = 100,
    int offset = 0,
  }) async =>
      [
        SafeZone.fromSupabase({
          'id': 'sz-live-1',
          'name': 'Live Relief Camp',
          'taluka': 'Chiplun',
          'address': 'Station Road',
          'latitude': 17.53,
          'longitude': 73.51,
          'capacity': 200,
          'current_occupancy': 20,
          'status': 'Active',
        }),
      ];

  @override
  void Function() subscribeToUpdates(VoidCallback onChanged) => () {};
}

class _TrackingIncidentRepo implements IncidentRepository {
  final List<String> submittedRequestIds = [];
  bool failNext = false;
  bool permanentFailNext = false;

  @override
  Future<List<IncidentReport>> fetchMyIncidents({
    required String userId,
    int limit = 40,
    int offset = 0,
  }) async =>
      const [];

  @override
  Future<IncidentReport> submitIncident({
    required String userId,
    required String submittedBy,
    required String category,
    required String title,
    required String description,
    required String severity,
    required String taluka,
    required String location,
    required CapturedEvidencePhoto evidencePhoto,
    String supportingInfo = '',
    String? clientRequestId,
  }) async {
    if (permanentFailNext) {
      throw StateError('Rejected: invalid image payload');
    }
    if (failNext) {
      throw TimeoutException('Slow 2G upload timeout');
    }
    submittedRequestIds.add(clientRequestId ?? '');
    return IncidentReport(
      id: 'inc-remote-${submittedRequestIds.length}',
      referenceId: 'SAH-9911',
      userId: userId,
      category: category,
      title: title,
      severity: severity,
      taluka: taluka,
      locationNote: location,
      description: description,
      latitude: evidencePhoto.latitude,
      longitude: evidencePhoto.longitude,
      isGeoVerified: true,
      submittedBy: submittedBy,
      reportedAtLabel: 'Just now',
      status: 'open',
      createdAt: DateTime.now(),
    );
  }

  @override
  void Function() subscribeToMyIncidents({
    required String userId,
    required VoidCallback onChanged,
  }) =>
      () {};
}

class _TrackingLostFoundRepo implements LostFoundRepository {
  final List<String> createdRequestIds = [];

  @override
  Future<List<LostFoundEntry>> fetchReports({
    String taluka = '',
    String type = '',
    String category = '',
    String status = '',
    String search = '',
    String userId = '',
    int limit = 50,
    int offset = 0,
  }) async =>
      const [];

  @override
  Future<LostFoundEntry> createReport({
    required String userId,
    required LostFoundType type,
    required String title,
    required String category,
    required String location,
    required String incidentDate,
    required String description,
    required String contactName,
    required String contactPhone,
    required String contactPreference,
    String taluka = '',
    Uint8List? imageBytes,
    String? imageFileName,
    String? imageMimeType,
    String? clientRequestId,
  }) async {
    createdRequestIds.add(clientRequestId ?? '');
    return LostFoundEntry(
      id: 'lf-remote-${createdRequestIds.length}',
      userId: userId,
      type: type,
      title: title,
      description: description,
      category: category,
      location: location,
      incidentDate: incidentDate,
      taluka: taluka,
      status: 'OPEN',
      contactName: contactName,
      contactPhone: contactPhone,
      contactPreference: contactPreference,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<void> deleteReport({
    required String reportId,
    required String userId,
    String? imagePath,
  }) async {}

  @override
  void Function() subscribeToUpdates(VoidCallback onChanged) => () {};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const userA = CitizenUser(
    id: 'cit-user-a',
    email: 'asha@sahaay.test',
    fullName: 'Asha Pawar',
    phone: '9820012345',
    taluka: 'Chiplun',
    role: 'resident',
    emailConfirmed: true,
  );

  const userB = CitizenUser(
    id: 'cit-user-b',
    email: 'vijay@sahaay.test',
    fullName: 'Vijay More',
    phone: '9820054321',
    taluka: 'Chiplun',
    role: 'resident',
    emailConfirmed: true,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Instant offline cache hydration loads dashboard, alerts, shelters, and incidents without network', () async {
    final db = OfflineDatabaseService(backend: FallbackAuthorityLikeCitizenBackend());
    final cache = DashboardCacheService(database: db);

    await cache.saveWeather(
      'Chiplun',
      TalukaWeather(
        taluka: 'Chiplun',
        lat: 17.53,
        long: 73.52,
        temperatureC: 26.5,
        humidityPercent: 85,
        rainfall24hMm: 18.2,
        windSpeedKmh: 12,
        observationTime: '2026-12-16T08:00',
        fetchedAt: DateTime(2026, 12, 16, 8, 0),
      ),
    );
    await cache.saveFloodRisk(
      'Chiplun',
      CombinedFloodRisk(
        mlPrediction: const MlFloodPrediction(
          taluka: 'Chiplun',
          riskLevel: 'Medium',
          probability: 55,
        ),
        fetchedAt: DateTime(2026, 12, 16, 8, 0),
      ),
    );
    await cache.saveAlerts(
      taluka: 'Chiplun',
      matchingAlerts: [
        DisasterAlert(
          id: 'alt-cached-1',
          taluka: 'Chiplun',
          basin: 'Vashishti Basin',
          title: 'Cached River Watch',
          severity: AlertSeverity.warning,
          description: 'River rising near Chiplun bridge.',
          issuedAtLabel: '15m ago',
          guidance: 'Avoid riverbanks',
          issuedAt: DateTime(2026, 12, 16, 7, 45),
        ),
      ],
      districtAlerts: const [],
    );
    await cache.saveSafeZones([
      SafeZone.fromSupabase({
        'id': 'sz-cached-1',
        'name': 'Cached High School Shelter',
        'taluka': 'Chiplun',
        'address': 'MG Road',
        'latitude': 17.53,
        'longitude': 73.51,
        'capacity': 120,
        'current_occupancy': 30,
        'status': 'Active',
      }),
    ]);
    await cache.saveIncidents(userA.id, [
      IncidentReport(
        id: 'inc-cached-1',
        referenceId: 'SAH-CACHED-1',
        userId: userA.id,
        category: 'Waterlogging',
        title: 'Cached Lane Flooding',
        severity: 'Moderate',
        taluka: 'Chiplun',
        locationNote: 'Markandi',
        description: 'Knee-deep water',
        reportedAtLabel: 'Yesterday',
        status: 'open',
        createdAt: DateTime(2026, 12, 15),
      ),
    ]);

    final failingClient = MockClient((_) async => throw TimeoutException('Offline'));
    final connectivity = ConnectivityService(initialOnline: false);

    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        client: failingClient,
        baseUrl: 'https://test.sahaay.local',
        maxGetRetries: 0,
      ),
      locationService: _StubLocationService(),
      cacheService: cache,
      connectivityService: connectivity,
      safeZoneRepository: _FakeSafeZoneRepo(),
    );
    provider.syncAuthenticatedUser(userA);
    await provider.initializeDashboard();

    expect(provider.weatherState, DataLoadState.loaded);
    expect(provider.weather?.temperatureC, 26.5);
    expect(provider.weather?.isCached, isTrue);

    expect(provider.floodRiskState, DataLoadState.loaded);
    expect(provider.floodRisk?.isCached, isTrue);

    expect(provider.alertsState, DataLoadState.loaded);
    expect(provider.alerts.first.title, 'Cached River Watch');
    expect(provider.isAlertsCached, isTrue);

    expect(provider.safeZones.isNotEmpty, isTrue);
    expect(provider.incidents.first.title, 'Cached Lane Flooding');
  });

  test('Priority-ordered reconnect sync delivers SOS before Incidents before Lost & Found with deduplication IDs', () async {
    final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
    final cache = DashboardCacheService(database: db);
    final connectivity = ConnectivityService(initialOnline: false);
    final syncOrder = <String>[];
    final seenSosHeaders = <String>[];

    final apiClient = MockClient((request) async {
      if (request.url.path == '/health') {
        return http.Response(jsonEncode({'status': 'online'}), 200);
      }
      if (request.url.path == '/sos') {
        syncOrder.add('sos');
        seenSosHeaders.add(request.headers['X-Idempotency-Key'] ?? '');
        return http.Response(
          jsonEncode({
            'success': true,
            'sos': {'id': 'SOS-LIVE-101', 'status': 'PENDING'},
          }),
          200,
        );
      }
      return http.Response('{}', 200);
    });

    final incidentRepo = _TrackingIncidentRepo();
    final lfRepo = _TrackingLostFoundRepo();

    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        client: apiClient,
        baseUrl: 'https://test.sahaay.local',
      ),
      locationService: _StubLocationService(),
      cacheService: cache,
      connectivityService: connectivity,
      incidentRepository: incidentRepo,
      lostFoundRepository: lfRepo,
      enableAutoInit: false,
    );
    provider.syncAuthenticatedUser(userA);
    await provider.syncEngine.bindUser(userA.id);

    // Enqueue Lost & Found first, then Incident, then SOS while OFFLINE.
    final lfQueued = await provider.createLostFoundReport(
      type: LostFoundType.lost,
      title: 'Lost Ration Card',
      category: 'Documents',
      location: 'Chiplun Stand',
      incidentDate: '2026-12-16',
      description: 'Blue folder',
      contactName: 'Asha',
      contactPhone: '9820012345',
      contactPreference: 'Phone Call',
      taluka: 'Chiplun',
    );
    expect(lfQueued.status, 'PENDING_SYNC');

    final photo = CapturedEvidencePhoto(
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      fileName: 'evidence.jpg',
      mimeType: 'image/jpeg',
      latitude: 17.5325,
      longitude: 73.5082,
      accuracyMeters: 8.5,
      capturedAtUtc: DateTime.utc(2026, 12, 16, 8, 10),
      isGeoVerified: true,
    );
    final incQueued = await provider.submitIncident(
      category: 'Landslide',
      title: 'Hill Mudslide',
      description: 'Blocking east lane',
      severity: 'High',
      taluka: 'Chiplun',
      location: 'Parshuram Ghat',
      evidencePhoto: photo,
    );
    expect(incQueued.status, 'pending_sync');

    // Wire order tracking for incident & lostFound handlers BEFORE reconnect
    final origInc = provider.syncEngine.onSyncIncident!;
    provider.syncEngine.onSyncIncident = (op) async {
      syncOrder.add('incident');
      return origInc(op);
    };
    final origLf = provider.syncEngine.onSyncLostFound!;
    provider.syncEngine.onSyncLostFound = (op) async {
      syncOrder.add('lost_found');
      return origLf(op);
    };

    final sosResult = await provider.submitSosEmergency(
      emergencyType: 'Above Waist',
      peopleCount: 3,
      notes: 'Roof access needed',
    );
    // CRITICAL RULE: submitSosEmergency returns false and MUST NOT mark `sent` while offline!
    expect(sosResult, isFalse);
    expect(provider.sosDeliveryStatus, SosDeliveryStatus.queuedOffline);
    expect(provider.pendingSyncCount, 3);

    // Simulate reconnection
    connectivity.setSimulatedOnline(true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await provider.syncEngine.syncPendingOperations(ignoreBackoff: true);

    expect(syncOrder, ['sos', 'incident', 'lost_found']);
    expect(provider.sosDeliveryStatus, SosDeliveryStatus.sent);
    expect(provider.lastSosId, 'SOS-LIVE-101');
    expect(provider.pendingSyncCount, 0);
    expect(seenSosHeaders.single, startsWith('sos-'));
    expect(incidentRepo.submittedRequestIds.single, isNotEmpty);
    expect(lfRepo.createdRequestIds.single, startsWith('lf-'));
  });

  test('Logout purges user-scoped SQLite cache and pending queue cleanly', () async {
    final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
    final cache = DashboardCacheService(database: db);
    final connectivity = ConnectivityService(initialOnline: false);

    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: 'https://test.sahaay.local',
      ),
      locationService: _StubLocationService(),
      cacheService: cache,
      connectivityService: connectivity,
      enableAutoInit: false,
    );

    provider.syncAuthenticatedUser(userA);
    await provider.syncEngine.bindUser(userA.id);
    await cache.saveIncidents(userA.id, [
      IncidentReport(
        id: 'inc-priv',
        referenceId: 'SAH-PRIV',
        userId: userA.id,
        category: 'Potholes',
        title: 'Private Report',
        severity: 'Low',
        taluka: 'Chiplun',
        locationNote: 'Ward 2',
        description: 'Details',
        reportedAtLabel: 'Today',
        status: 'open',
        createdAt: DateTime(2026, 12, 16),
      ),
    ]);
    await provider.submitSosEmergency(
      emergencyType: 'Knee Deep',
      peopleCount: 1,
      notes: 'Offline test',
    );
    expect(provider.pendingSyncCount, 1);

    // Log out user A
    provider.syncAuthenticatedUser(null);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.pendingSyncCount, 0);
    expect(await cache.loadIncidents(userA.id), isNull);
    expect(await db.listOperations(userId: userA.id), isEmpty);

    // User B signs in and has isolated empty history
    provider.syncAuthenticatedUser(userB);
    await provider.syncEngine.bindUser(userB.id);
    expect(provider.incidents, isEmpty);
    expect(provider.pendingSyncCount, 0);
  });

  testWidgets('OfflineSyncBanner displays offline queue and retry button cleanly', (tester) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: ChangeNotifierProvider<ConnectivityService>.value(
            value: ConnectivityService(initialOnline: false),
            child: OfflineSyncBanner(
              networkStatus: NetworkStatus.offline,
              isSyncing: false,
              pendingCount: 2,
              failedCount: 0,
              lastSyncAt: DateTime.now().subtract(const Duration(minutes: 4)),
              isShowingCachedData: true,
              onRetrySync: () => retried = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Offline mode • 2 queued for auto-sync'), findsOneWidget);
    expect(find.textContaining('Last sync:'), findsOneWidget);
    await tester.tap(find.text('Sync'));
    expect(retried, isTrue);
  });
}

class FallbackAuthorityLikeCitizenBackend extends FallbackOfflineStorageBackend {}
