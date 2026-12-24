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
import 'package:sahaay_citizen/core/logging/app_logger.dart';
import 'package:sahaay_citizen/core/offline/connectivity_service.dart';
import 'package:sahaay_citizen/core/offline/offline_database_service.dart';
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/incidents/data/repositories/incident_repository.dart';
import 'package:sahaay_citizen/features/incidents/screens/report_incident_screen.dart';
import 'package:sahaay_citizen/features/safe_zones/data/safe_zone_repository.dart';
import 'package:sahaay_citizen/models/incident_report_model.dart';
import 'package:sahaay_citizen/models/safe_zone_model.dart';
import 'package:sahaay_citizen/models/weather_model.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';
import 'package:sahaay_citizen/widgets/offline_sync_banner.dart';

final Uint8List _validPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

const _citizenUser = CitizenUser(
  id: 'stab-user-1',
  fullName: 'Ananya Kulkarni',
  email: 'ananya@example.com',
  phone: '9820012345',
  taluka: 'Chiplun',
  role: 'resident',
  emailConfirmed: true,
);

class _StubLocationService implements LocationService {
  _StubLocationService(this.result);
  LocationFetchResult result;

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

class _DelayedFakeCamera extends CameraCaptureService {
  CapturedEvidencePhoto? photoToReturn;
  Completer<CapturedEvidencePhoto>? refreshCompleter;
  CapturedEvidencePhoto? nextRefreshResult;
  int refreshCalls = 0;

  @override
  Future<CapturedEvidencePhoto?> captureIncidentPhoto() async => photoToReturn;

  @override
  Future<CapturedEvidencePhoto?> captureIncidentPhotoWithoutLocation() async =>
      photoToReturn;

  @override
  Future<CapturedEvidencePhoto> refreshGeoTag(
    CapturedEvidencePhoto photo,
  ) async {
    refreshCalls++;
    if (refreshCompleter != null) {
      return refreshCompleter!.future;
    }
    return nextRefreshResult ?? photo;
  }

  @override
  Future<CapturedEvidencePhoto?> pickLostFoundPhoto({
    required bool fromCamera,
  }) async =>
      null;
}

class _FailingSafeZoneRepo implements SafeZoneRepository {
  @override
  Future<List<SafeZone>> fetchActiveShelters({
    String? taluka,
    int limit = 100,
    int offset = 0,
  }) async {
    throw TimeoutException('Supabase timed out');
  }

  @override
  void Function() subscribeToUpdates(VoidCallback onChanged) => () {};
}

class _RecordingIncidentRepo implements IncidentRepository {
  bool throwPermanent = false;
  int submitCount = 0;
  CapturedEvidencePhoto? lastSubmittedPhoto;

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
    submitCount++;
    lastSubmittedPhoto = evidencePhoto;
    if (throwPermanent) {
      throw StateError('Upload failed: storage rejected request');
    }
    return IncidentReport(
      id: clientRequestId ?? 'inc-stab-$submitCount',
      referenceId: 'INC-STAB-$submitCount',
      userId: userId,
      category: category,
      title: title,
      severity: severity,
      taluka: taluka,
      locationNote: location,
      description: description,
      latitude: evidencePhoto.latitude,
      longitude: evidencePhoto.longitude,
      isGeoVerified: evidencePhoto.isGeoVerified,
      submittedBy: submittedBy,
      reportedAtLabel: 'Just now',
      status: 'pending_verification',
      createdAt: DateTime.now().toUtc(),
    );
  }

  @override
  void Function() subscribeToMyIncidents({
    required String userId,
    required VoidCallback onChanged,
  }) =>
      () {};
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLogger.testSink = null;
  });

  tearDown(() {
    AppLogger.testSink = null;
  });

  group('Diagnostic Logger Sanitization', () {
    test('Redacts tokens, passwords, emails, phones, and coordinates', () {
      final lines = <String>[];
      AppLogger.testSink = lines.add;

      AppLogger.warn('TEST', 'sample_event', {
        'accessToken': 'secret-jwt-token',
        'password': 'my-password',
        'email': 'citizen@example.com',
        'phone': '9876543210',
        'latitude': 17.53261,
        'longitude': 73.50821,
        'note': 'Bearer abc.def.ghi at 17.53261, 73.50821 for test@mail.com',
        'status': 503,
      });

      expect(lines, hasLength(1));
      final out = lines.single;
      expect(out, contains('status=503'));
      expect(out, isNot(contains('secret-jwt-token')));
      expect(out, isNot(contains('my-password')));
      expect(out, isNot(contains('citizen@example.com')));
      expect(out, isNot(contains('9876543210')));
      expect(out, isNot(contains('17.53261')));
      expect(out, isNot(contains('73.50821')));
      expect(out, isNot(contains('abc.def.ghi')));
      expect(out, isNot(contains('test@mail.com')));
      expect(out, contains('[REDACTED]'));
      expect(out, contains('[COORDS]'));
      expect(out, contains('[EMAIL]'));
    });
  });

  group('Backend Connectivity & Reconnection Stability', () {
    test('Single transient failure does not flip UI into reconnecting; repeated failures do and recover cleanly', () async {
      final completer = Completer<bool>();
      var probeCount = 0;

      final connectivity = ConnectivityService(
        initialOnline: true,
        backendFailureThreshold: 2,
        wakeUpBaseDelay: const Duration(milliseconds: 50),
        wakeUpMaxDelay: const Duration(milliseconds: 100),
        maxWakeUpAttempts: 3,
        minProbeInterval: const Duration(milliseconds: 10),
        reachabilityProbe: () {
          probeCount++;
          return completer.future;
        },
      );

      // Single failure while internet is strong keeps UI online (no false banner).
      connectivity.reportNetworkFailure();
      expect(connectivity.isOnline, isTrue);
      expect(connectivity.isReconnecting, isFalse);
      expect(connectivity.consecutiveBackendFailures, 1);
      // Coalesced single probe started in background.
      expect(probeCount, 1);

      // Simultaneous probe calls reuse the single in-flight probe (no duplicates!).
      final f1 = connectivity.probeBackendReachability(force: true);
      final f2 = connectivity.startBackgroundWakeUpProbe(force: true);
      expect(probeCount, 1);

      // Second consecutive failure crosses threshold -> honest reconnecting state.
      connectivity.reportNetworkFailure();
      expect(connectivity.isReconnecting, isTrue);
      expect(connectivity.backendAvailability, BackendAvailability.waking);

      // Backend recovers -> back to online cleanly.
      completer.complete(true);
      expect(await f1, isTrue);
      expect(await f2, isTrue);
      expect(connectivity.isOnline, isTrue);
      expect(connectivity.backendAvailability, BackendAvailability.available);
      expect(connectivity.consecutiveBackendFailures, 0);

      connectivity.dispose();
    });

    test('Exhausted wake-up probes transition banner to calm temporarily unavailable message', () async {
      final connectivity = ConnectivityService(
        initialOnline: true,
        wakeUpBaseDelay: const Duration(milliseconds: 20),
        wakeUpMaxDelay: const Duration(milliseconds: 40),
        maxWakeUpAttempts: 2,
        reachabilityProbe: () async => false,
      );

      await connectivity.startBackgroundWakeUpProbe(force: true);
      final deadline = DateTime.now().add(const Duration(seconds: 1));
      while (connectivity.backendAvailability != BackendAvailability.unavailable &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(connectivity.isReconnecting, isTrue);
      expect(connectivity.backendAvailability, BackendAvailability.unavailable);
      expect(connectivity.wakeUpAttempts, 2);
      connectivity.dispose();
    });

    test('Upstream Open-Meteo HTTP 200 unavailable does not mark backend disconnected', () async {
      final api = SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        maxGetRetries: 0,
        client: MockClient((req) async {
          if (req.url.path == '/all-talukas') {
            return http.Response(
              jsonEncode({
                'weather_status': 'unavailable',
                'upstream_error': 'Open-Meteo rate limit',
                'talukas': {},
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );

      try {
        await api.fetchAllTalukas(refresh: true);
        fail('Expected SahaayApiException');
      } on SahaayApiException catch (err) {
        expect(err.isNetworkError, isFalse);
      }
    });

    test('Supabase-only failure preserves cached state without triggering backend reconnecting banner', () async {
      final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
      final cache = DashboardCacheService(database: db);
      final connectivity = ConnectivityService(initialOnline: true);

      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
          client: MockClient((_) async => http.Response(jsonEncode({'status': 'online'}), 200)),
        ),
        locationService: _StubLocationService(
          const LocationFetchResult(status: LocationStateStatus.denied),
        ),
        cacheService: cache,
        connectivityService: connectivity,
        safeZoneRepository: _FailingSafeZoneRepo(),
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(_citizenUser);

      await provider.loadShelters(force: true);
      expect(provider.connectivity.isOnline, isTrue);
      expect(provider.connectivity.isReconnecting, isFalse);
      expect(provider.sheltersState, DataLoadState.error);

      provider.dispose();
    });

    test('Disposing provider and connectivity mid-probe causes zero exceptions', () async {
      final pendingProbe = Completer<bool>();
      final connectivity = ConnectivityService(
        initialOnline: true,
        reachabilityProbe: () => pendingProbe.future,
      );
      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
        locationService: _StubLocationService(
          const LocationFetchResult(status: LocationStateStatus.denied),
        ),
        cacheService: DashboardCacheService(
          database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
        ),
        connectivityService: connectivity,
        enableAutoInit: false,
      );

      final probeFuture = connectivity.startBackgroundWakeUpProbe(force: true);
      provider.dispose();
      pendingProbe.complete(false);
      await probeFuture;
    });

    testWidgets('OfflineSyncBanner displays calm unavailable state when backend wake-up is exhausted', (tester) async {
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
              onRetrySync: () {},
            ),
          ),
        ),
      );

      expect(
        find.text('Server temporarily unavailable • Cached data'),
        findsOneWidget,
      );
      expect(find.text('Sync'), findsOneWidget);
    });
  });

  group('GPS Validation, Camera Decoupling & Crash Safety', () {
    test('Rejects denied, deniedForever, serviceDisabled, null, NaN, infinite, and (0,0) coordinates', () {
      const cases = [
        LocationFetchResult(status: LocationStateStatus.denied, latitude: 17.5, longitude: 73.5),
        LocationFetchResult(status: LocationStateStatus.deniedForever, latitude: 17.5, longitude: 73.5),
        LocationFetchResult(status: LocationStateStatus.serviceDisabled, latitude: 17.5, longitude: 73.5),
        LocationFetchResult(status: LocationStateStatus.error, latitude: 17.5, longitude: 73.5),
        LocationFetchResult(status: LocationStateStatus.granted, latitude: null, longitude: 73.5),
        LocationFetchResult(status: LocationStateStatus.granted, latitude: 17.5, longitude: null),
        LocationFetchResult(status: LocationStateStatus.granted, latitude: double.nan, longitude: 73.5),
        LocationFetchResult(status: LocationStateStatus.granted, latitude: double.infinity, longitude: 73.5),
        LocationFetchResult(status: LocationStateStatus.granted, latitude: 0.0, longitude: 0.0),
        LocationFetchResult(status: LocationStateStatus.granted, latitude: 95.0, longitude: 73.5),
      ];
      for (final c in cases) {
        expect(c.hasCoordinates, isFalse);
      }

      const valid = LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: 17.5325,
        longitude: 73.5082,
        accuracyMeters: 9.0,
      );
      expect(valid.hasCoordinates, isTrue);
    });

    testWidgets('Camera photo survives GPS failure, supports Retry GPS and Submit Without GPS', (tester) async {
      final camera = _DelayedFakeCamera()
        ..photoToReturn = CapturedEvidencePhoto(
          bytes: _validPng,
          fileName: 'incident_photo.jpg',
          mimeType: 'image/png',
          capturedAtUtc: DateTime.utc(2026, 12, 23, 10, 0),
          isGeoVerified: false,
        )
        ..nextRefreshResult = CapturedEvidencePhoto(
          bytes: _validPng,
          fileName: 'incident_photo.jpg',
          mimeType: 'image/png',
          capturedAtUtc: DateTime.utc(2026, 12, 23, 10, 0),
          isGeoVerified: false,
          locationStatus: LocationStateStatus.serviceDisabled,
          locationWarning: 'Location services are disabled on this device.',
        );

      final repo = _RecordingIncidentRepo();
      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
        locationService: _StubLocationService(
          const LocationFetchResult(status: LocationStateStatus.serviceDisabled),
        ),
        cacheService: DashboardCacheService(
          database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
        ),
        incidentRepository: repo,
        cameraService: camera,
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(_citizenUser);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ReportIncidentScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Flood / Waterlogging'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Road washout');
      await tester.enterText(find.byType(TextFormField).at(1), 'Near bridge');
      await tester.enterText(find.byType(TextFormField).at(2), 'Edge collapsed after rain');

      await tester.ensureVisible(find.text('Capture Photo'));
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();

      // Photo is preserved and GPS failure is clearly indicated with recovery actions.
      expect(find.text('Not Geo-Verified'), findsOneWidget);
      expect(find.text('Retry GPS'), findsOneWidget);
      expect(find.text('Pick on Map'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Tapping Submit directly shows warning AND offers Submit Without GPS.
      final submitBtn = find.widgetWithText(FilledButton, 'Submit Report');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(repo.submitCount, 0);
      expect(find.text('Submit Without GPS'), findsOneWidget);

      // Retry GPS succeeds when GPS becomes available later!
      camera.nextRefreshResult = CapturedEvidencePhoto(
        bytes: _validPng,
        fileName: 'incident_photo.jpg',
        mimeType: 'image/png',
        capturedAtUtc: DateTime.utc(2026, 12, 23, 10, 0),
        isGeoVerified: true,
        latitude: 17.53261,
        longitude: 73.50821,
        accuracyMeters: 6.0,
        locationStatus: LocationStateStatus.granted,
      );
      await tester.ensureVisible(find.text('Retry GPS'));
      await tester.tap(find.text('Retry GPS'));
      await tester.pumpAndSettle();
      expect(find.text('Geo-Verified Evidence'), findsOneWidget);

      // Now submit succeeds with verified coordinates.
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(repo.submitCount, 1);
      expect(repo.lastSubmittedPhoto?.isGeoVerified, isTrue);

      provider.dispose();
    });

    testWidgets('Navigating away while GPS retrieval is running causes no exception', (tester) async {
      final gpsCompleter = Completer<CapturedEvidencePhoto>();
      final camera = _DelayedFakeCamera()
        ..photoToReturn = CapturedEvidencePhoto(
          bytes: _validPng,
          fileName: 'incident_photo.jpg',
          mimeType: 'image/png',
          capturedAtUtc: DateTime.utc(2026, 12, 23, 10, 0),
          isGeoVerified: false,
        )
        ..refreshCompleter = gpsCompleter;

      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
        locationService: _StubLocationService(
          const LocationFetchResult(status: LocationStateStatus.granted),
        ),
        cacheService: DashboardCacheService(
          database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
        ),
        incidentRepository: _RecordingIncidentRepo(),
        cameraService: camera,
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(_citizenUser);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ReportIncidentScreen(),
                    ),
                  ),
                  child: const Text('Open Report'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Report'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Flood / Waterlogging'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Capture Photo'));
      await tester.tap(find.text('Capture Photo'));
      await tester.pump();

      // Photo is already visible while GPS is still running in the background!
      expect(find.text('Acquiring GPS...'), findsOneWidget);

      // Navigate away BEFORE GPS completes.
      Navigator.of(tester.element(find.byType(ReportIncidentScreen))).pop();
      await tester.pumpAndSettle();

      // Complete GPS after screen is disposed — must NOT throw!
      gpsCompleter.complete(
        CapturedEvidencePhoto(
          bytes: _validPng,
          fileName: 'incident_photo.jpg',
          mimeType: 'image/png',
          capturedAtUtc: DateTime.utc(2026, 12, 23, 10, 0),
          isGeoVerified: true,
          latitude: 17.5325,
          longitude: 73.5082,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      provider.dispose();
    });

    testWidgets('Photo and form fields are preserved when backend upload fails', (tester) async {
      final camera = _DelayedFakeCamera()
        ..photoToReturn = CapturedEvidencePhoto(
          bytes: _validPng,
          fileName: 'incident_photo.jpg',
          mimeType: 'image/png',
          capturedAtUtc: DateTime.utc(2026, 12, 23, 10, 0),
          isGeoVerified: true,
          latitude: 17.5325,
          longitude: 73.5082,
          accuracyMeters: 8.0,
        );
      final repo = _RecordingIncidentRepo()..throwPermanent = true;

      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
        locationService: _StubLocationService(
          const LocationFetchResult(status: LocationStateStatus.granted),
        ),
        cacheService: DashboardCacheService(
          database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
        ),
        incidentRepository: repo,
        cameraService: camera,
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(_citizenUser);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ReportIncidentScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Flood / Waterlogging'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Drain overflow');
      await tester.enterText(find.byType(TextFormField).at(1), 'Market road');
      await tester.enterText(find.byType(TextFormField).at(2), 'Water blocking curb');

      await tester.ensureVisible(find.text('Capture Photo'));
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();

      final submitBtn = find.widgetWithText(FilledButton, 'Submit Report');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(repo.submitCount, 1);
      // Error surfaced cleanly, AND photo + title are preserved!
      expect(find.textContaining('storage rejected request'), findsOneWidget);
      expect(find.text('Geo-Verified Evidence'), findsOneWidget);
      expect(find.text('Drain overflow'), findsOneWidget);

      provider.dispose();
    });

    test('Submitting without GPS preserves null coords and keeps isGeoVerified false', () async {
      final repo = _RecordingIncidentRepo();
      final provider = CitizenAppProvider(
        apiService: SahaayApiService(
          baseUrl: 'https://test.sahaay.local',
          maxGetRetries: 0,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
        locationService: _StubLocationService(
          const LocationFetchResult(status: LocationStateStatus.denied),
        ),
        cacheService: DashboardCacheService(
          database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
        ),
        incidentRepository: repo,
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(_citizenUser);

      final photoNoGps = CapturedEvidencePhoto(
        bytes: _validPng,
        fileName: 'incident_photo.jpg',
        mimeType: 'image/png',
        capturedAtUtc: DateTime.utc(2026, 12, 23, 10, 0),
        isGeoVerified: false,
        locationStatus: LocationStateStatus.denied,
      );

      // Default strict mode still blocks unverified submission.
      expect(
        () => provider.submitIncident(
          category: 'Potholes',
          title: 'Deep pothole',
          description: 'Needs patch',
          severity: 'Moderate',
          taluka: 'Chiplun',
          location: 'Ward 4',
          evidencePhoto: photoNoGps,
        ),
        throwsStateError,
      );

      // Explicit fallback mode allows submission without faking GPS verification.
      final created = await provider.submitIncident(
        category: 'Potholes',
        title: 'Deep pothole',
        description: 'Needs patch',
        severity: 'Moderate',
        taluka: 'Chiplun',
        location: 'Ward 4',
        evidencePhoto: photoNoGps,
        allowWithoutGeoVerification: true,
      );
      expect(created.latitude, isNull);
      expect(created.longitude, isNull);
      expect(created.isGeoVerified, isFalse);

      // Also verify cached weather survives backend outage.
      final cache = DashboardCacheService(
        database: OfflineDatabaseService(backend: FallbackOfflineStorageBackend()),
      );
      await cache.saveWeather(
        'Chiplun',
        TalukaWeather(
          taluka: 'Chiplun',
          lat: 17.53,
          long: 73.52,
          temperatureC: 28.0,
          humidityPercent: 75.0,
          rainfall24hMm: 5.0,
          windSpeedKmh: 10.0,
          observationTime: '2026-12-23T10:00',
          fetchedAt: DateTime(2026, 12, 23, 10, 0),
        ),
      );
      final restored = await cache.loadWeather('Chiplun');
      expect(restored?.temperatureC, 28.0);

      provider.dispose();
    });
  });
}
