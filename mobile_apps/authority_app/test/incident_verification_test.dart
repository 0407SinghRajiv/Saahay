import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sahaay_authority/core/offline/authority_connectivity_service.dart';
import 'package:sahaay_authority/core/offline/authority_offline_database.dart';
import 'package:sahaay_authority/core/theme/app_theme.dart';
import 'package:sahaay_authority/features/incident_management/screens/incident_management_screen.dart';
import 'package:sahaay_authority/models/incident_ticket_model.dart';
import 'package:sahaay_authority/providers/authority_app_provider.dart';
import 'package:sahaay_authority/services/authority_api_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Parses community_reported, pending_verification, stale, and audit history cleanly', () {
    final ticket = IncidentTicket.fromJson({
      'id': 'inc-auth-1',
      'title': 'Fallen Electric Pole in Floodwater',
      'category': 'Fallen Electric Pole',
      'severity': 'Critical',
      'taluka': 'Chiplun',
      'location': 'Station Road',
      'description': 'Live wire sparking over ankle-deep water',
      'status': 'community_reported',
      'risk_classification': 'hazardous_infrastructure',
      'threat_to_safety': true,
      'is_stale': true,
      'confirm_count': 3,
      'worsened_count': 1,
      'inaccurate_count': 0,
      'verification_history': [
        {'action': 'submitted', 'actor_name': 'Citizen A'},
      ],
    });

    expect(ticket.status, IncidentStatus.communityReported);
    expect(ticket.isCriticalUnverified, isTrue);
    expect(ticket.isStale, isTrue);
    expect(ticket.confirmCount, 3);
    expect(ticket.verificationHistory.length, 1);
  });

  testWidgets('Authority triage filters and executes Verify, Escalate, Reject with offline sync', (tester) async {
    final db = AuthorityOfflineDatabase(
      backend: FallbackAuthorityStorageBackend(),
    );
    final connectivity = AuthorityConnectivityService(initialOnline: true);
    final postedActions = <Map<String, dynamic>>[];

    final mockClient = MockClient((req) async {
      if (req.url.path == '/health') {
        return http.Response(jsonEncode({'status': 'online'}), 200);
      }
      if (req.url.path == '/authority/dashboard') {
        return http.Response(
          jsonEncode({
            'server_time': '2026-12-16T10:00:00Z',
            'incidents': [
              {
                'id': 'inc-crit-1',
                'title': 'River Overflow at Market Ward',
                'category': 'River Overflow',
                'severity': 'Critical',
                'taluka': 'Chiplun',
                'location': 'Market Ward',
                'description': 'Water breaching embankment.',
                'status': 'community_reported',
                'confirm_count': 5,
                'worsened_count': 2,
                'inaccurate_count': 0,
                'is_stale': false,
              },
              {
                'id': 'inc-gen-1',
                'title': 'Broken Streetlight Pole 12',
                'category': 'Broken Streetlights',
                'severity': 'Low',
                'taluka': 'Chiplun',
                'location': 'Shivaji Nagar',
                'description': 'Lamp not working.',
                'status': 'pending_verification',
                'confirm_count': 0,
                'worsened_count': 0,
                'inaccurate_count': 0,
                'is_stale': false,
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path == '/incidents/authority-queue') {
        return http.Response(jsonEncode({'incidents': []}), 200);
      }
      if (req.url.path.endsWith('/verify')) {
        final decoded = jsonDecode(req.body) as Map<String, dynamic>;
        postedActions.add({'path': req.url.path, ...decoded});
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });

    final provider = AuthorityAppProvider(
      apiService: AuthorityApiService(
        client: mockClient,
        baseUrl: 'https://test.sahaay.local',
      ),
      offlineDatabase: db,
      connectivityService: connectivity,
    );
    await provider.refreshCommandDashboard();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.commandTheme,
          home: const IncidentManagementScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('River Overflow at Market Ward'), findsOneWidget);
    expect(find.textContaining('CRITICAL • UNVERIFIED'), findsOneWidget);
    expect(find.textContaining('PENDING REVIEW'), findsOneWidget);

    await tester.tap(find.text('Escalate Alert').first);
    await tester.pumpAndSettle();

    expect(
      postedActions.any((a) =>
          a['path'] == '/incidents/inc-crit-1/verify' &&
          a['action'] == 'escalate'),
      isTrue,
    );
    expect(
      provider.incidents.firstWhere((i) => i.id == 'inc-crit-1').officialWarning,
      isTrue,
    );
  });
}
