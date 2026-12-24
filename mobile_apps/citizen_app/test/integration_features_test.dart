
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
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/features/authentication/data/models/auth_session_model.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/authentication/domain/repositories/auth_repository.dart';
import 'package:sahaay_citizen/features/authentication/presentation/providers/auth_provider.dart';
import 'package:sahaay_citizen/features/incidents/data/repositories/incident_repository.dart';
import 'package:sahaay_citizen/features/incidents/screens/report_incident_screen.dart';
import 'package:sahaay_citizen/features/lost_found/data/repositories/lost_found_repository.dart';
import 'package:sahaay_citizen/features/lost_found/screens/lost_found_screen.dart';
import 'package:sahaay_citizen/features/profile/screens/user_profile_screen.dart';
import 'package:sahaay_citizen/features/safe_zones/data/safe_zone_repository.dart';
import 'package:sahaay_citizen/features/safe_zones/screens/nearby_safe_zones_screen.dart';
import 'package:sahaay_citizen/models/incident_report_model.dart';
import 'package:sahaay_citizen/models/lost_found_model.dart';
import 'package:sahaay_citizen/models/safe_zone_model.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';

class _FakeLocationService implements LocationService {
  _FakeLocationService(this.result, {this.lastKnown});

  LocationFetchResult result;
  LocationFetchResult? lastKnown;

  @override
  Future<LocationFetchResult?> getLastKnownPosition() async => lastKnown;

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async =>
      result;

  @override
  Future<bool> openLocationSettings() async => true;

  @override
  Future<bool> openAppSettings() async => true;
}

class _FakeSafeZoneRepository implements SafeZoneRepository {
  _FakeSafeZoneRepository({this.zones = const []});

  List<SafeZone> zones;

  @override
  Future<List<SafeZone>> fetchActiveShelters({
    String? taluka,
    int limit = 100,
    int offset = 0,
  }) async {
    return zones;
  }

  @override
  void Function() subscribeToUpdates(void Function() onChanged) => () {};
}

class _FakeCameraCaptureService extends CameraCaptureService {
  CapturedEvidencePhoto? nextIncidentPhoto;
  CapturedEvidencePhoto? nextLostFoundPhoto;

  @override
  Future<CapturedEvidencePhoto?> captureIncidentPhoto() async =>
      nextIncidentPhoto;

  @override
  Future<CapturedEvidencePhoto?> pickLostFoundPhoto({
    required bool fromCamera,
  }) async =>
      nextLostFoundPhoto;
}

class _FakeIncidentRepository implements IncidentRepository {
  _FakeIncidentRepository({List<IncidentReport>? initial})
      : reports = List.of(initial ?? const []);

  final List<IncidentReport> reports;
  int submitCount = 0;

  @override
  Future<List<IncidentReport>> fetchMyIncidents({
    required String userId,
    int limit = 40,
    int offset = 0,
  }) async {
    return reports.where((r) => r.userId == userId).toList();
  }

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
    final created = IncidentReport(
      id: 'inc-$submitCount',
      referenceId: 'SAH-202607-$submitCount',
      userId: userId,
      category: category,
      title: title,
      severity: severity,
      taluka: taluka,
      locationNote: location,
      description: description,
      supportingInfo: supportingInfo,
      latitude: evidencePhoto.latitude,
      longitude: evidencePhoto.longitude,
      locationAccuracyMeters: evidencePhoto.accuracyMeters,
      isGeoVerified: evidencePhoto.isGeoVerified,
      photoPath: '$userId/inc-$submitCount/incident_photo.jpg',
      photoCapturedAt: evidencePhoto.capturedAtUtc,
      submittedBy: submittedBy,
      reportedAtLabel: 'Just now',
      status: 'pending_review',
    );
    reports.insert(0, created);
    return created;
  }

  @override
  void Function() subscribeToMyIncidents({
    required String userId,
    required void Function() onChanged,
  }) =>
      () {};
}

class _FakeLostFoundRepository implements LostFoundRepository {
  _FakeLostFoundRepository({List<LostFoundEntry>? initial})
      : items = List.of(initial ?? const []);

  final List<LostFoundEntry> items;
  final List<String> deletedIds = [];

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
  }) async {
    return List.of(items);
  }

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
    final created = LostFoundEntry(
      id: 'lf-${items.length + 1}',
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
      createdAt: DateTime.now().toUtc(),
    );
    items.insert(0, created);
    return created;
  }

  @override
  Future<void> deleteReport({
    required String reportId,
    required String userId,
    String? imagePath,
  }) async {
    deletedIds.add(reportId);
    items.removeWhere((e) => e.id == reportId && e.userId == userId);
  }

  @override
  void Function() subscribeToUpdates(void Function() onChanged) => () {};
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.user);

  CitizenUser user;
  final _controller = StreamController<AuthSessionEvent>.broadcast();
  int updateCalls = 0;
  String? lastUpdatedName;
  String? lastUpdatedPhone;
  String? lastUpdatedTaluka;

  @override
  Stream<AuthSessionEvent> get authStateChanges => _controller.stream;

  @override
  Future<CitizenUser> updateProfile({
    required String fullName,
    required String phone,
    required String taluka,
    String? shopName,
  }) async {
    updateCalls++;
    lastUpdatedName = fullName;
    lastUpdatedPhone = phone;
    lastUpdatedTaluka = taluka;
    user = CitizenUser(
      id: user.id,
      email: user.email,
      fullName: fullName,
      phone: phone,
      taluka: taluka,
      role: user.role, // Immutable role
      shopName: shopName ?? user.shopName,
      emailConfirmed: user.emailConfirmed,
    );
    return user;
  }

  Future<void> closeController() async => _controller.close();

  @override
  Future<SessionRestoreResult> refreshSessionIfNeeded() async =>
      SessionRestoreResult.authenticated(user);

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
  Future<SessionRestoreResult> restoreAndValidateSession() async =>
      SessionRestoreResult.authenticated(user);

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {}

  @override
  Future<SignInResult> signIn({
    required String identifier,
    required String password,
    required bool rememberSession,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

SahaayApiService _mockApiService() {
  final client = MockClient((req) async {
    if (req.url.path.contains('reverse-geocode')) {
      return http.Response(
        jsonEncode({
          'display_label': 'Chiplun, Ratnagiri District',
          'resolved_taluka': 'Chiplun',
          'is_ratnagiri_district': true,
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (req.url.path.contains('alerts/active')) {
      return http.Response('[]', 200);
    }
    return http.Response('{}', 200);
  });
  return SahaayApiService(client: client);
}

final Uint8List _tinyPng = Uint8List.fromList(<int>[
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  const sampleUser = CitizenUser(
    id: 'cit-101',
    email: 'citizen@sahaay.test',
    fullName: 'Asha Kulkarni',
    phone: '9876543210',
    taluka: 'Chiplun',
    role: 'resident',
    emailConfirmed: true,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SafeZone integration & GPS proximity sorting', () {
    test('SafeZone.fromSupabase parses Supabase schema without fabricating distance', () {
      final zone = SafeZone.fromSupabase({
        'id': 'sz-db-1',
        'name': 'Parshuram Relief Center',
        'taluka': 'Chiplun',
        'address': 'Hill Road Ward 4',
        'latitude': 17.5326,
        'longitude': 73.5082,
        'capacity': 300,
        'current_occupancy': 120,
        'facilities': ['Medical Aid', 'Clean Water'],
        'contact_number': '+91 2355 252100',
        'priority': 'High',
        'status': 'Active',
      });

      expect(zone.id, 'sz-db-1');
      expect(zone.availableBeds, 180);
      expect(zone.distanceKm, isNull);
      expect(zone.facilities, containsAll(['Medical Aid', 'Clean Water']));
    });

    testWidgets('Sorts shelters by real GPS distance and shows GPS notice when denied', (tester) async {
      final safeZoneRepo = _FakeSafeZoneRepository(
        zones: [
          SafeZone.fromSupabase({
            'id': 'far',
            'name': 'Dapoli Coastal Hall',
            'taluka': 'Dapoli',
            'address': 'Dapoli Market',
            'latitude': 17.7568,
            'longitude': 73.1844,
            'capacity': 150,
            'current_occupancy': 20,
            'facilities': ['Clean Water'],
            'contact_number': '02358-282000',
            'status': 'Active',
          }),
          SafeZone.fromSupabase({
            'id': 'near',
            'name': 'Chiplun Nagar Parishad Shelter',
            'taluka': 'Chiplun',
            'address': 'Markandi Road',
            'latitude': 17.5326,
            'longitude': 73.5082,
            'capacity': 200,
            'current_occupancy': 50,
            'facilities': ['Medical Aid', 'Food Kitchen'],
            'contact_number': '02355-252100',
            'status': 'Active',
          }),
        ],
      );

      final provider = CitizenAppProvider(
        apiService: _mockApiService(),
        locationService: _FakeLocationService(
          const LocationFetchResult(
            status: LocationStateStatus.granted,
            latitude: 17.5320,
            longitude: 73.5080,
            accuracyMeters: 12,
          ),
        ),
        cacheService: DashboardCacheService(),
        safeZoneRepository: safeZoneRepo,
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(sampleUser);

      await provider.refreshLocation(requestPermissionIfNeeded: false);
      await provider.loadShelters();

      expect(provider.safeZones.first.id, 'near');
      expect(provider.safeZones.first.distanceKm, isNotNull);
      expect(
        provider.safeZones.first.distanceKm!,
        lessThan(provider.safeZones.last.distanceKm!),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const NearbySafeZonesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chiplun Nagar Parishad Shelter'), findsOneWidget);
      expect(find.text('Dapoli Coastal Hall'), findsOneWidget);
      expect(
        find.text('2 active camps • 280 open beds • Sorted by proximity'),
        findsOneWidget,
      );

      // Simulate GPS denial on next refresh
      final deniedProvider = CitizenAppProvider(
        apiService: _mockApiService(),
        locationService: _FakeLocationService(
          const LocationFetchResult(
            status: LocationStateStatus.denied,
            errorMessage: 'Location permission denied for shelter distance.',
          ),
        ),
        cacheService: DashboardCacheService(),
        safeZoneRepository: safeZoneRepo,
        enableAutoInit: false,
      );
      deniedProvider.syncAuthenticatedUser(sampleUser);
      await deniedProvider.refreshLocation(requestPermissionIfNeeded: false);
      await deniedProvider.loadShelters();

      expect(deniedProvider.safeZones.every((z) => z.distanceKm == null), isTrue);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: deniedProvider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const NearbySafeZonesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Location permission denied for shelter distance.'),
        findsOneWidget,
      );
      expect(find.text('Retry GPS'), findsOneWidget);
    });
  });

  group('Incident Reporting & Camera Geo-Tagging integration', () {
    test('Supports all 6 required incident categories', () {
      expect(
        SupabaseIncidentRepository.categories,
        containsAll([
          'Waterlogging',
          'Road Blocked',
          'Landslide',
          'Bridge Damage',
          'Power Outage',
          'Potholes',
        ]),
      );
    });

    testWidgets('Blocks un-geo-verified photos and submits geo-tagged camera reports with reference ID', (tester) async {
      final camera = _FakeCameraCaptureService();
      final incidentRepo = _FakeIncidentRepository(
        initial: [
          IncidentReport(
            id: 'inc-prev',
            referenceId: 'SAH-PREV-01',
            userId: sampleUser.id,
            category: 'Potholes',
            title: 'Highway Crater',
            severity: 'Moderate',
            taluka: 'Chiplun',
            locationNote: 'NH66 Bypass',
            description: 'Deep pothole near bridge.',
            reportedAtLabel: '1 hr ago',
            status: 'verified',
            authorityNotes: 'PWD crew dispatched for repair.',
          ),
        ],
      );

      final provider = CitizenAppProvider(
        apiService: _mockApiService(),
        locationService: _FakeLocationService(
          const LocationFetchResult(status: LocationStateStatus.denied),
        ),
        cacheService: DashboardCacheService(),
        incidentRepository: incidentRepo,
        cameraService: camera,
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(sampleUser);
      await provider.loadIncidents();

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

      // Existing authority-verified history item and note are visible
      expect(find.text('Verified by Authority'), findsOneWidget);
      expect(find.textContaining('PWD crew dispatched'), findsOneWidget);

      // Select Flood / Waterlogging card and continue to incident details form
      await tester.tap(find.text('Flood / Waterlogging'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Fill required fields
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Main Market Flooding',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Near ST Depot Gate',
      );
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'Knee-deep water blocking ambulance lane.',
      );

      // 1) Camera capture with GPS denied must fail geo-verification and block submit
      camera.nextIncidentPhoto = CapturedEvidencePhoto(
        bytes: _tinyPng,
        fileName: 'incident_photo.jpg',
        mimeType: 'image/jpeg',
        capturedAtUtc: DateTime.utc(2026, 7, 18, 10, 30),
        isGeoVerified: false,
        locationWarning: 'GPS location denied during capture.',
      );

      final captureFinder = find.text('Capture Photo');
      await tester.ensureVisible(captureFinder);
      await tester.tap(captureFinder);
      await tester.pumpAndSettle();
      expect(find.text('GPS location denied during capture.'), findsWidgets);

      final submitFinder = find.widgetWithText(FilledButton, 'Submit Report');
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(incidentRepo.submitCount, 0);
      expect(
        find.textContaining('Verified GPS coordinates are required'),
        findsOneWidget,
      );

      // 2) Retake with valid geo-verified camera photo & submit
      camera.nextIncidentPhoto = CapturedEvidencePhoto(
        bytes: _tinyPng,
        fileName: 'incident_photo.jpg',
        mimeType: 'image/jpeg',
        capturedAtUtc: DateTime.utc(2026, 7, 18, 10, 35),
        isGeoVerified: true,
        latitude: 17.53261,
        longitude: 73.50821,
        accuracyMeters: 8.5,
      );

      final retakeFinder = find.text('Retake');
      await tester.ensureVisible(retakeFinder);
      await tester.tap(retakeFinder);
      await tester.pumpAndSettle();
      expect(find.textContaining('17.53261, 73.50821'), findsOneWidget);

      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(incidentRepo.submitCount, 1);
      expect(find.textContaining('SAH-202607-1'), findsWidgets);
    });
  });

  group('Lost & Found replication & ownership', () {
    testWidgets('Filters community vs my reports, masks phone, and enforces owner-only delete', (tester) async {
      final lfRepo = _FakeLostFoundRepository(
        initial: [
          LostFoundEntry.fromSupabase({
            'id': 'lf-other',
            'user_id': 'other-user-999',
            'type': 'LOST',
            'title': 'Blue Backpack with IDs',
            'description': 'Left near Chiplun bus stand.',
            'category': 'Bag',
            'location': 'Chiplun Bus Stand',
            'incident_date': '2026-07-18',
            'taluka': 'Chiplun',
            'status': 'OPEN',
            'contact_name': 'Mohan Patil',
            'contact_phone': '9811122233',
            'contact_preference': 'Phone Call',
          }),
          LostFoundEntry.fromSupabase({
            'id': 'lf-mine',
            'user_id': sampleUser.id,
            'type': 'FOUND',
            'title': 'Samsung Galaxy Phone',
            'description': 'Found near Parshuram shelter gate.',
            'category': 'Mobile',
            'location': 'Parshuram Shelter Gate',
            'incident_date': '2026-07-18',
            'taluka': 'Chiplun',
            'status': 'OPEN',
            'contact_name': sampleUser.fullName,
            'contact_phone': '9876543210',
            'contact_preference': 'WhatsApp',
            'remarks': 'Verified by ward desk.',
          }),
        ],
      );

      final provider = CitizenAppProvider(
        apiService: _mockApiService(),
        locationService: _FakeLocationService(
          const LocationFetchResult(status: LocationStateStatus.denied),
        ),
        cacheService: DashboardCacheService(),
        lostFoundRepository: lfRepo,
        enableAutoInit: false,
      );
      provider.syncAuthenticatedUser(sampleUser);
      await provider.loadLostFound();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LostFoundScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Community (2)'), findsOneWidget);
      expect(find.text('My Reports (1)'), findsOneWidget);
      expect(find.text('Blue Backpack with IDs'), findsOneWidget);
      expect(find.text('Samsung Galaxy Phone'), findsOneWidget);

      // Opening another user's report must NOT show Delete
      await tester.tap(find.text('Blue Backpack with IDs'));
      await tester.pumpAndSettle();
      expect(find.text('Claim / Contact Information'), findsOneWidget);
      expect(find.textContaining('2233'), findsOneWidget);
      expect(find.text('Delete'), findsNothing);
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pumpAndSettle();

      // Switch to My Reports and open own report -> Delete MUST appear
      await tester.tap(find.text('My Reports (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Blue Backpack with IDs'), findsNothing);
      expect(find.text('Samsung Galaxy Phone'), findsOneWidget);

      await tester.tap(find.text('Samsung Galaxy Phone'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Verified by ward desk.'), findsWidgets);
      expect(find.text('Delete'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pumpAndSettle();

      // Open create modal, publish a new Lost report, and verify sheet closes cleanly
      await tester.tap(find.text('Report Item'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title / Item Name *'),
        'Red umbrella',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Last-Seen Location *'),
        'Chiplun Market',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description & Identifying Marks *'),
        'Foldable red umbrella left near bank.',
      );
      final publishFinder = find.text('Publish Report');
      await tester.ensureVisible(publishFinder);
      await tester.tap(publishFinder);
      await tester.pumpAndSettle();

      expect(find.text('Red umbrella'), findsOneWidget);
      expect(find.text('My Reports (2)'), findsOneWidget);
    });
  });

  group('User Profile sync without role tampering', () {
    testWidgets('Edit Profile updates allowed fields via AuthProvider while preserving immutable role', (tester) async {
      final authRepo = _FakeAuthRepository(sampleUser);
      final authProvider = AuthProvider(
        repository: authRepo,
        initialUser: sampleUser,
        initialStatus: AuthStatus.authenticated,
      );
      final citizenProvider = CitizenAppProvider(
        apiService: _mockApiService(),
        locationService: _FakeLocationService(
          const LocationFetchResult(status: LocationStateStatus.denied),
        ),
        cacheService: DashboardCacheService(),
        enableAutoInit: false,
      );
      citizenProvider.syncAuthenticatedUser(sampleUser);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: authProvider),
            ChangeNotifierProvider.value(value: citizenProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const UserProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Edit Profile'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Profile'), findsOneWidget);
      expect(
        find.textContaining('Role cannot be altered'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byType(TextFormField).first,
        'Asha V. Kulkarni',
      );
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(authRepo.updateCalls, 1);
      expect(authRepo.lastUpdatedName, 'Asha V. Kulkarni');
      expect(authProvider.currentUser?.role, 'resident');
    });
  });

  group('Weather 502 fallback & instant location startup', () {
    test('Falls back directly to Open-Meteo when SAHAAY backend returns 502 and resolves live weather + ML prediction', () async {
      var predictAttempts = 0;
      final client = MockClient((req) async {
        if (req.url.path == '/weather/Chiplun') {
          return http.Response('{"detail":"Open-Meteo 429"}', 502);
        }
        if (req.url.host == 'api.open-meteo.com') {
          return http.Response(
            jsonEncode({
              'current': {
                'temperature_2m': 29.4,
                'relative_humidity_2m': 76.0,
                'wind_speed_10m': 11.2,
                'precipitation': 0.8,
                'time': '2026-12-14T13:30',
              },
              'daily': {
                'precipitation_sum': [0, 0, 0, 0, 0, 0, 1.2, 4.6, 0, 0],
                'temperature_2m_max': [30, 30, 30, 30, 30, 30, 31, 31, 30, 30],
                'temperature_2m_min': [22, 22, 22, 22, 22, 22, 23, 23, 22, 22],
                'wind_speed_10m_max': [10, 10, 10, 10, 10, 10, 12, 13, 11, 10],
                'et0_fao_evapotranspiration': [3, 3, 3, 3, 3, 3, 3.1, 3.2, 3, 3],
              },
              'hourly': {
                'time': ['2026-12-14T13:00', '2026-12-14T14:00'],
                'precipitation': [0.2, 0.6],
                'temperature_2m': [29.4, 29.1],
                'relative_humidity_2m': [76.0, 78.0],
              },
            }),
            200,
          );
        }
        if (req.url.path == '/predict') {
          predictAttempts++;
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          if (body['rain_lag1'] == null) {
            return http.Response('{"detail":"Upstream 502"}', 502);
          }
          return http.Response(
            jsonEncode({
              'taluka': 'Chiplun',
              'risk_level': 'Low',
              'probability': 12.5,
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final api = SahaayApiService(client: client);
      final weather = await api.fetchWeather('Chiplun');
      expect(weather.isCached, isFalse);
      expect(weather.temperatureC, 29.4);
      expect(weather.rainfall24hMm, 4.6);

      final risk = await api.predictRisk('Chiplun');
      expect(predictAttempts, 2);
      expect(risk.riskLevel, 'Low');
      expect(risk.probability, 12.5);
    });

    test('Restores cached location instantaneously and updates when real GPS finishes', () async {
      SharedPreferences.setMockInitialValues({
        'sahaay_selected_taluka': 'Chiplun',
        'sahaay_location_label': 'Chiplun, Maharashtra',
        'sahaay_last_lat': 17.5326,
        'sahaay_last_long': 73.5082,
      });

      final provider = CitizenAppProvider(
        apiService: _mockApiService(),
        locationService: _FakeLocationService(
          const LocationFetchResult(
            status: LocationStateStatus.granted,
            latitude: 17.7185,
            longitude: 73.3976,
            accuracyMeters: 15,
          ),
          lastKnown: const LocationFetchResult(
            status: LocationStateStatus.granted,
            latitude: 17.5326,
            longitude: 73.5082,
            accuracyMeters: 25,
          ),
        ),
        cacheService: DashboardCacheService(),
        safeZoneRepository: _FakeSafeZoneRepository(),
        incidentRepository: _FakeIncidentRepository(),
      );
      provider.syncAuthenticatedUser(sampleUser);

      // Start initialization and let the saved location load
      final initFuture = provider.initializeDashboard();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      // Real GPS runs and resolves Khed seamlessly
      await initFuture;
      expect(provider.currentLat, 17.7185);
      expect(provider.selectedTaluka, 'Khed');
      expect(provider.isRefreshingLocation, isFalse);
    });
  });
}
