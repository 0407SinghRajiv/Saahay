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
import 'package:sahaay_citizen/features/authentication/data/models/citizen_user_model.dart';
import 'package:sahaay_citizen/features/incidents/data/repositories/incident_repository.dart';
import 'package:sahaay_citizen/features/incidents/screens/report_incident_screen.dart';
import 'package:sahaay_citizen/features/map/screens/disaster_map_screen.dart';
import 'package:sahaay_citizen/features/dashboard/widgets/weather_flood_section.dart';
import 'package:sahaay_citizen/models/flood_risk_model.dart';
import 'package:sahaay_citizen/models/incident_report_model.dart';
import 'package:sahaay_citizen/models/weather_model.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/location_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';

class _TestLocationService implements LocationService {
  @override
  Future<LocationFetchResult?> getLastKnownPosition() async => null;

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async =>
      const LocationFetchResult(status: LocationStateStatus.denied);

  @override
  Future<bool> openLocationSettings() async => true;

  @override
  Future<bool> openAppSettings() async => true;
}

class _RiskTestIncidentRepository
    implements IncidentRepository, RiskWorkflowIncidentRepository {
  final List<IncidentReport> _store = [];
  final Set<String> _votes = {};

  @override
  Future<List<IncidentReport>> fetchMyIncidents({
    required String userId,
    int limit = 40,
    int offset = 0,
  }) async =>
      _store.where((i) => i.userId == userId).toList();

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
    final isCritical =
        SupabaseIncidentRepository.criticalDisasterCategories.contains(category) ||
            (threatToSafety && immediatePublicAwareness);
    final created = IncidentReport(
      id: clientRequestId ?? 'inc-${_store.length + 1}',
      referenceId: 'INC-TEST-${_store.length + 1}',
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
      isGeoVerified: true,
      submittedBy: submittedBy,
      reportedAtLabel: 'Just now',
      status: isCritical ? 'community_reported' : 'pending_verification',
      riskClassification:
          isCritical ? 'critical_disaster' : 'general_infrastructure',
      threatToSafety: threatToSafety,
      immediatePublicAwareness: immediatePublicAwareness || isCritical,
      createdAt: DateTime.now().toUtc(),
    );
    _store.insert(0, created);
    return created;
  }

  @override
  Future<List<IncidentReport>> fetchPublicMapIncidents({
    String? taluka,
    int limit = 60,
  }) async =>
      _store.where((i) => i.isPublicMapVisible).toList();

  @override
  Future<void> confirmIncident({
    required String incidentId,
    required String userId,
    required String voteType,
    String note = '',
  }) async {
    final key = '$incidentId:$userId:$voteType';
    if (_votes.contains(key)) {
      throw StateError('You have already submitted feedback for this report.');
    }
    _votes.add(key);
  }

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
    id: 'cit-risk-1',
    fullName: 'Asha Kulkarni',
    email: 'asha@example.com',
    phone: '9876543210',
    taluka: 'Chiplun',
    role: 'Resident',
  );

  final photo = CapturedEvidencePhoto(
    bytes: Uint8List.fromList([1, 2, 3, 4]),
    fileName: 'flood.jpg',
    mimeType: 'image/jpeg',
    capturedAtUtc: DateTime.now().toUtc(),
    isGeoVerified: true,
    latitude: 17.532,
    longitude: 73.521,
    accuracyMeters: 8.0,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('IncidentReport parses risk classification, staleness, and status labels', () {
    final staleCommunity = IncidentReport.fromSupabase({
      'id': 'inc-1',
      'category': 'Rising Floodwater',
      'title': 'Water entering Market',
      'severity': 'Critical',
      'taluka': 'Chiplun',
      'status': 'community_reported',
      'risk_classification': 'critical_disaster',
      'official_warning': false,
      'confirm_count': 4,
      'inaccurate_count': 0,
      'worsened_count': 2,
      'created_at': DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 15))
          .toIso8601String(),
    });

    expect(staleCommunity.statusDisplayLabel, 'Community Report • Unverified');
    expect(staleCommunity.isPublicMapVisible, isTrue);
    expect(staleCommunity.isStale, isTrue);
    expect(staleCommunity.officialWarning, isFalse);
    expect(staleCommunity.confirmCount, 4);
  });

  testWidgets('Critical report updates Citizen Map immediately while Pothole stays hidden until approved', (tester) async {
    final repo = _RiskTestIncidentRepository();
    final api = SahaayApiService(
      baseUrl: 'http://127.0.0.1:8000',
      client: MockClient((req) async => http.Response(jsonEncode({'ok': true}), 200)),
    );
    final provider = CitizenAppProvider(
      apiService: api,
      locationService: _TestLocationService(),
      cacheService: DashboardCacheService(),
      incidentRepository: repo,
      enableAutoInit: false,
    );
    provider.syncAuthenticatedUser(user);

    // 1. Critical report -> instant public map visibility
    final critical = await provider.submitIncident(
      category: 'Rising Floodwater',
      title: 'Floodwater overflowing bridge',
      description: 'Knee-deep rising water near bridge',
      severity: 'Critical',
      taluka: 'Chiplun',
      location: 'Vashishti Bridge',
      evidencePhoto: photo,
    );
    expect(critical.status, 'community_reported');
    expect(provider.publicMapIncidents.any((i) => i.id == critical.id), isTrue);

    // 2. General infrastructure (Potholes) -> pending_verification, NOT on public map
    final pothole = await provider.submitIncident(
      category: 'Potholes',
      title: 'Minor pothole by alley',
      description: 'Small surface crack',
      severity: 'Low',
      taluka: 'Chiplun',
      location: 'Main Lane',
      evidencePhoto: photo,
    );
    expect(pothole.status, 'pending_verification');
    expect(provider.publicMapIncidents.any((i) => i.id == pothole.id), isFalse);

    // 3. Original reporter cannot confirm their own report
    expect(
      () => provider.confirmPublicIncident(
        incidentId: critical.id,
        voteType: 'confirm',
      ),
      throwsStateError,
    );

    // Switch to a second independent citizen to confirm once and block duplicate confirm
    const otherCitizen = CitizenUser(
      id: 'cit-risk-2',
      fullName: 'Vikram Sawant',
      email: 'vikram@example.com',
      phone: '9876543211',
      taluka: 'Chiplun',
      role: 'Resident',
    );
    provider.syncAuthenticatedUser(otherCitizen);
    await provider.loadPublicMapIncidents(force: true);

    await provider.confirmPublicIncident(
      incidentId: critical.id,
      voteType: 'confirm',
    );
    expect(
      provider.publicMapIncidents.firstWhere((i) => i.id == critical.id).confirmCount,
      1,
    );
    expect(
      () => provider.confirmPublicIncident(
        incidentId: critical.id,
        voteType: 'confirm',
      ),
      throwsStateError,
    );

    // 4. DisasterMapScreen renders the community-reported item with Unverified label
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DisasterMapScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Floodwater overflowing bridge'), findsOneWidget);
    expect(find.text('Community Unverified'), findsOneWidget);
  });

  testWidgets('ReportIncidentScreen hides manual emergency toggles completely', (tester) async {
    final repo = _RiskTestIncidentRepository();
    final api = SahaayApiService(
      baseUrl: 'http://127.0.0.1:8000',
      client: MockClient((req) async => http.Response(jsonEncode({'ok': true}), 200)),
    );
    final provider = CitizenAppProvider(
      apiService: api,
      locationService: _TestLocationService(),
      cacheService: DashboardCacheService(),
      incidentRepository: repo,
      enableAutoInit: false,
    );
    provider.syncAuthenticatedUser(user);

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

    expect(find.text('Immediate threat to human safety'), findsNothing);
    expect(find.text('Urgent public map awareness needed'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('RiverTrend card toggles Past 6 Hours vs Past 7 Days and shows separate Forecast section', (tester) async {
    final river = RiverTelemetry(
      taluka: 'Chiplun',
      riverBasin: 'Vashishti River Basin',
      description: 'Test basin',
      currentPeakDischargeM3s: 24.5,
      currentLitersPerSec: 24500,
      currentStatus: 'NORMAL',
      maxRiskLevel: 'NORMAL',
      warningThresholdM3s: 50,
      dangerThresholdM3s: 120,
      dangerPercentage: 20,
      provider: 'Copernicus GloFAS',
      lastUpdated: DateTime.now(),
      historical6Hours: const [],
      historical7Days: const [
        RiverForecastDay(
          date: '2026-12-16',
          dischargeMaxM3s: 21.0,
          dischargeMeanM3s: 19.0,
          status: 'NORMAL',
          isPeak: false,
          isObserved: true,
        ),
        RiverForecastDay(
          date: '2026-12-17',
          dischargeMaxM3s: 24.5,
          dischargeMeanM3s: 22.0,
          status: 'NORMAL',
          isPeak: false,
          isObserved: true,
        ),
      ],
      forecastFutureDays: const [
        RiverForecastDay(
          date: '2026-12-18',
          dischargeMaxM3s: 31.2,
          dischargeMeanM3s: 28.0,
          status: 'NORMAL',
          isPeak: true,
          isForecast: true,
        ),
      ],
    );

    final weather = TalukaWeather(
      taluka: 'Chiplun',
      lat: 17.53,
      long: 73.52,
      temperatureC: 27.0,
      humidityPercent: 85.0,
      rainfall24hMm: 14.0,
      windSpeedKmh: 12.0,
      observationTime: '2026-12-17 14:00',
      fetchedAt: DateTime.now(),
      isStale: true,
      weatherStatus: 'stale',
    );

    var refreshTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: WeatherAndFloodSection(
              taluka: 'Chiplun',
              weatherState: DataLoadState.loaded,
              weather: weather,
              weatherError: null,
              floodRiskState: DataLoadState.loaded,
              floodRisk: CombinedFloodRisk(
                riverTelemetry: river,
                fetchedAt: DateTime.now(),
              ),
              floodRiskError: null,
              onRetryWeather: () => refreshTapped = true,
              onRetryFlood: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('STALE'), findsOneWidget);
    expect(find.text('Past 6 Hours'), findsOneWidget);
    expect(find.text('Past 7 Days'), findsOneWidget);
    expect(find.text('River Forecast (Predicted)'), findsOneWidget);

    await tester.tap(find.text('Past 6 Hours'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No 6-hour river observations recorded yet'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('weather_manual_refresh_btn')));
    expect(refreshTapped, isTrue);
  });
}
