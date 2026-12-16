import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/offline/authority_connectivity_service.dart';
import '../core/offline/authority_offline_database.dart';
import '../core/offline/authority_sync_engine.dart';
import '../core/offline/authority_sync_models.dart';
import '../models/authority_alert_model.dart';
import '../models/authority_profile_model.dart';
import '../models/incident_ticket_model.dart';
import '../models/monitoring_basin_model.dart';
import '../models/rescue_team_model.dart';
import '../models/safe_zone_admin_model.dart';
import '../models/sos_ticket_model.dart';
import '../services/authority_api_service.dart';
import '../services/authority_data_service.dart';

/// Offline-first Command State Provider for the SAHAAY Authority Portal.
///
/// Hydrates cached operational snapshots immediately from SQLite, refreshes
/// live data from FastAPI (`GET /authority/dashboard`), queues offline SOS/alert/
/// team/shelter mutations with unique idempotency keys, and purges officer scope
/// cleanly on logout.
class AuthorityAppProvider extends ChangeNotifier {
  AuthorityAppProvider({
    AuthorityDataService? dataService,
    AuthorityApiService? apiService,
    AuthorityOfflineDatabase? offlineDatabase,
    AuthorityConnectivityService? connectivityService,
    AuthoritySyncEngine? syncEngine,
    this.enableAutoSync = true,
  })  : _dataService = dataService ?? AuthorityDataService(),
        _apiService = apiService ?? AuthorityApiService(),
        _db = offlineDatabase ?? AuthorityOfflineDatabase() {
    _connectivity = connectivityService ??
        AuthorityConnectivityService(reachabilityProbe: _apiService.checkHealth);
    _syncEngine = syncEngine ??
        AuthoritySyncEngine(
          database: _db,
          connectivity: _connectivity,
        );
    _syncEngine.onSyncOperation = _executeQueuedOp;
    _connectivity.addListener(_onChildChanged);
    _syncEngine.addListener(_onChildChanged);

    _profile = _dataService.getDefaultProfile();
    _basins = _dataService.getSampleMonitoringBasins();
    _sosTickets = List<SosTicket>.from(_dataService.getSampleSosTickets());
    _incidents = List<IncidentTicket>.from(_dataService.getSampleIncidents());
    _alerts = List<AuthorityAlert>.from(_dataService.getSampleAlerts());
    _rescueTeams = List<RescueTeam>.from(_dataService.getSampleRescueTeams());
    _safeZones = List<SafeZoneAdmin>.from(_dataService.getSampleSafeZones());
  }

  final AuthorityDataService _dataService;
  final AuthorityApiService _apiService;
  final AuthorityOfflineDatabase _db;
  final bool enableAutoSync;

  late final AuthorityConnectivityService _connectivity;
  late final AuthoritySyncEngine _syncEngine;

  static const String _cacheKeyDashboard = 'authority_command_dashboard_v1';
  static const String _cacheKeyProfile = 'authority_officer_profile_v1';

  int _currentTabIndex = 0;
  bool _initialized = false;
  bool _isSyncingDashboard = false;
  bool _isShowingCached = false;
  DateTime? _lastSyncAt;
  String? _lastError;

  late AuthorityProfile _profile;
  late List<MonitoringBasin> _basins;
  late List<SosTicket> _sosTickets;
  late List<IncidentTicket> _incidents;
  late List<AuthorityAlert> _alerts;
  late List<RescueTeam> _rescueTeams;
  late List<SafeZoneAdmin> _safeZones;
  List<Map<String, dynamic>> _authorityNotifications = const [];
  List<Map<String, dynamic>> _classificationRules = const [];

  AuthorityConnectivityService get connectivity => _connectivity;
  AuthoritySyncEngine get syncEngine => _syncEngine;
  AuthorityNetworkStatus get networkStatus => _connectivity.status;
  bool get isOffline => _connectivity.isOffline;
  bool get isSyncing => _isSyncingDashboard || _syncEngine.isSyncing;
  bool get isShowingCached => _isShowingCached;
  DateTime? get lastSyncAt => _lastSyncAt ?? _syncEngine.lastSuccessfulSyncAt;
  String? get lastError => _lastError;
  int get pendingSyncCount => _syncEngine.pendingCount;
  int get failedSyncCount => _syncEngine.failedCount;

  int get currentTabIndex => _currentTabIndex;
  AuthorityProfile get profile => _profile;
  List<MonitoringBasin> get basins => List.unmodifiable(_basins);
  List<SosTicket> get sosTickets => List.unmodifiable(_sosTickets);
  List<IncidentTicket> get incidents => List.unmodifiable(_incidents);
  List<AuthorityAlert> get alerts => List.unmodifiable(_alerts);
  List<RescueTeam> get rescueTeams => List.unmodifiable(_rescueTeams);
  List<SafeZoneAdmin> get safeZones => List.unmodifiable(_safeZones);
  List<Map<String, dynamic>> get authorityNotifications =>
      List.unmodifiable(_authorityNotifications);
  List<Map<String, dynamic>> get classificationRules =>
      List.unmodifiable(_classificationRules);

  int get pendingSosCount =>
      _sosTickets.where((s) => s.status == SosTicketStatus.pending).length;

  int get openIncidentsCount =>
      _incidents
          .where((i) =>
              i.status != IncidentStatus.resolved &&
              i.status != IncidentStatus.rejected)
          .length;

  int get criticalUnverifiedCount =>
      _incidents.where((i) => i.status == IncidentStatus.communityReported).length;

  int get pendingVerificationCount =>
      _incidents.where((i) => i.isPendingReview).length;

  int get staleIncidentsCount => _incidents.where((i) => i.isStale).length;

  String get _resolvedAuthorityRole {
    final lower = _profile.role.toLowerCase();
    if (lower.contains('district') || lower.contains('ddmo') || lower.contains('admin')) {
      return 'DISTRICT_AUTHORITY';
    }
    return 'TALUKA_AUTHORITY';
  }

  int get totalAvailableBeds =>
      _safeZones.fold<int>(0, (sum, z) => sum + z.availableBeds);

  void _onChildChanged() {
    notifyListeners();
  }

  Future<void> initializeCommandCenter() async {
    if (_initialized) return;
    _initialized = true;
    await _connectivity.start();
    await _syncEngine.bindOfficer(_profile.officerId);
    await hydrateFromCache();
    if (enableAutoSync) {
      await refreshCommandDashboard();
    }
  }

  Future<void> hydrateFromCache() async {
    await _db.pruneExpired();
    final officerRecord = await _db.getCache(
      key: _cacheKeyProfile,
      userScope: _profile.officerId,
      allowExpired: true,
    );
    if (officerRecord != null) {
      try {
        final decoded = jsonDecode(officerRecord.payloadJson);
        if (decoded is Map<String, dynamic>) {
          _profile = AuthorityProfile.fromJson(decoded);
        }
      } catch (_) {}
    }

    final dashRecord = await _db.getCache(
      key: _cacheKeyDashboard,
      allowExpired: true,
    );
    if (dashRecord != null) {
      try {
        final decoded = jsonDecode(dashRecord.payloadJson);
        if (decoded is Map<String, dynamic>) {
          _applyCachedMap(decoded);
          _lastSyncAt = dashRecord.syncedAt;
          _isShowingCached = true;
          notifyListeners();
        }
      } catch (_) {}
    }
  }

  void _applyCachedMap(Map<String, dynamic> map) {
    final basinsRaw = map['basins'];
    if (basinsRaw is List && basinsRaw.isNotEmpty) {
      _basins = basinsRaw
          .whereType<Map>()
          .map((m) => MonitoringBasin.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    final alertsRaw = map['alerts'];
    if (alertsRaw is List && alertsRaw.isNotEmpty) {
      _alerts = alertsRaw
          .whereType<Map>()
          .map((m) => AuthorityAlert.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    final sosRaw = map['sosTickets'];
    if (sosRaw is List && sosRaw.isNotEmpty) {
      _sosTickets = sosRaw
          .whereType<Map>()
          .map((m) => SosTicket.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    final sheltersRaw = map['safeZones'];
    if (sheltersRaw is List && sheltersRaw.isNotEmpty) {
      _safeZones = sheltersRaw
          .whereType<Map>()
          .map((m) => SafeZoneAdmin.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    final teamsRaw = map['rescueTeams'];
    if (teamsRaw is List && teamsRaw.isNotEmpty) {
      _rescueTeams = teamsRaw
          .whereType<Map>()
          .map((m) => RescueTeam.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    final incRaw = map['incidents'];
    if (incRaw is List && incRaw.isNotEmpty) {
      _incidents = incRaw
          .whereType<Map>()
          .map((m) => IncidentTicket.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
  }

  Future<void> _saveDashboardCache() async {
    final payload = {
      'basins': _basins.map((b) => b.toJson()).toList(),
      'alerts': _alerts.map((a) => a.toJson()).toList(),
      'sosTickets': _sosTickets.map((s) => s.toJson()).toList(),
      'safeZones': _safeZones.map((z) => z.toJson()).toList(),
      'rescueTeams': _rescueTeams.map((t) => t.toJson()).toList(),
      'incidents': _incidents.map((i) => i.toJson()).toList(),
    };
    await _db.putCache(
      key: _cacheKeyDashboard,
      category: 'command_dashboard',
      payloadJson: jsonEncode(payload),
      ttl: const Duration(hours: 24),
    );
  }

  Future<void> refreshCommandDashboard() async {
    if (_isSyncingDashboard) return;
    _isSyncingDashboard = true;
    _lastError = null;
    notifyListeners();

    try {
      await _syncEngine.syncPendingOperations();
      final bundle = await _apiService.fetchCommandDashboard(limit: 50);
      if (bundle != null) {
        if (bundle.basins.isNotEmpty) _basins = bundle.basins;
        if (bundle.alerts.isNotEmpty) _alerts = bundle.alerts;
        if (bundle.sosTickets.isNotEmpty) _sosTickets = bundle.sosTickets;
        if (bundle.shelters.isNotEmpty) _safeZones = bundle.shelters;
        if (bundle.rescueTeams.isNotEmpty) _rescueTeams = bundle.rescueTeams;
        if (bundle.incidents.isNotEmpty) _incidents = bundle.incidents;
        if (bundle.authorityNotifications.isNotEmpty) {
          _authorityNotifications = bundle.authorityNotifications;
        }
        _lastSyncAt = DateTime.now();
        _isShowingCached = false;
        _connectivity.reportNetworkSuccess();
        await _saveDashboardCache();
      }
      final queueData = await _apiService.fetchAuthorityIncidentQueue();
      if (queueData != null) {
        final qIncidents = ((queueData['incidents'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(IncidentTicket.fromJson)
            .toList();
        if (qIncidents.isNotEmpty) _incidents = qIncidents;
        final qNotifs = ((queueData['notifications'] as List?) ?? const [])
            .whereType<Map>()
            .map((n) => Map<String, dynamic>.from(n))
            .toList();
        if (qNotifs.isNotEmpty) _authorityNotifications = qNotifs;
      }
    } catch (err) {
      _lastError = err.toString();
      if (_isNetworkExceptionOnly(err)) {
        _connectivity.reportNetworkFailure();
      }
      _isShowingCached = true;
    } finally {
      _isSyncingDashboard = false;
      notifyListeners();
    }
  }

  Future<void> syncPendingNow() async {
    await _connectivity.probeBackendReachability(force: true);
    await _syncEngine.syncPendingOperations(ignoreBackoff: true);
    await refreshCommandDashboard();
  }

  void setTabIndex(int index) {
    if (_currentTabIndex == index) return;
    _currentTabIndex = index;
    notifyListeners();
  }

  void updateLoginTemplate({
    required String officerName,
    required String role,
    required String jurisdiction,
  }) {
    _profile = _profile.copyWith(
      name: officerName.trim().isEmpty ? _profile.name : officerName.trim(),
      role: role,
      jurisdiction: jurisdiction,
    );
    unawaited(
      _db.putCache(
        key: _cacheKeyProfile,
        category: 'officer_profile',
        userScope: _profile.officerId,
        payloadJson: jsonEncode(_profile.toJson()),
      ),
    );
    unawaited(_syncEngine.bindOfficer(_profile.officerId));
    notifyListeners();
    if (enableAutoSync && !_initialized) {
      unawaited(initializeCommandCenter());
    }
  }

  void setJurisdiction(String jurisdiction) {
    _profile = _profile.copyWith(jurisdiction: jurisdiction);
    unawaited(
      _db.putCache(
        key: _cacheKeyProfile,
        category: 'officer_profile',
        userScope: _profile.officerId,
        payloadJson: jsonEncode(_profile.toJson()),
      ),
    );
    notifyListeners();
  }

  Future<void> updateSosStatus(String id, SosTicketStatus newStatus) async {
    _sosTickets = _sosTickets
        .map((t) => t.id == id ? t.copyWith(status: newStatus) : t)
        .toList();
    notifyListeners();
    await _saveDashboardCache();

    final statusString = switch (newStatus) {
      SosTicketStatus.dispatched => 'DISPATCHED',
      SosTicketStatus.resolved => 'RESOLVED',
      SosTicketStatus.pending => 'PENDING',
    };
    await _dispatchOrQueue(
      type: AuthorityQueuedOpType.sosUpdate,
      payload: {'sosId': id, 'status': statusString},
    );
  }

  Future<void> updateIncidentStatus(String id, IncidentStatus newStatus) async {
    final action = switch (newStatus) {
      IncidentStatus.verified => 'verify',
      IncidentStatus.rejected => 'reject',
      IncidentStatus.inProgress => 'in_progress',
      IncidentStatus.resolved => 'resolve',
      _ => 'revalidate',
    };
    await verifyIncidentAction(incidentId: id, action: action);
  }

  /// Authority verification / triage workflow (`verify`, `reject`, `escalate`,
  /// `resolve`, `in_progress`, `revalidate`) with offline command queuing & audit log.
  Future<void> verifyIncidentAction({
    required String incidentId,
    required String action,
    String notes = '',
    String? severity,
  }) async {
    final cleanAction = action.trim().toLowerCase();
    final nextStatus = switch (cleanAction) {
      'verify' || 'verified' || 'approve' || 'escalate' => IncidentStatus.verified,
      'reject' || 'rejected' => IncidentStatus.rejected,
      'in_progress' => IncidentStatus.inProgress,
      'resolve' || 'resolved' => IncidentStatus.resolved,
      _ => null,
    };
    final actorName = _profile.name;
    final actorRole = _resolvedAuthorityRole;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    _incidents = _incidents.map((t) {
      if (t.id != incidentId) return t;
      final effectiveStatus = nextStatus ??
          (t.status == IncidentStatus.communityReported
              ? IncidentStatus.communityReported
              : IncidentStatus.verified);
      final nextHistory = <Map<String, dynamic>>[
        {
          'action': cleanAction,
          'actor_name': actorName,
          'actor_role': actorRole,
          'previous_status': t.status.name,
          'new_status': effectiveStatus.name,
          'notes': notes,
          'created_at': nowIso,
        },
        ...t.verificationHistory,
      ];
      return t.copyWith(
        status: effectiveStatus,
        severity: severity ?? t.severity,
        isStale: false,
        staleReason: null,
        officialWarning: cleanAction == 'escalate' ? true : t.officialWarning,
        verifiedBy: actorName,
        authorityNotes: notes.isNotEmpty ? notes : t.authorityNotes,
        verificationHistory: nextHistory,
      );
    }).toList();
    notifyListeners();
    await _saveDashboardCache();

    await _dispatchOrQueue(
      type: AuthorityQueuedOpType.incidentVerify,
      payload: {
        'incidentId': incidentId,
        'action': cleanAction,
        'role': actorRole,
        'verifiedBy': actorName,
        if (severity != null) 'severity': severity,
        'notes': notes,
      },
    );
  }

  Future<void> loadClassificationRules() async {
    try {
      final rules = await _apiService.fetchClassificationRules();
      _classificationRules = rules;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> saveClassificationRule(Map<String, dynamic> rule) async {
    final payload = {
      ...rule,
      'role': _resolvedAuthorityRole,
      'updated_by': _profile.name,
    };
    await _apiService.upsertClassificationRule(payload);
    await loadClassificationRules();
  }

  Future<void> addTemplateAlert(AuthorityAlert alert) async {
    _alerts.insert(0, alert);
    notifyListeners();
    await _saveDashboardCache();

    await _dispatchOrQueue(
      type: AuthorityQueuedOpType.alertBroadcast,
      payload: {
        'taluka': alert.taluka,
        'title': alert.title,
        'severity': alert.severity,
        'message': alert.message,
      },
    );
  }

  Future<void> updateRescueTeamStatus(String id, String status) async {
    _rescueTeams = _rescueTeams
        .map((u) => u.id == id ? u.copyWith(status: status) : u)
        .toList();
    notifyListeners();
    await _saveDashboardCache();

    await _dispatchOrQueue(
      type: AuthorityQueuedOpType.rescueDispatch,
      payload: {'teamId': id, 'status': status},
    );
  }

  Future<void> toggleSafeZoneOperational(String id, bool isOperational) async {
    SafeZoneAdmin? updatedZone;
    _safeZones = _safeZones.map((z) {
      if (z.id != id) return z;
      updatedZone = z.copyWith(isOperational: isOperational);
      return updatedZone!;
    }).toList();
    notifyListeners();
    await _saveDashboardCache();

    if (updatedZone != null) {
      await _dispatchOrQueue(
        type: AuthorityQueuedOpType.shelterOccupancy,
        payload: {
          'shelterId': updatedZone!.id,
          'occupiedBeds': updatedZone!.occupiedBeds,
          'isOperational': updatedZone!.isOperational,
        },
      );
    }
  }

  Future<void> adjustSafeZoneOccupancy(String id, int delta) =>
      updateShelterOccupancy(id, delta);

  Future<void> updateShelterOccupancy(String id, int delta) async {
    SafeZoneAdmin? updatedZone;
    _safeZones = _safeZones.map((z) {
      if (z.id != id) return z;
      final next = (z.occupiedBeds + delta).clamp(0, z.totalCapacity);
      updatedZone = z.copyWith(occupiedBeds: next);
      return updatedZone!;
    }).toList();
    notifyListeners();
    await _saveDashboardCache();

    if (updatedZone != null) {
      await _dispatchOrQueue(
        type: AuthorityQueuedOpType.shelterOccupancy,
        payload: {
          'shelterId': updatedZone!.id,
          'occupiedBeds': updatedZone!.occupiedBeds,
          'isOperational': updatedZone!.isOperational,
        },
      );
    }
  }

  Future<void> _dispatchOrQueue({
    required AuthorityQueuedOpType type,
    required Map<String, dynamic> payload,
  }) async {
    final reqId = AuthorityOfflineDatabase.generateRequestId(type.dbValue);
    final now = DateTime.now();
    await _syncEngine.bindOfficer(_profile.officerId);

    if (enableAutoSync && !_connectivity.isOffline) {
      try {
        final result = await _sendCommandToBackend(type, payload, reqId);
        if (result.succeeded) {
          _lastSyncAt = DateTime.now();
          _connectivity.reportNetworkSuccess();
          notifyListeners();
          return;
        }
        if (!result.isTransientError) {
          _lastError = result.errorMessage;
          notifyListeners();
          return;
        }
      } catch (err) {
        if (_isNetworkExceptionOnly(err)) {
          _connectivity.reportNetworkFailure();
        }
      }
    }

    await _syncEngine.enqueue(
      AuthorityQueuedOp(
        requestId: reqId,
        userId: _profile.officerId,
        type: type,
        status: AuthorityOpStatus.pending,
        payload: payload,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<AuthoritySyncResult> _executeQueuedOp(AuthorityQueuedOp op) {
    return _sendCommandToBackend(op.type, op.payload, op.requestId);
  }

  Future<AuthoritySyncResult> _sendCommandToBackend(
    AuthorityQueuedOpType type,
    Map<String, dynamic> p,
    String requestId,
  ) async {
    try {
      switch (type) {
        case AuthorityQueuedOpType.sosUpdate:
          await _apiService.updateSosStatus(
            sosId: (p['sosId'] ?? '').toString(),
            status: (p['status'] ?? 'DISPATCHED').toString(),
            clientRequestId: requestId,
          );
          return AuthoritySyncResult.success(remoteId: p['sosId']?.toString());
        case AuthorityQueuedOpType.alertBroadcast:
          final res = await _apiService.broadcastAlert(
            taluka: (p['taluka'] ?? 'All').toString(),
            title: (p['title'] ?? '').toString(),
            severity: (p['severity'] ?? 'WARNING').toString(),
            message: (p['message'] ?? '').toString(),
            clientRequestId: requestId,
          );
          return AuthoritySyncResult.success(
            remoteId: (res['alert'] is Map)
                ? (res['alert'] as Map)['id']?.toString()
                : null,
          );
        case AuthorityQueuedOpType.rescueDispatch:
          await _apiService.updateRescueTeamStatus(
            teamId: (p['teamId'] ?? '').toString(),
            status: (p['status'] ?? 'Standby').toString(),
            clientRequestId: requestId,
          );
          return AuthoritySyncResult.success(remoteId: p['teamId']?.toString());
        case AuthorityQueuedOpType.shelterOccupancy:
          await _apiService.updateShelterOccupancy(
            shelterId: (p['shelterId'] ?? '').toString(),
            occupiedBeds: (p['occupiedBeds'] as num?)?.toInt() ?? 0,
            isOperational: (p['isOperational'] as bool?) ?? true,
            clientRequestId: requestId,
          );
          return AuthoritySyncResult.success(
            remoteId: p['shelterId']?.toString(),
          );
        case AuthorityQueuedOpType.incidentVerify:
          await _apiService.verifyIncident(
            incidentId: (p['incidentId'] ?? '').toString(),
            action: (p['action'] ?? 'verify').toString(),
            role: (p['role'] ?? _resolvedAuthorityRole).toString(),
            verifiedBy: (p['verifiedBy'] ?? _profile.name).toString(),
            severity: p['severity']?.toString(),
            notes: (p['notes'] ?? '').toString(),
            clientRequestId: requestId,
          );
          return AuthoritySyncResult.success(
            remoteId: p['incidentId']?.toString(),
          );
      }
    } catch (err) {
      if (_isTransientError(err)) {
        return AuthoritySyncResult.transientFailure(err.toString());
      }
      return AuthoritySyncResult.permanentFailure(err.toString());
    }
  }

  bool _isNetworkExceptionOnly(Object err) {
    if (err is AuthorityApiException) return err.isNetworkError;
    return err is TimeoutException ||
        err is SocketException ||
        err is http.ClientException;
  }

  bool _isTransientError(Object err) {
    if (err is AuthorityApiException) {
      return err.isNetworkError || (err.statusCode ?? 0) >= 500;
    }
    return err is TimeoutException ||
        err is SocketException ||
        err is http.ClientException;
  }

  /// Purges cached authority command snapshots and queued actions on logout.
  Future<void> logoutAndClearCache() async {
    await _db.clearOfficerScope(_profile.officerId);
    await _syncEngine.bindOfficer(null);
    _lastSyncAt = null;
    _isShowingCached = false;
    _initialized = false;
    _currentTabIndex = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _connectivity.removeListener(_onChildChanged);
    _syncEngine.removeListener(_onChildChanged);
    _syncEngine.dispose();
    _connectivity.dispose();
    super.dispose();
  }
}
