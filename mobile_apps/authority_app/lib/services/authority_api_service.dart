import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/config/app_config.dart';
import '../models/authority_alert_model.dart';
import '../models/incident_ticket_model.dart';
import '../models/monitoring_basin_model.dart';
import '../models/rescue_team_model.dart';
import '../models/safe_zone_admin_model.dart';
import '../models/sos_ticket_model.dart';

class AuthorityApiException implements Exception {
  const AuthorityApiException(
    this.message, {
    this.isNetworkError = false,
    this.statusCode,
  });

  final String message;
  final bool isNetworkError;
  final int? statusCode;

  @override
  String toString() => message;
}

class AuthorityDashboardBundle {
  const AuthorityDashboardBundle({
    this.basins = const [],
    this.alerts = const [],
    this.sosTickets = const [],
    this.shelters = const [],
    this.rescueTeams = const [],
    this.incidents = const [],
    this.authorityNotifications = const [],
    this.serverTime,
  });

  final List<MonitoringBasin> basins;
  final List<AuthorityAlert> alerts;
  final List<SosTicket> sosTickets;
  final List<SafeZoneAdmin> shelters;
  final List<RescueTeam> rescueTeams;
  final List<IncidentTicket> incidents;
  final List<Map<String, dynamic>> authorityNotifications;
  final DateTime? serverTime;
}

/// SAHAAY FastAPI gateway for Authority Portal with gzip compression,
/// combined dashboard hydration (`GET /authority/dashboard`), bounded
/// retries on transient GET failures, `/health` probing, and idempotent mutations.
class AuthorityApiService {
  AuthorityApiService({
    http.Client? client,
    String? baseUrl,
    this.maxGetRetries = 1,
    this.retryBaseDelay = const Duration(milliseconds: 300),
  })  : _client = client ?? http.Client(),
        _baseUrl = _normalize(baseUrl ?? AuthorityAppConfig.apiBaseUrl);

  final http.Client _client;
  final int maxGetRetries;
  final Duration retryBaseDelay;
  String _baseUrl;

  String get baseUrl => _baseUrl;

  void setBaseUrl(String? url) {
    _baseUrl = _normalize(url ?? AuthorityAppConfig.apiBaseUrl);
  }

  static String _normalize(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return AuthorityAppConfig.apiBaseUrl;
    return t.endsWith('/') ? t.substring(0, t.length - 1) : t;
  }

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final parsed = Uri.parse('$_baseUrl$path');
    if (queryParameters == null || queryParameters.isEmpty) return parsed;
    return parsed.replace(queryParameters: queryParameters);
  }

  Future<dynamic> _getJson(
    String path, {
    Map<String, String>? queryParameters,
    Duration? timeout,
    int? retries,
  }) async {
    final effectiveTimeout = timeout ?? AuthorityAppConfig.telemetryTimeout;
    final effectiveRetries = retries ?? maxGetRetries;

    for (var attempt = 0; attempt <= effectiveRetries; attempt++) {
      try {
        final response = await _client
            .get(
              _uri(path, queryParameters),
              headers: const {
                'Accept': 'application/json',
                'Accept-Encoding': 'gzip',
              },
            )
            .timeout(effectiveTimeout);

        if (response.statusCode >= 200 && response.statusCode < 300) {
          return jsonDecode(response.body);
        }

        final transient = response.statusCode == 429 ||
            response.statusCode == 502 ||
            response.statusCode == 503 ||
            response.statusCode == 504;
        if (transient && attempt < effectiveRetries) {
          await Future<void>.delayed(retryBaseDelay * (1 << attempt));
          continue;
        }
        throw AuthorityApiException(
          'Authority API returned ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      } on TimeoutException {
        if (attempt < effectiveRetries) {
          await Future<void>.delayed(retryBaseDelay * (1 << attempt));
          continue;
        }
        throw const AuthorityApiException(
          'Request timed out. Showing cached command state.',
          isNetworkError: true,
        );
      } on SocketException {
        if (attempt < effectiveRetries) {
          await Future<void>.delayed(retryBaseDelay * (1 << attempt));
          continue;
        }
        throw const AuthorityApiException(
          'Unable to reach SAHAAY command server.',
          isNetworkError: true,
        );
      } on http.ClientException {
        if (attempt < effectiveRetries) {
          await Future<void>.delayed(retryBaseDelay * (1 << attempt));
          continue;
        }
        throw const AuthorityApiException(
          'Network connection interrupted.',
          isNetworkError: true,
        );
      } on FormatException {
        throw const AuthorityApiException('Invalid JSON from backend.');
      }
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body, {
    Map<String, String>? extraHeaders,
    Duration? timeout,
  }) async {
    try {
      final response = await _client
          .post(
            _uri(path),
            headers: {
              'Accept': 'application/json',
              'Accept-Encoding': 'gzip',
              'Content-Type': 'application/json',
              ...?extraHeaders,
            },
            body: jsonEncode(body),
          )
          .timeout(timeout ?? AuthorityAppConfig.mutationTimeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthorityApiException(
          'Authority API returned ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }
      if (response.body.trim().isEmpty) return {'success': true};
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      return {'success': true, 'data': decoded};
    } on TimeoutException {
      throw const AuthorityApiException(
        'Command request timed out.',
        isNetworkError: true,
      );
    } on SocketException {
      throw const AuthorityApiException(
        'Unable to reach SAHAAY server.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AuthorityApiException(
        'Unable to connect to SAHAAY server.',
        isNetworkError: true,
      );
    }
  }

  Future<Map<String, dynamic>> _putJson(
    String path,
    Map<String, dynamic> body, {
    Duration? timeout,
  }) async {
    try {
      final response = await _client
          .put(
            _uri(path),
            headers: const {
              'Accept': 'application/json',
              'Accept-Encoding': 'gzip',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout ?? AuthorityAppConfig.mutationTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthorityApiException(
          'Authority API returned ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : {'success': true};
    } on TimeoutException {
      throw const AuthorityApiException(
        'Command request timed out.',
        isNetworkError: true,
      );
    } on SocketException {
      throw const AuthorityApiException(
        'Unable to reach SAHAAY server.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AuthorityApiException(
        'Unable to connect to SAHAAY server.',
        isNetworkError: true,
      );
    }
  }

  Future<bool> checkHealth() async {
    try {
      final data = await _getJson(
        '/health',
        timeout: AuthorityAppConfig.healthTimeout,
        retries: 0,
      );
      return data is Map<String, dynamic> && data['status'] == 'online';
    } catch (_) {
      return false;
    }
  }

  /// Fetches consolidated authority command state in ONE compressed GET
  /// (`GET /authority/dashboard`).
  Future<AuthorityDashboardBundle?> fetchCommandDashboard({
    int limit = 50,
  }) async {
    try {
      final data = await _getJson(
        '/authority/dashboard',
        queryParameters: {'limit': limit.toString()},
      );
      if (data is! Map<String, dynamic>) return null;

      final basins = <MonitoringBasin>[];
      final talukasRaw = data['talukas'];
      if (talukasRaw is Map<String, dynamic>) {
        for (final entry in talukasRaw.entries) {
          final v = entry.value;
          if (v is! Map<String, dynamic>) continue;
          final weather = v['weather'] as Map<String, dynamic>?;
          final current = weather?['current'] as Map<String, dynamic>?;
          final risk = v['risk'] as Map<String, dynamic>?;
          final rainfall = current?['rainfall_24h'];
          final level = (risk?['risk_level'] ?? 'Normal').toString();
          final prob = risk?['probability'];
          basins.add(
            MonitoringBasin(
              id: 'MON-${entry.key.toUpperCase()}',
              taluka: entry.key,
              riverBasin: '${entry.key} Monitoring Sector',
              riskLevel: _mapRiskToAuthorityLabel(level),
              dischargeLabel: prob != null ? 'Risk $prob%' : '--',
              rainfall24hLabel:
                  rainfall != null ? '${rainfall.toString()} mm' : '--',
              statusNote: 'Live telemetry (${risk?['taluka'] ?? entry.key})',
            ),
          );
        }
      }

      final activeAlerts = ((data['active_alerts'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AuthorityAlert.fromJson);
      final pendingAlerts = ((data['pending_alerts'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AuthorityAlert.fromJson);

      final sosTickets = ((data['sos_tickets'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SosTicket.fromJson)
          .toList();

      final shelters = ((data['shelters'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SafeZoneAdmin.fromJson)
          .toList();

      final teams = ((data['rescue_teams'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RescueTeam.fromJson)
          .toList();

      final incidents = ((data['incidents'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(IncidentTicket.fromJson)
          .toList();

      final notifications =
          ((data['authority_notifications'] as List?) ?? const [])
              .whereType<Map>()
              .map((n) => Map<String, dynamic>.from(n))
              .toList();

      return AuthorityDashboardBundle(
        basins: basins,
        alerts: [...pendingAlerts, ...activeAlerts],
        sosTickets: sosTickets,
        shelters: shelters,
        rescueTeams: teams,
        incidents: incidents,
        authorityNotifications: notifications,
        serverTime: DateTime.tryParse((data['server_time'] ?? '').toString()),
      );
    } on AuthorityApiException catch (err) {
      if (err.statusCode == 404) return null;
      rethrow;
    }
  }

  static String _mapRiskToAuthorityLabel(String level) {
    return switch (level.toLowerCase()) {
      'high' || 'critical' || 'danger' => 'Danger',
      'medium' || 'warning' => 'Warning',
      'watch' => 'Watch',
      _ => 'Normal',
    };
  }

  Future<Map<String, dynamic>> updateSosStatus({
    required String sosId,
    required String status,
    String? clientRequestId,
  }) async {
    return _postJson(
      '/sos/${Uri.encodeComponent(sosId)}/status',
      {
        'status': status,
        if (clientRequestId != null) 'client_request_id': clientRequestId,
      },
      extraHeaders: clientRequestId != null
          ? {'X-Idempotency-Key': clientRequestId}
          : null,
    );
  }

  Future<Map<String, dynamic>> broadcastAlert({
    required String taluka,
    required String title,
    required String severity,
    required String message,
    String source = 'Authority Mobile Command',
    String? clientRequestId,
  }) async {
    return _postJson(
      '/alerts/broadcast',
      {
        'taluka': taluka,
        'title': title,
        'severity': severity,
        'message': message,
        'source': source,
        if (clientRequestId != null) 'client_request_id': clientRequestId,
      },
      extraHeaders: clientRequestId != null
          ? {'X-Idempotency-Key': clientRequestId}
          : null,
    );
  }

  Future<Map<String, dynamic>> updateRescueTeamStatus({
    required String teamId,
    required String status,
    String? clientRequestId,
  }) async {
    return _postJson(
      '/resources/teams/${Uri.encodeComponent(teamId)}/status',
      {
        'status': status,
        if (clientRequestId != null) 'client_request_id': clientRequestId,
      },
      extraHeaders: clientRequestId != null
          ? {'X-Idempotency-Key': clientRequestId}
          : null,
    );
  }

  /// Fetches risk-triaged incidents and critical notifications (`GET /incidents/authority-queue`).
  Future<Map<String, dynamic>?> fetchAuthorityIncidentQueue({String? taluka}) async {
    try {
      final data = await _getJson(
        '/incidents/authority-queue',
        queryParameters: (taluka != null && taluka.trim().isNotEmpty)
            ? {'taluka': taluka.trim()}
            : null,
      );
      if (data is Map<String, dynamic>) return data;
    } catch (_) {}
    return null;
  }

  /// Authority verifies, rejects, escalates, resolves, or revalidates an incident.
  Future<Map<String, dynamic>> verifyIncident({
    required String incidentId,
    required String action,
    required String role,
    required String verifiedBy,
    String? severity,
    String notes = '',
    String? alertTitle,
    String? alertMessage,
    String? clientRequestId,
  }) async {
    return _postJson(
      '/incidents/${Uri.encodeComponent(incidentId)}/verify',
      {
        'action': action,
        'role': role,
        'verified_by': verifiedBy,
        if (severity != null) 'severity': severity,
        'notes': notes,
        if (alertTitle != null) 'alert_title': alertTitle,
        if (alertMessage != null) 'alert_message': alertMessage,
      },
      extraHeaders: clientRequestId != null
          ? {'X-Idempotency-Key': clientRequestId}
          : null,
    );
  }

  /// Fetches configurable risk classification rules (`GET /incidents/classification-rules`).
  Future<List<Map<String, dynamic>>> fetchClassificationRules() async {
    final data = await _getJson('/incidents/classification-rules');
    if (data is Map<String, dynamic> && data['rules'] is List) {
      return (data['rules'] as List)
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
    }
    return const [];
  }

  /// Updates or adds a classification rule (`PUT /incidents/classification-rules`).
  Future<Map<String, dynamic>> upsertClassificationRule(
    Map<String, dynamic> rule,
  ) async {
    return _putJson('/incidents/classification-rules', rule);
  }

  Future<Map<String, dynamic>> updateShelterOccupancy({
    required String shelterId,
    required int occupiedBeds,
    required bool isOperational,
    String? clientRequestId,
  }) async {
    return _postJson(
      '/shelters/update',
      {
        'id': shelterId,
        'occupied_beds': occupiedBeds,
        'current_occupancy': occupiedBeds,
        'status': isOperational ? 'Active' : 'Closed',
        if (clientRequestId != null) 'client_request_id': clientRequestId,
      },
      extraHeaders: clientRequestId != null
          ? {'X-Idempotency-Key': clientRequestId}
          : null,
    );
  }
}
