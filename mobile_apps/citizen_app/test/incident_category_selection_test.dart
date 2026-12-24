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
import 'package:sahaay_citizen/core/theme/app_colors.dart';
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/incidents/data/repositories/incident_repository.dart';
import 'package:sahaay_citizen/features/incidents/models/incident_category_option.dart';
import 'package:sahaay_citizen/features/incidents/screens/report_incident_screen.dart';
import 'package:sahaay_citizen/models/incident_report_model.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';

final Uint8List _testPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+X2Z0AAAAASUVORK5CYII=',
);

class _FakeLocationService implements LocationService {
  @override
  Future<LocationFetchResult?> getLastKnownPosition() async => null;

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async =>
      const LocationFetchResult(status: LocationStateStatus.granted);

  @override
  Future<bool> openLocationSettings() async => true;

  @override
  Future<bool> openAppSettings() async => true;
}

class _FakeCameraService implements CameraCaptureService {
  CapturedEvidencePhoto? photoToReturn;

  @override
  Future<CapturedEvidencePhoto?> captureIncidentPhoto() async => photoToReturn;

  @override
  Future<CapturedEvidencePhoto?> captureIncidentPhotoWithoutLocation() async =>
      photoToReturn;

  @override
  Future<CapturedEvidencePhoto?> pickLostFoundPhoto({
    required bool fromCamera,
  }) async =>
      photoToReturn;

  @override
  Future<CapturedEvidencePhoto?> recoverLostIncidentPhoto() async => null;

  @override
  Future<CapturedEvidencePhoto> refreshGeoTag(
    CapturedEvidencePhoto photo,
  ) async =>
      photo;
}

class _RecordingRiskRepo
    implements IncidentRepository, RiskWorkflowIncidentRepository {
  final List<IncidentReport> reports = [];
  final List<Map<String, dynamic>> submissions = [];

  @override
  Future<List<IncidentReport>> fetchMyIncidents({
    required String userId,
    int limit = 40,
    int offset = 0,
  }) async =>
      reports.where((r) => r.userId == userId).toList();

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
    submissions.add({
      'category': category,
      'title': title,
      'description': description,
      'severity': severity,
      'taluka': taluka,
      'location': location,
      'supportingInfo': supportingInfo,
      'lat': evidencePhoto.latitude,
      'lng': evidencePhoto.longitude,
      'isGeoVerified': evidencePhoto.isGeoVerified,
    });
    final isWaterloggingHigh =
        category == 'Waterlogging' && (severity == 'High' || severity == 'Critical');
    final isCritical =
        SupabaseIncidentRepository.criticalDisasterCategories.contains(category) ||
            isWaterloggingHigh;
    final created = IncidentReport(
      id: 'inc-${reports.length + 1}',
      referenceId: 'SAH-CARD-${reports.length + 1}',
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
      isGeoVerified: evidencePhoto.isGeoVerified,
      submittedBy: submittedBy,
      reportedAtLabel: 'Just now',
      status: isCritical ? 'community_reported' : 'pending_verification',
      riskClassification:
          isCritical ? 'critical_disaster' : 'general_infrastructure',
      threatToSafety: isCritical,
      immediatePublicAwareness: isCritical,
      createdAt: DateTime.now().toUtc(),
    );
    reports.insert(0, created);
    return created;
  }

  @override
  Future<List<IncidentReport>> fetchPublicMapIncidents({
    String? taluka,
    int limit = 60,
  }) async =>
      reports.where((r) => r.isPublicMapVisible).toList();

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
    required void Function() onChanged,
  }) =>
      () {};

  @override
  void Function() subscribeToPublicMapIncidents({
    required void Function() onChanged,
  }) =>
      () {};
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  const user = CitizenUser(
    id: 'cit-card-1',
    fullName: 'Meera Joshi',
    email: 'meera@example.com',
    phone: '9876543210',
    taluka: 'Chiplun',
    role: 'Resident',
  );

  CapturedEvidencePhoto verifiedPhoto() => CapturedEvidencePhoto(
        bytes: _testPng,
        fileName: 'evidence.jpg',
        mimeType: 'image/png',
        capturedAtUtc: DateTime.utc(2026, 12, 23, 17, 0),
        isGeoVerified: true,
        latitude: 17.53261,
        longitude: 73.50821,
        accuracyMeters: 6.5,
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  CitizenAppProvider makeProvider(
    _RecordingRiskRepo repo,
    _FakeCameraService camera,
  ) {
    final provider = CitizenAppProvider(
      apiService: SahaayApiService(
        baseUrl: 'http://127.0.0.1:8000',
        maxGetRetries: 0,
        client: MockClient((_) async => http.Response(jsonEncode({'ok': true}), 200)),
      ),
      locationService: _FakeLocationService(),
      cacheService: DashboardCacheService(),
      incidentRepository: repo,
      cameraService: camera,
      enableAutoInit: false,
    );
    provider.syncAuthenticatedUser(user);
    return provider;
  }

  test('All 8 category cards map exclusively to valid backend categories', () {
    expect(IncidentCategoryOption.all.length, 8);
    expect(
      IncidentCategoryOption.all.map((e) => e.label).toList(),
      const [
        'Flood / Waterlogging',
        'Landslide',
        'Earthquake',
        'Cyclone / Storm',
        'Fire',
        'Road Accident',
        'Medical Emergency',
        'Other Incident',
      ],
    );
    for (final option in IncidentCategoryOption.all) {
      expect(
        SupabaseIncidentRepository.categories,
        contains(option.defaultBackendCategory),
      );
      for (final sub in option.subCategories) {
        expect(SupabaseIncidentRepository.categories, contains(sub));
      }
    }
  });

  testWidgets('Renders 2-column equal-sized cards with selection styling', (tester) async {
    final repo = _RecordingRiskRepo();
    final camera = _FakeCameraService()..photoToReturn = verifiedPhoto();
    final provider = makeProvider(repo, camera);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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

    for (final option in IncidentCategoryOption.all) {
      expect(find.text(option.label), findsOneWidget);
    }

    // Equal card heights and 2-column alignment
    final floodRect = tester.getRect(
      find.byKey(const ValueKey('incident_card_floodWaterlogging')),
    );
    final landslideRect = tester.getRect(
      find.byKey(const ValueKey('incident_card_landslide')),
    );
    final earthquakeRect = tester.getRect(
      find.byKey(const ValueKey('incident_card_earthquake')),
    );
    expect(floodRect.top, landslideRect.top);
    expect(floodRect.height, landslideRect.height);
    expect(floodRect.width, landslideRect.width);
    expect(earthquakeRect.top, greaterThan(floodRect.bottom));

    // Continue is disabled until a category is selected
    final disabledBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Select a Category to Continue'),
    );
    expect(disabledBtn.onPressed, isNull);

    // Selecting a card highlights it with blue border & light-blue fill
    await tester.tap(find.byKey(const ValueKey('incident_card_floodWaterlogging')));
    await tester.pumpAndSettle();

    final animatedBoxes = tester.widgetList<AnimatedContainer>(
      find.descendant(
        of: find.byKey(const ValueKey('incident_card_floodWaterlogging')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    final cardBox = animatedBoxes.first.decoration! as BoxDecoration;
    expect(cardBox.color, AppColors.primaryBlueSoft);
    expect((cardBox.border! as Border).top.color, AppColors.primaryBlue);

    final enabledBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Continue'),
    );
    expect(enabledBtn.onPressed, isNotNull);

    provider.dispose();
  });

  testWidgets('Test A: Flood / Waterlogging publishes directly to citizen map', (tester) async {
    final repo = _RecordingRiskRepo();
    final camera = _FakeCameraService()..photoToReturn = verifiedPhoto();
    final provider = makeProvider(repo, camera);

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

    await tester.enterText(find.byType(TextFormField).at(0), 'River rising fast');
    await tester.enterText(find.byType(TextFormField).at(1), 'Vashishti Bank');
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'Water overflowing near market road.',
    );

    await tester.ensureVisible(find.text('Capture Photo'));
    await tester.tap(find.text('Capture Photo'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.tap(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.pumpAndSettle();

    expect(repo.submissions.length, 1);
    expect(repo.submissions.first['category'], 'Flood');
    expect(repo.reports.first.status, 'community_reported');
    expect(provider.publicMapIncidents.any((i) => i.id == repo.reports.first.id), isTrue);
    expect(find.textContaining('Live on Citizen Map'), findsOneWidget);

    provider.dispose();
  });

  testWidgets('Test B: Waterlogging subtype with photo & GPS publishes directly', (tester) async {
    final repo = _RecordingRiskRepo();
    final camera = _FakeCameraService()..photoToReturn = verifiedPhoto();
    final provider = makeProvider(repo, camera);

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

    // Pick Waterlogging from Specific Flood / Waterlogging Type dropdown
    final subtypeFinder = find.byKey(const ValueKey('subtype_floodWaterlogging'));
    await tester.ensureVisible(subtypeFinder);
    await tester.pumpAndSettle();
    await tester.tap(subtypeFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Waterlogging').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Station waterlogging');
    await tester.enterText(find.byType(TextFormField).at(1), 'Chiplun Railway Road');
    await tester.enterText(find.byType(TextFormField).at(2), 'Knee-deep water blocking lane.');

    await tester.ensureVisible(find.text('Capture Photo'));
    await tester.tap(find.text('Capture Photo'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.tap(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.pumpAndSettle();

    expect(repo.submissions.length, 1);
    expect(repo.submissions.first['category'], 'Waterlogging');
    expect(repo.submissions.first['isGeoVerified'], isTrue);
    expect(repo.submissions.first['lat'], 17.53261);
    expect(repo.submissions.first['lng'], 73.50821);
    expect(repo.reports.first.status, 'community_reported');

    provider.dispose();
  });

  testWidgets('Test C: Other Incident -> Potholes stays pending authority validation', (tester) async {
    final repo = _RecordingRiskRepo();
    final camera = _FakeCameraService()..photoToReturn = verifiedPhoto();
    final provider = makeProvider(repo, camera);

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

    await tester.ensureVisible(find.text('Other Incident'));
    await tester.tap(find.text('Other Incident'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final otherSubtypeFinder = find.byKey(const ValueKey('subtype_otherIncident'));
    await tester.ensureVisible(otherSubtypeFinder);
    await tester.pumpAndSettle();
    await tester.tap(otherSubtypeFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Potholes').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Deep pothole');
    await tester.enterText(find.byType(TextFormField).at(1), 'Station Road');
    await tester.enterText(find.byType(TextFormField).at(2), 'Damaged asphalt patch.');

    await tester.ensureVisible(find.text('Capture Photo'));
    await tester.tap(find.text('Capture Photo'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.tap(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.pumpAndSettle();

    expect(repo.submissions.length, 1);
    expect(repo.submissions.first['category'], 'Potholes');
    expect(repo.reports.first.status, 'pending_verification');
    expect(provider.publicMapIncidents.any((i) => i.id == repo.reports.first.id), isFalse);
    expect(find.textContaining('awaiting Authority review'), findsOneWidget);

    provider.dispose();
  });

  testWidgets('Test D: Fire card preserves Incident Type and changing category retains photo', (tester) async {
    final repo = _RecordingRiskRepo();
    final camera = _FakeCameraService()..photoToReturn = verifiedPhoto();
    final provider = makeProvider(repo, camera);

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

    await tester.ensureVisible(find.text('Medical Emergency'));
    await tester.tap(find.text('Medical Emergency'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Short circuit smoke');
    await tester.enterText(find.byType(TextFormField).at(1), 'Old Market');
    await tester.enterText(find.byType(TextFormField).at(2), 'Smoke near electric shop.');
    await tester.ensureVisible(find.text('Capture Photo'));
    await tester.tap(find.text('Capture Photo'));
    await tester.pumpAndSettle();

    // Change category back to Fire — photo and text must be preserved!
    await tester.ensureVisible(find.text('Change'));
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Fire'));
    await tester.tap(find.text('Fire'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Geo-Verified Evidence'), findsOneWidget);
    expect(find.text('Short circuit smoke'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.tap(find.widgetWithText(FilledButton, 'Submit Report'));
    await tester.pumpAndSettle();

    expect(repo.submissions.length, 1);
    expect(repo.submissions.first['category'], 'Other');
    expect(repo.submissions.first['supportingInfo'], contains('Incident Type: Fire'));
    expect(repo.reports.first.status, 'pending_verification');

    provider.dispose();
  });
}
