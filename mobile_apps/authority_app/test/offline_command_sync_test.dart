import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sahaay_authority/core/offline/authority_connectivity_service.dart';
import 'package:sahaay_authority/core/offline/authority_offline_database.dart';
import 'package:sahaay_authority/core/theme/app_theme.dart';
import 'package:sahaay_authority/models/authority_alert_model.dart';
import 'package:sahaay_authority/models/sos_ticket_model.dart';
import 'package:sahaay_authority/providers/authority_app_provider.dart';
import 'package:sahaay_authority/services/authority_api_service.dart';
import 'package:sahaay_authority/widgets/authority_offline_banner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Hydrates cached command snapshot offline and refreshes from /authority/dashboard when online', () async {
    final db = AuthorityOfflineDatabase(
      backend: FallbackAuthorityStorageBackend(),
    );
    await db.putCache(
      key: 'authority_command_dashboard_v1',
      category: 'command_dashboard',
      payloadJson: jsonEncode({
        'sosTickets': [
          {
            'id': 'SOS-CACHE-9',
            'citizenName': 'Cached Citizen',
            'phone': '9999900000',
            'taluka': 'Chiplun',
            'locationNote': 'Old Bridge',
            'emergencyType': 'Flood',
            'peopleCount': 2,
            'receivedAtLabel': '10m ago',
            'status': 'pending',
          },
        ],
      }),
    );

    final connectivity = AuthorityConnectivityService(initialOnline: false);
    var returnLive = false;
    final mockClient = MockClient((req) async {
      if (!returnLive) throw TimeoutException('Offline');
      if (req.url.path == '/health') {
        return http.Response(jsonEncode({'status': 'online'}), 200);
      }
      if (req.url.path == '/authority/dashboard') {
        return http.Response(
          jsonEncode({
            'server_time': '2026-12-16T08:30:00Z',
            'talukas': {
              'Chiplun': {
                'weather': {'current': {'rainfall_24h': 92.4}},
                'risk': {'taluka': 'Chiplun', 'risk_level': 'High', 'probability': 81},
              },
            },
            'active_alerts': [],
            'pending_alerts': [],
            'sos_tickets': [
              {
                'id': 'SOS-LIVE-1',
                'contact_name': 'Live Citizen',
                'contact_phone': '9820098200',
                'taluka': 'Chiplun',
                'address_description': 'Bazaar Ward',
                'water_level': 'Waist Deep',
                'victim_count': 5,
                'status': 'PENDING',
              },
            ],
            'shelters': [],
            'rescue_teams': [],
          }),
          200,
        );
      }
      return http.Response('{}', 200);
    });

    final provider = AuthorityAppProvider(
      apiService: AuthorityApiService(
        client: mockClient,
        baseUrl: 'https://test.sahaay.local',
        maxGetRetries: 0,
      ),
      offlineDatabase: db,
      connectivityService: connectivity,
    );

    await provider.initializeCommandCenter();
    expect(provider.sosTickets.first.id, 'SOS-CACHE-9');
    expect(provider.isShowingCached, isTrue);

    // Reconnect and sync live /authority/dashboard
    returnLive = true;
    connectivity.setSimulatedOnline(true);
    await provider.refreshCommandDashboard();

    expect(provider.isShowingCached, isFalse);
    expect(provider.sosTickets.first.id, 'SOS-LIVE-1');
    expect(provider.basins.first.riskLevel, 'Danger');
  });

  test('Queues SOS update, alert broadcast, team dispatch, and shelter updates offline and syncs in priority order with idempotency keys', () async {
    final db = AuthorityOfflineDatabase(
      backend: FallbackAuthorityStorageBackend(),
    );
    final connectivity = AuthorityConnectivityService(initialOnline: false);
    final calls = <String>[];
    final idempotencyKeys = <String>[];

    final mockClient = MockClient((req) async {
      if (req.url.path == '/health') {
        return http.Response(jsonEncode({'status': 'online'}), 200);
      }
      calls.add(req.url.path);
      idempotencyKeys.add(req.headers['X-Idempotency-Key'] ?? '');
      return http.Response(jsonEncode({'success': true}), 200);
    });

    final provider = AuthorityAppProvider(
      apiService: AuthorityApiService(
        client: mockClient,
        baseUrl: 'https://test.sahaay.local',
      ),
      offlineDatabase: db,
      connectivityService: connectivity,
    );
    await provider.syncEngine.bindOfficer(provider.profile.officerId);

    // Queue shelter (priority 2), rescue dispatch (priority 1), and SOS (priority 0) offline.
    await provider.updateShelterOccupancy(provider.safeZones.first.id, 10);
    await provider.updateRescueTeamStatus(provider.rescueTeams.first.id, 'Deployed');
    await provider.updateSosStatus(provider.sosTickets.first.id, SosTicketStatus.dispatched);
    await provider.addTemplateAlert(
      const AuthorityAlert(
        id: 'ALT-CMD-1',
        title: 'Evacuate Low Banks',
        taluka: 'Chiplun',
        severity: 'CRITICAL',
        channelSummary: 'Push + SMS',
        message: 'Move to relief shelters immediately.',
        status: 'Pending Sync',
        timestampLabel: 'Now',
      ),
    );

    expect(provider.pendingSyncCount, 4);

    // Reconnect and execute queue via auto-reconnect listener
    connectivity.setSimulatedOnline(true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await provider.syncEngine.syncPendingOperations(ignoreBackoff: true);

    expect(provider.pendingSyncCount, 0);
    // Priority 0 (SOS + Alert) before Priority 1 (Team) before Priority 2 (Shelter)
    expect(calls[0], contains('/sos/'));
    expect(calls[1], '/alerts/broadcast');
    expect(calls[2], contains('/resources/teams/'));
    expect(calls[3], '/shelters/update');
    expect(idempotencyKeys.every((k) => k.isNotEmpty), isTrue);

    // Logout purges officer cache and queue
    await provider.logoutAndClearCache();
    expect(await db.listOperations(userId: provider.profile.officerId), isEmpty);
  });

  testWidgets('AuthorityOfflineBanner shows queued commands and retry action', (tester) async {
    var synced = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.commandTheme,
        home: Scaffold(
          body: AuthorityOfflineBanner(
            networkStatus: AuthorityNetworkStatus.offline,
            isSyncing: false,
            pendingCount: 3,
            failedCount: 0,
            lastSyncAt: DateTime.now().subtract(const Duration(minutes: 2)),
            onRetrySync: () => synced = true,
          ),
        ),
      ),
    );

    expect(find.text('Offline mode • 3 commands queued'), findsOneWidget);
    await tester.tap(find.text('Sync'));
    expect(synced, isTrue);
  });
}
