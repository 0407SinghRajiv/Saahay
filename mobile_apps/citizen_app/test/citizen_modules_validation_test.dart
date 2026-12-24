import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sahaay_citizen/core/camera/camera_capture_service.dart';
import 'package:sahaay_citizen/core/offline/connectivity_service.dart';
import 'package:sahaay_citizen/core/offline/offline_database_service.dart';
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/features/alerts/screens/disaster_alerts_screen.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/incidents/data/repositories/incident_repository.dart';
import 'package:sahaay_citizen/features/map/screens/disaster_map_screen.dart';
import 'package:sahaay_citizen/features/notifications/data/notification_repository.dart';
import 'package:sahaay_citizen/models/citizen_notification_model.dart';
import 'package:sahaay_citizen/models/incident_report_model.dart';
import 'package:sahaay_citizen/models/weather_model.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';

class _ConfigurableLocationService implements LocationService {
  _ConfigurableLocationService(this.result);
  final LocationFetchResult result;

  @override
  Future<LocationFetchResult?> getLastKnownPosition() async => null;

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async =>
      result;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _ControlledIncidentRepo
    implements IncidentRepository, RiskWorkflowIncidentRepository {
  _ControlledIncidentRepo({this.delayMs = 0});

  final int delayMs;
  bool shouldFail = false;
  final List<IncidentReport> rows = [];
  int submitCount = 0;

  @override
  Future<List<IncidentReport>> fetchMyIncidents({
    required String userId,
    int limit = 40,
    int offset = 0,
  }) async =>
      rows.where((r) => r.userId == userId).toList();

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
  }) =>
      submitIncidentWithRisk(
        userId: userId,
        submittedBy: submittedBy,
        category: category,
        title: title,
        description: description,
        severity: severity,
        taluka: taluka,
        location: location,
        evidencePhoto: evidencePhoto,
        supportingInfo: supportingInfo,
        clientRequestId: clientRequestId,
      );

  @override
  Future<IncidentReport> submitIncidentWithRisk({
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
    bool threatToSafety = false,
    bool immediatePublicAwareness = false,
  }) async {
    submitCount++;
    if (delayMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: delayMs));
    }
    if (shouldFail) {
      throw StateError('Simulated DB insertion failure');
    }
    final created = IncidentReport(
      id: clientRequestId ?? 'inc-$submitCount',
      referenceId: 'INC-VAL-$submitCount',
      userId: userId,
      category: category,
      title: title,
      severity: severity,
      taluka: taluka,
      locationNote: location,
      description: description,
      latitude: evidencePhoto.latitude,
      longitude: evidencePhoto.longitude,
      locationAccuracyMeters: evidencePhoto.accuracyMeters,
      isGeoVerified: true,
      submittedBy: submittedBy,
      reportedAtLabel: 'Just now',
      status: 'community_reported',
      riskClassification: 'critical_disaster',
      createdAt: DateTime.now().toUtc(),
    );
    rows.insert(0, created);
    return created;
  }

  @override
  Future<List<IncidentReport>> fetchPublicMapIncidents({
    String? taluka,
    int limit = 60,
  }) async =>
      rows.where((r) => r.isPublicMapVisible).toList();

  @override
  Future<void> confirmIncident({
    required String incidentId,
    required String userId,
    required String voteType,
    String note = '',
  }) async {}

  @override
  void Function() subscribeToMyIncidents({
    required String userId,
    required VoidCallback onChanged,
  }) =>
      () {};

  @override
  void Function() subscribeToPublicMapIncidents({
    required VoidCallback onChanged,
  }) =>
      () {};
}

class _FakeNotificationRepo implements CitizenNotificationRepository {
  final List<CitizenNotification> serverRows = [];
  final List<String> markedReadIds = [];
  final Map<String, void Function()> onReconnectedByUser = {};
  final Map<String, void Function(CitizenNotification?)> onChangedByUser = {};

  @override
  Future<List<CitizenNotification>> fetchMyNotifications({
    required String userId,
    int limit = 50,
  }) async =>
      serverRows.where((n) => n.recipientUserId == userId).toList();

  @override
  Future<void> markAsRead({
    required String notificationId,
    required String userId,
  }) async {
    markedReadIds.add(notificationId);
    for (var i = 0; i < serverRows.length; i++) {
      if (serverRows[i].id == notificationId &&
          serverRows[i].recipientUserId == userId) {
        serverRows[i] = serverRows[i].copyWith(isRead: true);
      }
    }
  }

  @override
  Future<void> registerDeviceToken({
    required String userId,
    required String fcmToken,
    required String platform,
    String? taluka,
  }) async {}

  @override
  void Function() subscribeToMyNotifications({
    required String userId,
    required void Function(CitizenNotification? incoming) onChanged,
    void Function()? onReconnected,
  }) {
    onChangedByUser[userId] = onChanged;
    if (onReconnected != null) {
      onReconnectedByUser[userId] = onReconnected;
    }
    return () {};
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  const khedUser = CitizenUser(
    id: 'cit-khed-1',
    fullName: 'Rohan Desai',
    email: 'rohan@example.com',
    phone: '9820011111',
    taluka: 'Khed',
    role: 'resident',
    emailConfirmed: true,
  );

  const chiplunUser = CitizenUser(
    id: 'cit-chiplun-1',
    fullName: 'Meera Joshi',
    email: 'meera@example.com',
    phone: '9820022222',
    taluka: 'Chiplun',
    role: 'resident',
    emailConfirmed: true,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Sleeping backend wakes up via exponential backoff and auto-refreshes cached UI', () async {
    final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
    final cache = DashboardCacheService(database: db);

    await cache.saveWeather(
      'Khed',
      TalukaWeather(
        taluka: 'Khed',
        lat: 17.72,
        long: 73.39,
        temperatureC: 25.0,
        humidityPercent: 90.0,
        rainfall24hMm: 10.0,
        windSpeedKmh: 8.0,
        observationTime: '2026-12-20T07:00',
        fetchedAt: DateTime(2026, 12, 20, 7, 0),
      ),
    );

    var backendAwake = false;
    final apiClient = MockClient((req) async {
      if (req.url.path == '/health') {
        if (!backendAwake) return http.Response('Sleeping', 503);
        return http.Response(jsonEncode({'status': 'online'}), 200);
      }
      if (req.url.path.startsWith('/dashboard/') ||
          req.url.path.startsWith('/weather/')) {
        if (!backendAwake) {
          throw TimeoutException('Render cold start');
        }
        final weatherPayload = {
          'taluka': 'Khed',
          'lat': 17.72,
          'long': 73.39,
          'current': {
            'temperature': 29.5,
            'humidity': 82.0,
            'rainfall_24h': 42.0,
            'wind_speed': 14.0,
            'time': '2026-12-20T07:30',
          },
          'forecast_72h': [],
        };
        if (req.url.path.startsWith('/weather/')) {
          return http.Response(jsonEncode(weatherPayload), 200);
        }
        return http.Response(
          jsonEncode({
            'taluka': 'Khed',
            'server_time': '2026-12-20T07:30:00+05:30',
            'weather': weatherPayload,
            'alerts': [],
            'district_alerts': [],
          }),
          200,
        );
      }
      return http.Response('{}', 200);
    });

    final connectivity = ConnectivityService(
      initialOnline: true,
      wakeUpBaseDelay: const Duration(milliseconds: 60),
      wakeUpMaxDelay: const Duration(milliseconds: 120),
      maxWakeUpAttempts: 4,
      reachabilityProbe: () async => backendAwake,
    );

    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        client: apiClient,
        baseUrl: 'https://test.sahaay.local',
        maxGetRetries: 0,
      ),
      locationService: _ConfigurableLocationService(
        const LocationFetchResult(status: LocationStateStatus.denied),
      ),
      cacheService: cache,
      connectivityService: connectivity,
    );
    provider.syncAuthenticatedUser(khedUser);

    // 1. Launch while Render sleeps -> cached data displayed immediately
    await provider.initializeDashboard();
    expect(provider.weatherState, DataLoadState.loaded);
    expect(provider.weather?.temperatureC, 25.0);
    expect(provider.weather?.isCached, isTrue);

    // 2. Backend wakes up -> connectivity wake-up probe detects online & refreshes UI
    backendAwake = true;
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(provider.weather?.temperatureC, 29.5);
    expect(provider.weather?.isCached, isFalse);

    provider.dispose();
  });

  test('GPS permission denied, disabled, and invalid (0,0) coordinates are rejected cleanly', () {
    const denied = LocationFetchResult(
      status: LocationStateStatus.denied,
      latitude: 17.72,
      longitude: 73.39,
    );
    const disabled = LocationFetchResult(
      status: LocationStateStatus.serviceDisabled,
    );
    const zeroCoords = LocationFetchResult(
      status: LocationStateStatus.granted,
      latitude: 0.0,
      longitude: 0.0,
    );
    const valid = LocationFetchResult(
      status: LocationStateStatus.granted,
      latitude: 17.7215,
      longitude: 73.3912,
      accuracyMeters: 12.0,
    );

    expect(denied.hasCoordinates, isFalse);
    expect(disabled.hasCoordinates, isFalse);
    expect(zeroCoords.hasCoordinates, isFalse);
    expect(valid.hasCoordinates, isTrue);
    expect(valid.isLowAccuracy, isFalse);
  });

  test('Double submit is blocked, failed insertion throws cleanly, and valid report keeps exact GPS coordinates', () async {
    final repo = _ControlledIncidentRepo(delayMs: 80);
    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
      locationService: _ConfigurableLocationService(
        const LocationFetchResult(
          status: LocationStateStatus.granted,
          // Deliberately different user current location
          latitude: 16.9900,
          longitude: 73.3000,
        ),
      ),
      cacheService: DashboardCacheService(
        database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
      ),
      incidentRepository: repo,
      enableAutoInit: false,
    );
    provider.syncAuthenticatedUser(khedUser);

    final photo = CapturedEvidencePhoto(
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      fileName: 'khed_flood.jpg',
      mimeType: 'image/jpeg',
      capturedAtUtc: DateTime.now().toUtc(),
      isGeoVerified: true,
      latitude: 17.72481,
      longitude: 73.39642,
      accuracyMeters: 7.5,
    );

    // Rapid double call -> second is rejected while first is in flight
    final f1 = provider.submitIncident(
      category: 'Flood',
      title: 'Chinchnaka Flood',
      description: 'Water crossing road',
      severity: 'High',
      taluka: 'Khed',
      location: 'Chinchnaka',
      evidencePhoto: photo,
    );
    final f2Expectation = expectLater(
      provider.submitIncident(
        category: 'Flood',
        title: 'Chinchnaka Flood',
        description: 'Water crossing road',
        severity: 'High',
        taluka: 'Khed',
        location: 'Chinchnaka',
        evidencePhoto: photo,
      ),
      throwsStateError,
    );

    final created = await f1;
    await f2Expectation;
    expect(repo.submitCount, 1);
    expect(created.latitude, closeTo(17.72481, 0.00001));
    expect(created.longitude, closeTo(73.39642, 0.00001));

    // Public map cache persists across restarts
    final savedPublic = await DashboardCacheService(
      database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
    ).loadPublicMapIncidents();
    // Same mock SharedPreferences persisted it!
    expect(savedPublic?.items.any((i) => i.id == created.id), isTrue);

    // Insertion failure does not crash and does not pollute public map
    repo.shouldFail = true;
    await expectLater(
      provider.submitIncident(
        category: 'Flood',
        title: 'Should Fail',
        description: 'Failure test',
        severity: 'High',
        taluka: 'Khed',
        location: 'Market',
        evidencePhoto: photo,
      ),
      throwsStateError,
    );
    expect(provider.publicMapIncidents.any((i) => i.title == 'Should Fail'), isFalse);

    provider.dispose();
  });

  test('Notifications isolate Khed vs Chiplun, persist across restart, and catch up after Realtime reconnect', () async {
    final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
    final cache = DashboardCacheService(database: db);
    final notifRepo = _FakeNotificationRepo();

    final khedNotif = CitizenNotification(
      id: 'notif-khed-1',
      incidentId: 'inc-khed-1',
      recipientUserId: khedUser.id,
      taluka: 'Khed',
      title: 'Flood Reported in Khed (Unverified)',
      message: 'Citizen Report – Unverified: Water rising near Chinchnaka.',
      incidentCategory: 'Flood',
      severity: 'High',
      latitude: 17.7248,
      longitude: 73.3964,
      createdAt: DateTime.now().toUtc(),
    );
    notifRepo.serverRows.add(khedNotif);

    final khedProvider = CitizenAppProvider(
      apiService: SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
      locationService: _ConfigurableLocationService(
        const LocationFetchResult(status: LocationStateStatus.denied),
      ),
      cacheService: cache,
      notificationRepository: notifRepo,
      enableAutoInit: false,
    );
    khedProvider.syncAuthenticatedUser(khedUser);
    await khedProvider.loadNotifications(force: true);

    expect(khedProvider.notifications.length, 1);
    expect(khedProvider.unreadNotificationCount, 1);

    // Chiplun user receives 0 Khed notifications
    final chiplunProvider = CitizenAppProvider(
      apiService: SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
      locationService: _ConfigurableLocationService(
        const LocationFetchResult(status: LocationStateStatus.denied),
      ),
      cacheService: cache,
      notificationRepository: notifRepo,
      enableAutoInit: false,
    );
    chiplunProvider.syncAuthenticatedUser(chiplunUser);
    await chiplunProvider.loadNotifications(force: true);
    expect(chiplunProvider.notifications, isEmpty);

    // Simulate missed notification during Realtime disconnect, then reconnect catch-up
    final missedNotif = CitizenNotification(
      id: 'notif-khed-2',
      incidentId: 'inc-khed-2',
      recipientUserId: khedUser.id,
      taluka: 'Khed',
      title: 'Flash Flood Reported in Khed (Unverified)',
      message: 'Water entering lanes.',
      incidentCategory: 'Flash Flood',
      severity: 'Critical',
      latitude: 17.7260,
      longitude: 73.3980,
      createdAt: DateTime.now().toUtc(),
    );
    notifRepo.serverRows.insert(0, missedNotif);
    notifRepo.onReconnectedByUser[khedUser.id]?.call();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(khedProvider.notifications.length, 2);

    // Verify persistence in SQLite/SharedPreferences cache after restart
    final cached = await cache.loadCitizenNotifications(khedUser.id);
    expect(cached?.items.length, 2);

    khedProvider.dispose();
    chiplunProvider.dispose();
  });

  testWidgets('Opening an incident notification marks it read and navigates to exact map marker', (tester) async {
    final repo = _ControlledIncidentRepo();
    final notifRepo = _FakeNotificationRepo();
    final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
    final cache = DashboardCacheService(database: db);

    final inc = IncidentReport(
      id: 'inc-nav-1',
      referenceId: 'INC-NAV-1',
      userId: khedUser.id,
      category: 'Flood',
      title: 'Chinchnaka Flood Marker',
      severity: 'High',
      taluka: 'Khed',
      locationNote: 'Chinchnaka',
      description: 'Road submerged near Chinchnaka',
      latitude: 17.7248,
      longitude: 73.3964,
      locationAccuracyMeters: 9.0,
      isGeoVerified: true,
      reportedAtLabel: 'Just now',
      status: 'community_reported',
      createdAt: DateTime.now().toUtc(),
    );
    repo.rows.add(inc);
    notifRepo.serverRows.add(
      CitizenNotification(
        id: 'notif-nav-1',
        incidentId: inc.id,
        recipientUserId: khedUser.id,
        taluka: 'Khed',
        title: 'Flood Reported in Khed (Unverified)',
        message: 'Citizen Report – Unverified near Chinchnaka.',
        incidentCategory: 'Flood',
        severity: 'High',
        latitude: 17.7248,
        longitude: 73.3964,
        createdAt: DateTime.now().toUtc(),
      ),
    );

    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
      locationService: _ConfigurableLocationService(
        const LocationFetchResult(status: LocationStateStatus.denied),
      ),
      cacheService: cache,
      incidentRepository: repo,
      notificationRepository: notifRepo,
      enableAutoInit: false,
    );
    provider.syncAuthenticatedUser(khedUser);
    await provider.loadPublicMapIncidents(force: true);
    await provider.loadNotifications(force: true);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DisasterAlertsScreen(embedded: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chinchnaka Flood Marker'), findsOneWidget);
    expect(find.text('Community Unverified'), findsOneWidget);
    await tester.tap(find.textContaining('View on Map'));
    await tester.pumpAndSettle();

    expect(notifRepo.markedReadIds, contains('notif-nav-1'));
    expect(provider.currentTabIndex, 1);
    expect(provider.focusedIncidentId, 'inc-nav-1');

    // Render DisasterMapScreen and verify it auto-opens the exact incident sheet
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DisasterMapScreen(embedded: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('17.72480°N, 73.39640°E'), findsOneWidget);
    expect(find.text('Road submerged near Chinchnaka'), findsOneWidget);

    provider.dispose();
  });

  testWidgets('Alert UI enforces reporter self-block, vote switching, threshold promotion, and clear counts', (tester) async {
    final repo = _ControlledIncidentRepo();
    final notifRepo = _FakeNotificationRepo();
    final cache = DashboardCacheService(
      database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
    );

    const reporter = CitizenUser(
      id: 'cit-reporter-1',
      fullName: 'Reporter',
      email: 'r@example.com',
      phone: '9820000001',
      taluka: 'Khed',
      role: 'resident',
      emailConfirmed: true,
    );

    final inc = IncidentReport(
      id: 'inc-verif-ui-1',
      referenceId: 'INC-UI-1',
      userId: reporter.id,
      category: 'Flood',
      title: 'Khed Bridge Flooding',
      severity: 'High',
      taluka: 'Khed',
      locationNote: 'Khed Bridge',
      description: 'Knee-deep water on bridge approach',
      latitude: 17.7248,
      longitude: 73.3964,
      isGeoVerified: true,
      reportedAtLabel: 'Just now',
      status: 'community_reported',
      communityVerificationStatus: 'community_unverified',
      confirmCount: 2,
      cannotConfirmCount: 0,
      inaccurateCount: 0,
      createdAt: DateTime.now().toUtc(),
    );
    repo.rows.add(inc);
    notifRepo.serverRows.add(
      CitizenNotification(
        id: 'notif-ui-1',
        incidentId: inc.id,
        recipientUserId: khedUser.id,
        taluka: 'Khed',
        title: 'Flood Reported in Khed (Unverified)',
        message: 'Knee-deep water on bridge approach',
        incidentCategory: 'Flood',
        severity: 'High',
        latitude: 17.7248,
        longitude: 73.3964,
        createdAt: DateTime.now().toUtc(),
      ),
    );

    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((req) async {
          if (req.url.path.endsWith('/confirm')) {
            return http.Response('Not found', 404);
          }
          return http.Response('{}', 200);
        }),
      ),
      locationService: _ConfigurableLocationService(
        const LocationFetchResult(status: LocationStateStatus.denied),
      ),
      cacheService: cache,
      incidentRepository: repo,
      notificationRepository: notifRepo,
      enableAutoInit: false,
    );

    // 1. Original reporter cannot confirm their own incident
    provider.syncAuthenticatedUser(reporter);
    await provider.loadPublicMapIncidents(force: true);
    await expectLater(
      provider.confirmPublicIncident(incidentId: inc.id, voteType: 'confirm'),
      throwsStateError,
    );

    // 2. Citizen B opens Alert UI, taps Cannot Confirm, then switches to Confirm Incident (hits threshold 3 -> Community Confirmed)
    provider.syncAuthenticatedUser(khedUser);
    await provider.loadNotifications(force: true);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DisasterAlertsScreen(embedded: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Community Unverified'), findsOneWidget);
    expect(find.text('Confirmed: 2/3'), findsOneWidget);
    expect(find.text('Cannot Confirm: 0'), findsOneWidget);
    expect(find.text('Incorrect: 0'), findsOneWidget);

    await tester.ensureVisible(find.text('Cannot Confirm'));
    await tester.tap(find.text('Cannot Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot Confirm: 1'), findsOneWidget);
    expect(find.text('Community Unverified'), findsOneWidget);

    await tester.ensureVisible(find.text('Confirm Incident'));
    await tester.tap(find.text('Confirm Incident'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot Confirm: 0'), findsOneWidget);
    expect(find.text('Confirmed: 3/3'), findsOneWidget);
    expect(find.text('Community Confirmed'), findsOneWidget);
    expect(find.text('Officially Verified'), findsNothing);

    provider.dispose();
  });
}
