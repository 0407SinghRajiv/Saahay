import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sahaay_citizen/core/offline/connectivity_service.dart';
import 'package:sahaay_citizen/core/offline/offline_database_service.dart';
import 'package:sahaay_citizen/core/theme/app_theme.dart';
import 'package:sahaay_citizen/core/utils/geo_utils.dart';
import 'package:sahaay_citizen/features/map/screens/disaster_map_screen.dart';
import 'package:sahaay_citizen/providers/citizen_app_provider.dart';
import 'package:sahaay_citizen/services/dashboard_cache_service.dart';
import 'package:sahaay_citizen/services/sahaay_api_service.dart';

Map<String, dynamic> _buildTalukasPayload({
  required List<String> names,
  String riskLevel = 'Medium',
  bool lowercaseKeys = false,
}) {
  final talukas = <String, dynamic>{};
  for (final name in names) {
    final key = lowercaseKeys ? name.toLowerCase() : name;
    talukas[key] = {
      'weather': {
        'taluka': name,
        'lat': 17.53,
        'long': 73.52,
        'current': {
          'temperature': 27.5,
          'humidity': 86.0,
          'rainfall_24h': 48.0,
          'wind_speed': 14.0,
          'time': '2026-12-22T13:00',
        },
        'forecast_72h': const [],
      },
      'risk': {
        'taluka': name,
        'risk_level': riskLevel,
        'probability': riskLevel == 'High' ? 78.0 : 42.0,
      },
    };
  }
  return {
    'talukas': talukas,
    'errors': const {},
    'cached': false,
    'stale': false,
    'weather_status': 'live',
  };
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'Empty HTTP 200 /all-talukas never poisons cache or wipes existing risk levels',
    () async {
      final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
      final cache = DashboardCacheService(database: db);
      final allNames = GeoUtils.talukas.map((t) => t.name).toList();
      var returnEmpty = false;
      final refreshFlags = <String?>[];

      final api = SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((request) async {
          if (request.url.path == '/all-talukas') {
            refreshFlags.add(request.url.queryParameters['refresh']);
            if (returnEmpty) {
              return http.Response(
                jsonEncode({
                  'talukas': const {},
                  'weather_status': 'unavailable',
                  'stale': true,
                  'upstream_error': 'Open-Meteo timeout',
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode(_buildTalukasPayload(names: allNames, riskLevel: 'High')),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final provider = CitizenAppProvider(
        apiService: api,
        cacheService: cache,
        enableAutoInit: false,
      );

      // 1. Empty cache cannot poison state.
      await cache.saveMapOverview(const {});
      expect(await cache.loadMapOverview(), isNull);

      // 2. Initial load succeeds with all 9 talukas.
      await provider.loadMapOverview(force: true);
      expect(refreshFlags.last, 'true');
      expect(provider.talukaOverviews.length, GeoUtils.talukas.length);
      expect(provider.talukaOverviews['Chiplun']?.risk.riskLevel, 'High');
      expect(provider.isMapOverviewCached, isFalse);

      // 3. Subsequent empty HTTP 200 ("unavailable") MUST NOT wipe good risk levels.
      returnEmpty = true;
      await provider.loadMapOverview(force: true);
      expect(provider.talukaOverviews.length, GeoUtils.talukas.length);
      expect(provider.talukaOverviews['Chiplun']?.risk.riskLevel, 'High');
      expect(provider.isMapOverviewCached, isTrue);
      expect(provider.shouldRefreshMapOverview, isTrue);
      expect(provider.mapOverviewError, contains('Open-Meteo timeout'));

      // 4. Persisted cache still retains all 9 valid talukas.
      final reloaded = await cache.loadMapOverview();
      expect(reloaded, isNotNull);
      expect(reloaded!.overviews.length, GeoUtils.talukas.length);
    },
  );

  test(
    'Backend reconnect and Disaster Map tab switch automatically refresh cached/missing risk levels',
    () async {
      final db = OfflineDatabaseService(backend: FallbackOfflineStorageBackend());
      final cache = DashboardCacheService(database: db);
      final connectivity = ConnectivityService(initialOnline: false);
      final allNames = GeoUtils.talukas.map((t) => t.name).toList();
      var calls = 0;

      // Seed an empty raw entry in SQLite to simulate a previously poisoned cache.
      await db.putCache(
        key: 'map_overview_all',
        category: 'map_overview',
        payloadJson: '{}',
        ttl: const Duration(hours: 12),
      );
      expect(await cache.loadMapOverview(), isNull);

      final api = SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((request) async {
          if (request.url.path == '/all-talukas') {
            calls++;
            return http.Response(
              jsonEncode(_buildTalukasPayload(names: allNames, riskLevel: 'Medium')),
              200,
            );
          }
          if (request.url.path == '/health') {
            return http.Response('{"status":"online"}', 200);
          }
          if (request.url.path == '/alerts/active' ||
              request.url.path == '/shelters') {
            return http.Response('[]', 200);
          }
          return http.Response('{}', 404);
        }),
      );

      final provider = CitizenAppProvider(
        apiService: api,
        cacheService: cache,
        connectivityService: connectivity,
        enableAutoInit: false,
      );

      // Switching to Map tab (index 1) triggers loadMapOverview().
      provider.setTabIndex(1);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(calls, 1);
      expect(provider.talukaOverviews.length, GeoUtils.talukas.length);
    },
  );

  testWidgets(
    'DisasterMapScreen shows Retry & Unavailable instead of silently hiding missing risk levels, and matches lowercase keys',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final allNames = GeoUtils.talukas.map((t) => t.name).toList();
      var failFirst = true;

      final api = SahaayApiService(
        baseUrl: 'https://test.sahaay.local',
        client: MockClient((request) async {
          if (request.url.path == '/all-talukas') {
            if (failFirst) {
              return http.Response(
                jsonEncode({'talukas': const {}, 'weather_status': 'unavailable'}),
                200,
              );
            }
            return http.Response(
              jsonEncode(
                _buildTalukasPayload(
                  names: allNames,
                  riskLevel: 'High',
                  lowercaseKeys: true,
                ),
              ),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final provider = CitizenAppProvider(
        apiService: api,
        cacheService: DashboardCacheService(),
        enableAutoInit: false,
      );

      // First load fails with empty payload.
      await provider.loadMapOverview(force: true);

      await tester.pumpWidget(
        ChangeNotifierProvider<CitizenAppProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DisasterMapScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // UI honestly shows Retry card and Unavailable badges (never silent chevrons).
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Unavailable'), findsWidgets);

      // Tapping Retry recovers all 9 talukas even with lowercase backend keys.
      failFirst = false;
      final retryBtn = find.text('Retry');
      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();

      expect(find.text('High Risk'), findsWidgets);
      expect(find.text('Unavailable'), findsNothing);
    },
  );
}
