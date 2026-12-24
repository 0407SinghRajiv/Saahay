import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/camera/camera_capture_service.dart';
import '../core/constants/app_constants.dart';
import '../core/logging/app_logger.dart';
import '../core/offline/connectivity_service.dart';
import '../core/offline/offline_database_service.dart';
import '../core/offline/offline_sync_engine.dart';
import '../core/offline/sync_queue_models.dart';
import '../core/utils/geo_utils.dart';
import '../features/authentication/data/models/citizen_user_model.dart';
import '../features/incidents/data/repositories/incident_repository.dart';
import '../features/lost_found/data/repositories/lost_found_repository.dart';
import '../features/notifications/data/notification_repository.dart';
import '../features/safe_zones/data/safe_zone_repository.dart';
import '../models/alert_model.dart';
import '../models/citizen_notification_model.dart';
import '../models/citizen_profile_model.dart';
import '../models/flood_risk_model.dart';
import '../models/incident_report_model.dart';
import '../models/lost_found_model.dart';
import '../models/module_sync_state.dart';
import '../models/safe_zone_model.dart';
import '../models/safety_tip_model.dart';
import '../models/weather_model.dart';
import '../services/dashboard_cache_service.dart';
import '../services/location_service.dart';
import '../services/sahaay_api_service.dart';
import '../services/safety_tips_service.dart';

enum DataLoadState { idle, loading, loaded, error }

enum SosDeliveryStatus { idle, sending, queuedOffline, sent, failed }

/// Holds Citizen App feature state, GPS/location resolution, offline-first
/// SQLite cache hydration, priority SOS/incident sync queue, weather/flood/alert
/// feeds, Supabase shelters/incidents/lost&found sync, and user profile state.
class CitizenAppProvider extends ChangeNotifier {
  CitizenAppProvider({
    SahaayApiService? apiService,
    LocationService? locationService,
    DashboardCacheService? cacheService,
    SafetyTipsService? safetyTipsService,
    SafeZoneRepository? safeZoneRepository,
    IncidentRepository? incidentRepository,
    LostFoundRepository? lostFoundRepository,
    CitizenNotificationRepository? notificationRepository,
    CameraCaptureService? cameraService,
    ConnectivityService? connectivityService,
    OfflineSyncEngine? syncEngine,
    bool initialLoggedIn = false,
    this.enableAutoInit = true,
  })  : _apiService = apiService ?? SahaayApiService(),
        _locationService = locationService ?? const GeolocatorLocationService(),
        _cacheService = cacheService ?? DashboardCacheService(),
        _safetyTipsService = safetyTipsService ?? const SafetyTipsService(),
        _customSafeZoneRepository = safeZoneRepository,
        _customIncidentRepository = incidentRepository,
        _customLostFoundRepository = lostFoundRepository,
        _customNotificationRepository = notificationRepository,
        _customCameraService = cameraService,
        _isLoggedIn = initialLoggedIn {
    _connectivity = connectivityService ??
        ConnectivityService(
          reachabilityProbe: _apiService.checkHealth,
        );
    _syncEngine = syncEngine ??
        OfflineSyncEngine(
          database: _cacheService.database,
          connectivity: _connectivity,
        );
    _wireSyncHandlers();
    _connectivity.addListener(_onConnectivityOrSyncChanged);
    _connectivity.addOnReconnectListener(_handleBackendReconnected);
    _syncEngine.addListener(_onConnectivityOrSyncChanged);
    _initDefaults();
  }

  void _handleBackendReconnected({bool onlyRecoverable = false}) {
    if (_disposed || !_dashboardInitialized || !_isLoggedIn) {
      return;
    }
    if (_isInitializingDashboard) {
      _pendingReconnectRefresh = true;
      return;
    }
    final now = DateTime.now();
    if (_lastReconnectRefreshAt != null &&
        now.difference(_lastReconnectRefreshAt!) < const Duration(seconds: 5)) {
      return;
    }
    final shouldRefreshWeather = !onlyRecoverable ||
        _weatherModuleState.isCached ||
        (_weatherModuleState.isFailed && _lastWeatherErrorWasNetwork);
    final shouldRefreshFlood = !onlyRecoverable ||
        _floodRiskModuleState.isCached ||
        _riverDischargeModuleState.isCached ||
        (_floodRiskModuleState.isFailed && _lastFloodErrorWasNetwork);
    final shouldRefreshAlerts = !onlyRecoverable ||
        _alertsModuleState.isCached ||
        (_alertsModuleState.isFailed && _lastAlertsErrorWasNetwork);

    if (!shouldRefreshWeather && !shouldRefreshFlood && !shouldRefreshAlerts) {
      return;
    }

    _lastReconnectRefreshAt = now;
    _cancelAllModuleRetries();
    AppLogger.info('NET', 'triggering_post_reconnect_refresh');
    if (shouldRefreshWeather) {
      unawaited(loadWeather(_selectedTaluka, force: true));
    }
    if (shouldRefreshFlood) {
      unawaited(loadFloodRisk(_selectedTaluka, force: true));
    }
    if (shouldRefreshAlerts) {
      unawaited(loadAlerts(_selectedTaluka, force: true));
    }
    if (!onlyRecoverable) {
      unawaited(loadMapOverview(force: true));
      unawaited(loadShelters(force: true));
      unawaited(loadPublicMapIncidents(force: true));
      unawaited(loadNotifications(force: true));
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _wireSyncHandlers() {
    _syncEngine.onSyncSos = _executeQueuedSos;
    _syncEngine.onSyncIncident = _executeQueuedIncident;
    _syncEngine.onSyncLostFound = _executeQueuedLostFound;
  }

  void _onConnectivityOrSyncChanged() {
    _safeNotify();
  }

  void _initDefaults() {
    _profile = const CitizenProfile(
      id: '',
      fullName: '',
      phone: '',
      email: '',
      role: 'Resident',
      taluka: 'Chiplun',
      emergencyContact: '112 / 1077',
    );
    _alerts = const [];
    _districtAlerts = const [];
    _safeZones = const [];
    _incidents = const [];
    _publicMapIncidents = const [];
    _notifications = const [];
    _lostFoundEntries = const [];
    _selectedTaluka = _profile.taluka;
  }

  final SahaayApiService _apiService;
  final LocationService _locationService;
  final DashboardCacheService _cacheService;
  final SafetyTipsService _safetyTipsService;
  final SafeZoneRepository? _customSafeZoneRepository;
  final IncidentRepository? _customIncidentRepository;
  final LostFoundRepository? _customLostFoundRepository;
  final CitizenNotificationRepository? _customNotificationRepository;
  final CameraCaptureService? _customCameraService;
  final bool enableAutoInit;

  late final ConnectivityService _connectivity;
  late final OfflineSyncEngine _syncEngine;

  SafeZoneRepository? _lazySafeZoneRepo;
  IncidentRepository? _lazyIncidentRepo;
  LostFoundRepository? _lazyLostFoundRepo;
  CitizenNotificationRepository? _lazyNotificationRepo;
  CameraCaptureService? _lazyCameraService;

  bool get _hasSupabase {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  SafeZoneRepository? get _safeZoneRepo {
    if (_customSafeZoneRepository != null) return _customSafeZoneRepository;
    if (!_hasSupabase) return null;
    return _lazySafeZoneRepo ??= SupabaseSafeZoneRepository();
  }

  IncidentRepository? get _incidentRepo {
    if (_customIncidentRepository != null) return _customIncidentRepository;
    if (!_hasSupabase) return null;
    return _lazyIncidentRepo ??= SupabaseIncidentRepository();
  }

  LostFoundRepository? get _lostFoundRepo {
    if (_customLostFoundRepository != null) return _customLostFoundRepository;
    if (!_hasSupabase) return null;
    return _lazyLostFoundRepo ??= SupabaseLostFoundRepository();
  }

  CitizenNotificationRepository? get _notificationRepo {
    if (_customNotificationRepository != null) {
      return _customNotificationRepository;
    }
    if (!_hasSupabase) return null;
    return _lazyNotificationRepo ??= SupabaseNotificationRepository();
  }

  CameraCaptureService get cameraService =>
      _customCameraService ??
      (_lazyCameraService ??=
          ImagePickerCameraService(locationService: _locationService));

  int _currentTabIndex = 0;
  bool _isLoggedIn;
  late String _selectedTaluka;
  late CitizenProfile _profile;
  late List<DisasterAlert> _alerts;
  late List<DisasterAlert> _districtAlerts;
  late List<SafeZone> _safeZones;
  late List<IncidentReport> _incidents;
  late List<IncidentReport> _publicMapIncidents;
  late List<CitizenNotification> _notifications;
  final Map<String, String> _myVotedIncidentActions = {};
  final Set<String> _inFlightVoteIncidentIds = {};
  int _communityConfirmThreshold =
      IncidentReport.defaultCommunityConfirmThreshold;
  late List<LostFoundEntry> _lostFoundEntries;

  bool _smsAlertsEnabled = true;
  bool _locationSharingPreviewEnabled = true;
  String? _syncedUserId;
  CitizenUser? _authenticatedUser;

  // Realtime cleanup callbacks
  void Function()? _safeZoneUnsub;
  void Function()? _incidentsUnsub;
  void Function()? _publicIncidentsUnsub;
  void Function()? _notificationsUnsub;
  void Function()? _lostFoundUnsub;

  // Dashboard initialization, single-flight & cooldown guards
  bool _disposed = false;
  bool _dashboardInitialized = false;
  bool _isInitializingDashboard = false;
  bool _pendingReconnectRefresh = false;
  bool _lastWeatherErrorWasNetwork = false;
  bool _lastFloodErrorWasNetwork = false;
  bool _lastAlertsErrorWasNetwork = false;
  DateTime? _lastReconnectRefreshAt;
  bool _hasAttemptedLocation = false;
  bool _isBackgroundSyncing = false;
  bool _isSubmittingIncident = false;
  String? _activeLoadTaluka;
  Future<void>? _inFlightWeather;
  Future<void>? _inFlightFlood;
  Future<void>? _inFlightAlerts;
  Future<void>? _inFlightMapOverview;
  Future<void>? _inFlightShelters;
  Future<void>? _inFlightIncidents;
  Future<void>? _inFlightPublicMapIncidents;
  Future<void>? _inFlightNotifications;
  Future<void>? _inFlightLostFound;
  Future<void>? _inFlightDashboardBundle;

  static const Duration _softRefreshCooldown = Duration(seconds: 15);
  static const Duration _mapOverviewStaleAfter = Duration(minutes: 15);
  static const Duration _resumeStaleAfter = Duration(minutes: 5);
  static const Duration _moduleRetryBaseDelay = Duration(seconds: 5);
  static const Duration _moduleRetryMaxDelay = Duration(seconds: 60);
  static const int _maxModuleRetries = 4;

  final Map<String, Timer> _moduleRetryTimers = <String, Timer>{};
  final Map<String, int> _moduleRetryAttempts = <String, int>{};

  DateTime? _lastSyncAt;
  DateTime? _weatherSyncedAt;
  DateTime? _riverDischargeSyncedAt;
  DateTime? _floodRiskSyncedAt;
  DateTime? _riverHistorySyncedAt;
  DateTime? _alertsSyncedAt;
  DateTime? _sheltersSyncedAt;
  DateTime? _incidentsSyncedAt;
  DateTime? _publicMapIncidentsSyncedAt;
  DateTime? _notificationsSyncedAt;
  DateTime? _lostFoundSyncedAt;
  DateTime? _mapOverviewSyncedAt;

  bool _isRiverDischargeCached = false;
  bool _isFloodRiskCached = false;
  bool _isRiverHistoryCached = false;
  bool _isAlertsCached = false;
  bool _isSheltersCached = false;
  bool _isIncidentsCached = false;
  bool _isPublicMapIncidentsCached = false;
  bool _isNotificationsCached = false;
  bool _isLostFoundCached = false;
  bool _isMapOverviewCached = false;
  DateTime? _dashboardBundleSyncedAt;

  // Independent module sync states (6 citizen-facing modules)
  ModuleSyncState _weatherModuleState = const ModuleSyncState.initial();
  ModuleSyncState _riverDischargeModuleState = const ModuleSyncState.initial();
  ModuleSyncState _floodRiskModuleState = const ModuleSyncState.initial();
  ModuleSyncState _riverHistoryModuleState = const ModuleSyncState.initial();
  ModuleSyncState _alertsModuleState = const ModuleSyncState.initial();
  ModuleSyncState _emergencyInfoModuleState = const ModuleSyncState.initial();

  // River history independent state
  DataLoadState _riverHistoryState = DataLoadState.idle;
  String? _riverHistoryError;

  // Location state
  LocationStateStatus _locationStatus = LocationStateStatus.initial;
  bool _isRefreshingLocation = false;
  String? _locationLabel;
  double? _currentLat;
  double? _currentLong;
  DateTime? _lastGpsFixAt;
  double? _lastGpsAccuracyMeters;
  String? _locationErrorMessage;
  bool _isRatnagiriDistrict = true;

  // Weather state
  DataLoadState _weatherState = DataLoadState.idle;
  TalukaWeather? _weather;
  String? _weatherError;

  // Flood risk state (GloFAS + ML)
  DataLoadState _floodRiskState = DataLoadState.idle;
  CombinedFloodRisk? _floodRisk;
  String? _floodRiskError;

  // Active alerts state
  DataLoadState _alertsState = DataLoadState.idle;
  String? _alertsError;
  final Set<String> _seenAlertIds = <String>{};

  // District overview for Disaster Map tab
  DataLoadState _mapOverviewState = DataLoadState.idle;
  Map<String, TalukaOverview> _talukaOverviews = const {};
  String? _mapOverviewError;
  String? _focusedIncidentId;

  // Safe zones state
  DataLoadState _sheltersState = DataLoadState.idle;
  String? _sheltersError;

  // Incident reports state
  DataLoadState _incidentsState = DataLoadState.idle;
  String? _incidentsError;

  // Lost & Found state
  DataLoadState _lostFoundState = DataLoadState.idle;
  String? _lostFoundError;

  // Community incident notifications state
  DataLoadState _notificationsState = DataLoadState.idle;
  String? _notificationsError;

  // Safety tips selection
  SafetyDisasterCategory _selectedSafetyCategory = SafetyDisasterCategory.flood;

  // SOS delivery state
  static const Duration _freshGpsMaxAge = Duration(seconds: 60);
  static const Duration _sosGpsWaitWithFallback = Duration(seconds: 4);
  static const Duration _sosGpsWaitNoFallback = Duration(seconds: 6);
  bool _isSendingSos = false;
  SosDeliveryStatus _sosDeliveryStatus = SosDeliveryStatus.idle;
  String? _lastSosId;
  String? _lastSosError;
  DateTime? _lastSosTimestamp;
  String? _lastSosLocationSummary;

  // Getters
  ConnectivityService get connectivity => _connectivity;
  OfflineSyncEngine get syncEngine => _syncEngine;
  NetworkStatus get networkStatus => _connectivity.status;
  BackendAvailability get backendAvailability =>
      _connectivity.backendAvailability;
  bool get isOffline => _connectivity.isOffline;
  bool get isReconnecting => _connectivity.isReconnecting;
  bool get isBackgroundSyncing => _isBackgroundSyncing || _syncEngine.isSyncing;
  bool get isSubmittingIncident => _isSubmittingIncident;
  DateTime? get lastSyncAt => _lastSyncAt ?? _syncEngine.lastSuccessfulSyncAt;
  DateTime? get weatherSyncedAt => _weatherSyncedAt;
  DateTime? get riverDischargeSyncedAt => _riverDischargeSyncedAt;
  DateTime? get floodRiskSyncedAt => _floodRiskSyncedAt;
  DateTime? get riverHistorySyncedAt => _riverHistorySyncedAt;
  DateTime? get alertsSyncedAt => _alertsSyncedAt;
  DateTime? get sheltersSyncedAt => _sheltersSyncedAt;
  DateTime? get incidentsSyncedAt => _incidentsSyncedAt;
  DateTime? get lostFoundSyncedAt => _lostFoundSyncedAt;
  DateTime? get mapOverviewSyncedAt => _mapOverviewSyncedAt;
  bool get isRiverDischargeCached => _isRiverDischargeCached;
  bool get isFloodRiskCached => _isFloodRiskCached;
  bool get isRiverHistoryCached => _isRiverHistoryCached;
  bool get isAlertsCached => _isAlertsCached;
  bool get isSheltersCached => _isSheltersCached;
  bool get isIncidentsCached => _isIncidentsCached;
  bool get isPublicMapIncidentsCached => _isPublicMapIncidentsCached;
  bool get isNotificationsCached => _isNotificationsCached;
  DateTime? get notificationsSyncedAt => _notificationsSyncedAt;
  DataLoadState get riverHistoryState => _riverHistoryState;
  String? get riverHistoryError => _riverHistoryError;

  ModuleSyncState get weatherModuleState => _weatherModuleState;
  ModuleSyncState get riverDischargeModuleState => _riverDischargeModuleState;
  ModuleSyncState get floodRiskModuleState => _floodRiskModuleState;
  ModuleSyncState get riverHistoryModuleState => _riverHistoryModuleState;
  ModuleSyncState get alertsModuleState => _alertsModuleState;
  ModuleSyncState get emergencyInfoModuleState => _emergencyInfoModuleState;

  /// Latest genuine timestamp across monitoring modules (weather, discharge,
  /// flood risk, alerts). Never fabricated and never overwritten by unrelated
  /// Supabase calls.
  DateTime? get dashboardLastSyncAt {
    final candidates = <DateTime>[
      if (_weatherSyncedAt != null && !(_weather?.isCached ?? true))
        _weatherSyncedAt!,
      if (_riverDischargeSyncedAt != null && !_isRiverDischargeCached)
        _riverDischargeSyncedAt!,
      if (_floodRiskSyncedAt != null && !_isFloodRiskCached)
        _floodRiskSyncedAt!,
      if (_alertsSyncedAt != null && !_isAlertsCached) _alertsSyncedAt!,
    ];
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.compareTo(a));
    return candidates.first;
  }
  DataLoadState get notificationsState => _notificationsState;
  String? get notificationsError => _notificationsError;
  List<CitizenNotification> get notifications =>
      List.unmodifiable(_notifications);
  int get unreadNotificationCount =>
      _notifications.where((n) => !n.isRead).length;
  bool get isLostFoundCached => _isLostFoundCached;
  bool get isMapOverviewCached => _isMapOverviewCached;

  int get pendingSyncCount => _syncEngine.pendingCount;
  int get failedSyncCount => _syncEngine.failedCount;
  List<QueuedSyncOperation> get pendingSosOps =>
      _syncEngine.pendingForType(QueuedOperationType.sos);
  List<QueuedSyncOperation> get pendingIncidentOps =>
      _syncEngine.pendingForType(QueuedOperationType.incident);
  List<QueuedSyncOperation> get pendingLostFoundOps =>
      _syncEngine.pendingForType(QueuedOperationType.lostFound);

  int get currentTabIndex => _currentTabIndex;
  bool get isLoggedIn => _isLoggedIn;
  String get selectedTaluka => _selectedTaluka;
  CitizenProfile get profile => _profile;
  CitizenUser? get authenticatedUser => _authenticatedUser;
  List<DisasterAlert> get alerts => List.unmodifiable(_alerts);
  List<DisasterAlert> get districtAlerts => List.unmodifiable(_districtAlerts);
  List<SafeZone> get safeZones => List.unmodifiable(_safeZones);
  List<IncidentReport> get incidents => List.unmodifiable(_incidents);
  List<IncidentReport> get publicMapIncidents =>
      List.unmodifiable(_publicMapIncidents);
  DateTime? get publicMapIncidentsSyncedAt => _publicMapIncidentsSyncedAt;
  String? myVoteForIncident(String incidentId) =>
      _myVotedIncidentActions[incidentId];
  int get communityConfirmThreshold => _communityConfirmThreshold;
  bool isSubmittingVoteForIncident(String incidentId) =>
      _inFlightVoteIncidentIds.contains(incidentId);

  /// Finds the live incident record matching a community notification so the
  /// Alert UI can display its photo, description, counts, and response controls.
  IncidentReport? findIncidentForNotification(CitizenNotification notification) {
    final targetId = notification.incidentId.trim();
    if (targetId.isEmpty) return null;
    for (final inc in _publicMapIncidents) {
      if (inc.id == targetId || inc.referenceId == targetId) return inc;
    }
    for (final inc in _incidents) {
      if (inc.id == targetId || inc.referenceId == targetId) return inc;
    }
    return null;
  }

  /// True when the currently signed-in citizen originally filed [incident].
  bool isOwnIncident(IncidentReport incident) {
    final uid = _syncedUserId;
    return uid != null && uid.isNotEmpty && incident.userId == uid;
  }
  String? get focusedIncidentId => _focusedIncidentId;

  /// Requests the Disaster Map tab to center on and open [incidentId].
  void focusIncidentOnMap(String incidentId, {bool switchToMapTab = true}) {
    final clean = incidentId.trim();
    if (clean.isEmpty) return;
    _focusedIncidentId = clean;
    if (switchToMapTab) {
      _currentTabIndex = 1;
    }
    notifyListeners();
    unawaited(loadPublicMapIncidents(force: true));
  }

  /// Clears any pending map focus request after the map opens the incident.
  void clearFocusedIncident() {
    if (_focusedIncidentId == null) return;
    _focusedIncidentId = null;
  }
  List<LostFoundEntry> get lostFoundEntries =>
      List.unmodifiable(_lostFoundEntries);
  bool get smsAlertsEnabled => _smsAlertsEnabled;
  bool get locationSharingPreviewEnabled => _locationSharingPreviewEnabled;

  LocationStateStatus get locationStatus => _locationStatus;
  bool get isRefreshingLocation => _isRefreshingLocation;
  String? get locationLabel => _locationLabel;
  double? get currentLat => _currentLat;
  double? get currentLong => _currentLong;
  String? get locationErrorMessage => _locationErrorMessage;
  bool get isRatnagiriDistrict => _isRatnagiriDistrict;
  String get apiBaseUrl => _apiService.baseUrl;

  DataLoadState get sheltersState => _sheltersState;
  String? get sheltersError => _sheltersError;

  DataLoadState get incidentsState => _incidentsState;
  String? get incidentsError => _incidentsError;

  DataLoadState get lostFoundState => _lostFoundState;
  String? get lostFoundError => _lostFoundError;

  Map<String, String> get jurisdictionHelplines =>
      AppConstants.helplinesForJurisdiction(
        taluka: _selectedTaluka,
        isRatnagiriDistrict: _isRatnagiriDistrict,
      );

  String get sosDescription => AppConstants.sosSubtitleForLocation(
        locationLabel: _locationLabel,
        taluka: _selectedTaluka,
        isRatnagiriDistrict: _isRatnagiriDistrict,
      );

  DataLoadState get weatherState => _weatherState;
  TalukaWeather? get weather => _weather;
  String? get weatherError => _weatherError;

  DataLoadState get floodRiskState => _floodRiskState;
  CombinedFloodRisk? get floodRisk => _floodRisk;
  String? get floodRiskError => _floodRiskError;

  DataLoadState get alertsState => _alertsState;
  String? get alertsError => _alertsError;
  int get unreadAlertCount =>
      _alerts.where((a) => !_seenAlertIds.contains(a.id)).length +
      unreadNotificationCount;

  DataLoadState get mapOverviewState => _mapOverviewState;
  Map<String, TalukaOverview> get talukaOverviews =>
      Map.unmodifiable(_talukaOverviews);
  String? get mapOverviewError => _mapOverviewError;

  /// True when district map risk levels are missing, incomplete, cached-only,
  /// failed, or older than the backend cache TTL (15 minutes).
  bool get shouldRefreshMapOverview {
    if (_mapOverviewState != DataLoadState.loaded) return true;
    if (_talukaOverviews.isEmpty) return true;
    if (_talukaOverviews.length < GeoUtils.talukas.length) return true;
    if (_isMapOverviewCached) return true;
    final syncedAt = _mapOverviewSyncedAt;
    if (syncedAt == null) return true;
    return DateTime.now().difference(syncedAt) >= _mapOverviewStaleAfter;
  }

  SafetyDisasterCategory get selectedSafetyCategory => _selectedSafetyCategory;
  SosDeliveryStatus get sosDeliveryStatus => _sosDeliveryStatus;
  String? get lastSosId => _lastSosId;
  String? get lastSosError => _lastSosError;
  DateTime? get lastSosTimestamp => _lastSosTimestamp;
  String? get lastSosLocationSummary => _lastSosLocationSummary;
  List<SafetyTipItem> get safetyDoTips => _safetyTipsService.getTips(
        category: _selectedSafetyCategory,
        isDo: true,
      );
  List<SafetyTipItem> get safetyDontTips => _safetyTipsService.getTips(
        category: _selectedSafetyCategory,
        isDo: false,
      );

  List<SafetyTipItem> tipsForCategory(
    SafetyDisasterCategory category, {
    bool? isDo,
  }) =>
      _safetyTipsService.getTips(category: category, isDo: isDo);

  void _clearSubscriptions() {
    _safeZoneUnsub?.call();
    _safeZoneUnsub = null;
    _incidentsUnsub?.call();
    _incidentsUnsub = null;
    _publicIncidentsUnsub?.call();
    _publicIncidentsUnsub = null;
    _notificationsUnsub?.call();
    _notificationsUnsub = null;
    _lostFoundUnsub?.call();
    _lostFoundUnsub = null;
  }

  /// Syncs authenticated [CitizenUser] from [AuthProvider] into Citizen App state.
  /// Purges user-scoped SQLite caches and pending queue items cleanly on logout.
  void syncAuthenticatedUser(CitizenUser? user) {
    if (user == null) {
      final prevUserId = _syncedUserId;
      if (_isLoggedIn || prevUserId != null) {
        _clearSubscriptions();
        _cancelAllModuleRetries();
        if (prevUserId != null && prevUserId.isNotEmpty) {
          unawaited(_cacheService.clearUserCache(prevUserId));
        }
        unawaited(_syncEngine.bindUser(null));
        _isLoggedIn = false;
        _syncedUserId = null;
        _authenticatedUser = null;
        _currentTabIndex = 0;
        _dashboardInitialized = false;
        _hasAttemptedLocation = false;
        _alerts = const [];
        _districtAlerts = const [];
        _safeZones = const [];
        _incidents = const [];
        _publicMapIncidents = const [];
        _notifications = const [];
        _myVotedIncidentActions.clear();
        _lostFoundEntries = const [];
        _sheltersState = DataLoadState.idle;
        _incidentsState = DataLoadState.idle;
        _notificationsState = DataLoadState.idle;
        _lostFoundState = DataLoadState.idle;
        _incidentsSyncedAt = null;
        _isIncidentsCached = false;
        _notificationsSyncedAt = null;
        _isNotificationsCached = false;
        _notificationsError = null;
        _publicMapIncidentsSyncedAt = null;
        _isPublicMapIncidentsCached = false;
        _focusedIncidentId = null;
        _dashboardBundleSyncedAt = null;
        _lastGpsFixAt = null;
        _lastGpsAccuracyMeters = null;
        _isSendingSos = false;
        _sosDeliveryStatus = SosDeliveryStatus.idle;
        _lastSosId = null;
        _lastSosError = null;
        _seenAlertIds.clear();
        _profile = const CitizenProfile(
          id: '',
          fullName: '',
          phone: '',
          email: '',
          role: 'Resident',
          taluka: 'Chiplun',
          emergencyContact: '112 / 1077',
        );
        _selectedTaluka = _profile.taluka;
        notifyListeners();
      }
      return;
    }

    final nextProfile = user.toCitizenProfile();
    final userChanged = _syncedUserId != user.id;
    final changed = !_isLoggedIn ||
        userChanged ||
        _profile.fullName != nextProfile.fullName ||
        _profile.email != nextProfile.email ||
        _profile.phone != nextProfile.phone ||
        _profile.role != nextProfile.role ||
        _profile.taluka != nextProfile.taluka ||
        _authenticatedUser?.shopName != user.shopName;

    if (!changed) return;

    _isLoggedIn = true;
    _syncedUserId = user.id;
    _authenticatedUser = user;
    _profile = nextProfile;
    _selectedTaluka = nextProfile.taluka;
    if (userChanged) {
      _incidents = const [];
      _incidentsState = DataLoadState.idle;
      _incidentsSyncedAt = null;
      _isIncidentsCached = false;
      _notifications = const [];
      _notificationsState = DataLoadState.idle;
      _notificationsSyncedAt = null;
      _isNotificationsCached = false;
      unawaited(_syncEngine.bindUser(user.id));
    }
    unawaited(_cacheService.saveProfile(user));
    notifyListeners();
  }

  /// One-time initialization of instant local cache hydration followed by
  /// non-blocking, independent background synchronization.
  Future<void> initializeDashboard() async {
    if (!enableAutoInit || _dashboardInitialized) return;
    _dashboardInitialized = true;
    _isInitializingDashboard = true;
    notifyListeners();

    try {
      unawaited(_connectivity.start());
      unawaited(_cacheService.pruneExpired());

      // Step 1: Restore last selected location and custom server URL quickly.
      final customServerUrl = await _cacheService.loadCustomApiUrl();
      if (customServerUrl != null && customServerUrl.isNotEmpty) {
        _apiService.setBaseUrl(customServerUrl);
      }

      _lastSyncAt = await _cacheService.loadLastGlobalSync();

      final saved = await _cacheService.loadSelectedLocation();
      var restoredAnyLocation = false;
      if (saved.taluka != null && saved.taluka!.isNotEmpty) {
        _selectedTaluka = saved.taluka!;
        _profile = _profile.copyWith(taluka: _selectedTaluka);
        restoredAnyLocation = true;
      }
      if (saved.locationLabel != null && saved.locationLabel!.isNotEmpty) {
        _locationLabel = saved.locationLabel;
        restoredAnyLocation = true;
      }
      if (saved.lat != null && saved.long != null) {
        _currentLat = saved.lat;
        _currentLong = saved.long;
        _recomputeShelterDistances();
        restoredAnyLocation = true;
      }

      // Step 2: Hydrate all locally cached modules immediately before any GPS
      // query or network call so the home screen renders instantaneously.
      await _hydrateAllCaches(_selectedTaluka);

      if (_syncedUserId != null && _syncedUserId!.isNotEmpty) {
        await _syncEngine.bindUser(_syncedUserId);
      }

      // Step 3: Silent non-blocking backend health/wake-up probe (never flips
      // normal screens into a global "Reconnecting to SAHAAY..." banner).
      unawaited(
        _connectivity.startBackgroundWakeUpProbe(
          enterReconnectingOnFailure: false,
        ),
      );

      // Step 4: Trigger every module independently in parallel so a slow
      // weather API never delays river monitoring, and vice versa.
      await Future.wait([
        _bootstrapLocationAfterCache(restoredAnyLocation: restoredAnyLocation),
        loadWeather(_selectedTaluka),
        loadFloodRisk(_selectedTaluka),
        loadAlerts(_selectedTaluka),
        loadShelters(),
        loadIncidents(),
        loadPublicMapIncidents(),
        loadNotifications(),
        _syncEngine.syncPendingOperations(),
      ]);
    } finally {
      _isInitializingDashboard = false;
      _isBackgroundSyncing = false;
      _safeNotify();
      if (_pendingReconnectRefresh && !_disposed) {
        _pendingReconnectRefresh = false;
        _handleBackendReconnected(onlyRecoverable: true);
      }
    }
  }

  Future<void> _bootstrapLocationAfterCache({
    required bool restoredAnyLocation,
  }) async {
    if (_currentLat == null || _currentLong == null) {
      try {
        final quickFix = await _locationService.getLastKnownPosition();
        if (quickFix != null && quickFix.hasCoordinates && !_disposed) {
          _currentLat = quickFix.latitude;
          _currentLong = quickFix.longitude;
          _locationStatus = LocationStateStatus.granted;
          final nearest = GeoUtils.findNearestTaluka(
            quickFix.latitude!,
            quickFix.longitude!,
          );
          if (_locationLabel == null || _locationLabel!.isEmpty) {
            _selectedTaluka = nearest.taluka.name;
            _locationLabel = '${nearest.taluka.name}, Maharashtra';
          }
          _recomputeShelterDistances();
          restoredAnyLocation = true;
          _safeNotify();
        }
      } catch (_) {}
    }

    await refreshLocation(
      requestPermissionIfNeeded: true,
      onlyIfFirstTime: true,
      silentIfKnown: restoredAnyLocation,
    );
  }

  /// Gently refreshes stale/failed monitoring modules and pending offline items
  /// when the app returns from background to foreground.
  Future<void> handleAppResumed() async {
    if (_disposed || !_dashboardInitialized || !_isLoggedIn) return;
    if (_connectivity.isOffline) return;

    if (_syncEngine.pendingCount > 0) {
      unawaited(syncPendingNow());
    }

    final now = DateTime.now();
    bool isStaleOrFailed(ModuleSyncState state, DateTime? syncedAt) {
      if (state.isFailed || state.isUnavailable) return true;
      if (state.isCached) return true;
      if (syncedAt == null) return true;
      return now.difference(syncedAt) >= _resumeStaleAfter;
    }

    if (isStaleOrFailed(_weatherModuleState, _weatherSyncedAt) &&
        _inFlightWeather == null) {
      unawaited(loadWeather(_selectedTaluka));
    }
    if ((isStaleOrFailed(_floodRiskModuleState, _floodRiskSyncedAt) ||
            isStaleOrFailed(
              _riverDischargeModuleState,
              _riverDischargeSyncedAt,
            )) &&
        _inFlightFlood == null) {
      unawaited(loadFloodRisk(_selectedTaluka));
    }
    if (isStaleOrFailed(_alertsModuleState, _alertsSyncedAt) &&
        _inFlightAlerts == null) {
      unawaited(loadAlerts(_selectedTaluka));
    }
  }

  /// Updates the SAHAAY backend server URL and retries all dashboard feeds.
  Future<void> updateServerUrl(String? url) async {
    await _cacheService.saveCustomApiUrl(url);
    _apiService.setBaseUrl(url);
    notifyListeners();
    await refreshAllDashboardData();
  }

  Future<void> _hydrateAllCaches(String taluka) async {
    await _hydrateCachedData(taluka);

    final cachedShelters = await _cacheService.loadSafeZones();
    if (cachedShelters != null && _safeZones.isEmpty) {
      _safeZones = cachedShelters.items;
      _recomputeShelterDistances();
      _sheltersState = DataLoadState.loaded;
      _sheltersSyncedAt = cachedShelters.syncedAt;
      _isSheltersCached = true;
      _emergencyInfoModuleState = ModuleSyncState(
        status: cachedShelters.items.isNotEmpty
            ? ModuleSyncStatus.cached
            : ModuleSyncStatus.unavailable,
        lastUpdatedAt: cachedShelters.syncedAt,
        hasData: cachedShelters.items.isNotEmpty,
      );
    }

    final userId = _syncedUserId;
    if (userId != null && userId.isNotEmpty) {
      final cachedIncidents = await _cacheService.loadIncidents(userId);
      if (cachedIncidents != null && _incidents.isEmpty) {
        _incidents = cachedIncidents.items;
        _incidentsState = DataLoadState.loaded;
        _incidentsSyncedAt = cachedIncidents.syncedAt;
        _isIncidentsCached = true;
      }

      final cachedNotifs = await _cacheService.loadCitizenNotifications(userId);
      if (cachedNotifs != null && _notifications.isEmpty) {
        _notifications = cachedNotifs.items;
        _notificationsState = DataLoadState.loaded;
        _notificationsSyncedAt = cachedNotifs.syncedAt;
        _isNotificationsCached = true;
      }
    }

    final cachedLf = await _cacheService.loadLostFound();
    if (cachedLf != null && _lostFoundEntries.isEmpty) {
      _lostFoundEntries = cachedLf.items;
      _lostFoundState = DataLoadState.loaded;
      _lostFoundSyncedAt = cachedLf.syncedAt;
      _isLostFoundCached = true;
    }

    final cachedOverview = await _cacheService.loadMapOverview();
    if (cachedOverview != null &&
        cachedOverview.overviews.isNotEmpty &&
        _talukaOverviews.isEmpty) {
      _talukaOverviews = cachedOverview.overviews;
      _mapOverviewState = DataLoadState.loaded;
      _mapOverviewSyncedAt = cachedOverview.syncedAt;
      _isMapOverviewCached = true;
    }

    final cachedPublicIncidents = await _cacheService.loadPublicMapIncidents();
    if (cachedPublicIncidents != null && _publicMapIncidents.isEmpty) {
      _publicMapIncidents = cachedPublicIncidents.items;
      _publicMapIncidentsSyncedAt = cachedPublicIncidents.syncedAt;
      _isPublicMapIncidentsCached = true;
    }

    notifyListeners();
  }

  Future<void> _hydrateCachedData(String taluka) async {
    final cachedWeather = await _cacheService.loadWeather(taluka);
    final cachedFlood = await _cacheService.loadFloodRisk(taluka);
    final cachedAlerts = await _cacheService.loadAlerts(taluka);
    var updated = false;

    if (cachedWeather != null && _weather == null) {
      _weather = cachedWeather;
      _weatherState = DataLoadState.loaded;
      _weatherSyncedAt = cachedWeather.fetchedAt;
      _weatherModuleState = ModuleSyncState(
        status: ModuleSyncStatus.cached,
        lastUpdatedAt: cachedWeather.fetchedAt,
        hasData: true,
      );
      updated = true;
    }
    if (cachedFlood != null && _floodRisk == null) {
      _floodRisk = cachedFlood;
      _floodRiskState = DataLoadState.loaded;
      _isFloodRiskCached = true;
      _syncRiverSubModuleStates(
        cachedFlood,
        isCached: true,
        isLoading: false,
      );
      updated = true;
    }
    if (cachedAlerts != null && _alerts.isEmpty && _districtAlerts.isEmpty) {
      _alerts = cachedAlerts.matching;
      _districtAlerts = cachedAlerts.district;
      _alertsState = DataLoadState.loaded;
      _alertsSyncedAt = cachedAlerts.syncedAt;
      _isAlertsCached = true;
      _alertsModuleState = ModuleSyncState(
        status: ModuleSyncStatus.cached,
        lastUpdatedAt: cachedAlerts.syncedAt,
        hasData:
            cachedAlerts.matching.isNotEmpty || cachedAlerts.district.isNotEmpty,
      );
      updated = true;
    }
    if (updated) _safeNotify();
  }

  void _syncRiverSubModuleStates(
    CombinedFloodRisk? risk, {
    required bool isCached,
    String? error,
    required bool isLoading,
  }) {
    final river = risk?.riverTelemetry;
    final hasDischarge = river != null && river.hasDischargeMeasurement;
    final hasAssessment = risk != null && risk.hasReliableAssessment;
    final hasHistory = risk != null && risk.hasHistoryData;

    final dischargeTs = river?.lastUpdated ?? risk?.fetchedAt;
    if (hasDischarge) {
      _isRiverDischargeCached = isCached;
      _riverDischargeSyncedAt = dischargeTs ?? _riverDischargeSyncedAt;
      _riverDischargeModuleState = ModuleSyncState(
        status: isLoading
            ? ModuleSyncStatus.refreshing
            : (isCached ? ModuleSyncStatus.cached : ModuleSyncStatus.fresh),
        lastUpdatedAt: _riverDischargeSyncedAt,
        errorMessage: error,
        hasData: true,
      );
    } else if (isLoading) {
      _riverDischargeModuleState = _riverDischargeModuleState.copyWith(
        status: ModuleSyncStatus.initialLoading,
        clearErrorMessage: true,
      );
    } else if (error != null) {
      _riverDischargeModuleState = ModuleSyncState(
        status: ModuleSyncStatus.failed,
        lastUpdatedAt: _riverDischargeSyncedAt,
        errorMessage: error,
        hasData: false,
      );
    } else {
      _riverDischargeModuleState = ModuleSyncState(
        status: ModuleSyncStatus.unavailable,
        lastUpdatedAt: _riverDischargeSyncedAt,
        hasData: false,
      );
    }

    final assessmentTs = (!isCached && risk?.fetchedAt != null)
        ? risk!.fetchedAt
        : (river?.lastUpdated ?? risk?.fetchedAt);
    if (hasAssessment) {
      _isFloodRiskCached = isCached;
      _floodRiskSyncedAt = assessmentTs ?? _floodRiskSyncedAt;
      _floodRiskModuleState = ModuleSyncState(
        status: isLoading
            ? ModuleSyncStatus.refreshing
            : (isCached ? ModuleSyncStatus.cached : ModuleSyncStatus.fresh),
        lastUpdatedAt: _floodRiskSyncedAt,
        errorMessage: error,
        hasData: true,
      );
    } else if (isLoading) {
      _floodRiskModuleState = _floodRiskModuleState.copyWith(
        status: ModuleSyncStatus.initialLoading,
        clearErrorMessage: true,
      );
    } else if (error != null) {
      _floodRiskModuleState = ModuleSyncState(
        status: ModuleSyncStatus.failed,
        lastUpdatedAt: _floodRiskSyncedAt,
        errorMessage: error,
        hasData: false,
      );
    } else {
      _floodRiskModuleState = ModuleSyncState(
        status: ModuleSyncStatus.unavailable,
        lastUpdatedAt: _floodRiskSyncedAt,
        hasData: false,
      );
    }

    if (hasHistory) {
      _isRiverHistoryCached = isCached;
      _riverHistorySyncedAt = dischargeTs ?? _riverHistorySyncedAt;
      _riverHistoryError = null;
      _riverHistoryState = DataLoadState.loaded;
      _riverHistoryModuleState = ModuleSyncState(
        status: isLoading
            ? ModuleSyncStatus.refreshing
            : (isCached ? ModuleSyncStatus.cached : ModuleSyncStatus.fresh),
        lastUpdatedAt: _riverHistorySyncedAt,
        hasData: true,
      );
    } else if (isLoading) {
      _riverHistoryState = DataLoadState.loading;
      _riverHistoryError = null;
      _riverHistoryModuleState = _riverHistoryModuleState.copyWith(
        status: ModuleSyncStatus.initialLoading,
        clearErrorMessage: true,
      );
    } else if (error != null) {
      _riverHistoryState = DataLoadState.error;
      _riverHistoryError = error;
      _riverHistoryModuleState = ModuleSyncState(
        status: ModuleSyncStatus.failed,
        lastUpdatedAt: _riverHistorySyncedAt,
        errorMessage: error,
        hasData: false,
      );
    } else {
      _riverHistoryState = DataLoadState.loaded;
      _riverHistoryError = null;
      _riverHistoryModuleState = ModuleSyncState(
        status: ModuleSyncStatus.unavailable,
        lastUpdatedAt: _riverHistorySyncedAt,
        hasData: false,
      );
    }
  }

  bool _isTalukaActive(String taluka) =>
      _selectedTaluka.toLowerCase() == taluka.trim().toLowerCase();

  void _cancelModuleRetry(String key) {
    _moduleRetryTimers.remove(key)?.cancel();
    _moduleRetryAttempts.remove(key);
  }

  void _cancelAllModuleRetries() {
    for (final timer in _moduleRetryTimers.values) {
      timer.cancel();
    }
    _moduleRetryTimers.clear();
    _moduleRetryAttempts.clear();
  }

  void _scheduleModuleRetry(
    String key,
    String taluka,
    Future<void> Function() action,
  ) {
    if (_disposed || _connectivity.isOffline || !_isTalukaActive(taluka)) {
      return;
    }
    if (_moduleRetryTimers.containsKey(key)) return;
    final attempt = _moduleRetryAttempts[key] ?? 0;
    if (attempt >= _maxModuleRetries) return;

    final expMs =
        _moduleRetryBaseDelay.inMilliseconds * (1 << attempt.clamp(0, 5));
    final delay = Duration(
      milliseconds: min(_moduleRetryMaxDelay.inMilliseconds, expMs),
    );
    _moduleRetryAttempts[key] = attempt + 1;
    _moduleRetryTimers[key] = Timer(delay, () {
      _moduleRetryTimers.remove(key);
      if (_disposed || _connectivity.isOffline || !_isTalukaActive(taluka)) {
        return;
      }
      unawaited(action());
    });
  }

  void _recordGlobalSync() {
    final now = DateTime.now();
    _lastSyncAt = now;
    _connectivity.reportNetworkSuccess();
    unawaited(_cacheService.saveLastGlobalSync(now));
  }

  void _recordSupabaseSync() {
    // Supabase feeds (shelters, incidents, notifications, lost & found) track
    // their own module timestamps and must never overwrite the SAHAAY
    // monitoring backend's health status or global "Last sync" timestamp.
  }

  /// Resolves real GPS coordinates once permission is granted and reverse-geocodes
  /// via SAHAAY backend (`/reverse-geocode`).
  Future<void> refreshLocation({
    bool requestPermissionIfNeeded = true,
    bool onlyIfFirstTime = false,
    bool silentIfKnown = false,
  }) async {
    if (onlyIfFirstTime && _hasAttemptedLocation) return;
    _hasAttemptedLocation = true;

    final hasKnownPlace =
        (_locationLabel != null && _locationLabel!.isNotEmpty) ||
            (_currentLat != null && _currentLong != null);
    _isRefreshingLocation = true;
    if (!(silentIfKnown && hasKnownPlace)) {
      _locationStatus = LocationStateStatus.loading;
    }
    _locationErrorMessage = null;
    _safeNotify();

    LocationFetchResult result;
    try {
      result = await _locationService.resolveCurrentPosition(
        requestPermissionIfNeeded: requestPermissionIfNeeded,
      );
    } catch (err) {
      AppLogger.error('GPS', 'refresh_location_failed', error: err);
      result = const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage: 'Unable to acquire GPS signal right now.',
      );
    }

    if (_disposed) return;
    _isRefreshingLocation = false;
    _locationStatus = result.status;
    _locationErrorMessage = result.errorMessage;

    if (!result.hasCoordinates) {
      _safeNotify();
      return;
    }

    _currentLat = result.latitude;
    _currentLong = result.longitude;
    _lastGpsFixAt = DateTime.now();
    _lastGpsAccuracyMeters = result.accuracyMeters;
    _recomputeShelterDistances();
    _safeNotify();

    ReverseGeocodeResult resolved;
    try {
      resolved = await _apiService.reverseGeocode(
        result.latitude!,
        result.longitude!,
      );
    } catch (err) {
      AppLogger.warn('API', 'reverse_geocode_failed', {
        'errorType': err.runtimeType.toString(),
      });
      final nearest = GeoUtils.findNearestTaluka(
        result.latitude!,
        result.longitude!,
      );
      resolved = ReverseGeocodeResult(
        displayLabel: '${nearest.taluka.name}, Maharashtra',
        resolvedTaluka: nearest.taluka.name,
        distanceKm: nearest.distanceKm,
        isRatnagiriDistrict: nearest.distanceKm <= 85.0,
      );
    }

    if (_disposed) return;
    _locationLabel = resolved.displayLabel;
    _isRatnagiriDistrict = resolved.isRatnagiriDistrict;
    final previousTaluka = _selectedTaluka;
    _selectedTaluka = resolved.resolvedTaluka;
    _profile = _profile.copyWith(taluka: _selectedTaluka);

    await _cacheService.saveSelectedLocation(
      taluka: _selectedTaluka,
      locationLabel: _locationLabel,
      lat: _currentLat,
      long: _currentLong,
    );

    _safeNotify();

    if (!_disposed &&
        previousTaluka.toLowerCase() != _selectedTaluka.toLowerCase()) {
      _cancelAllModuleRetries();
      await loadWeather(_selectedTaluka, force: true);
      if (!_disposed && _isTalukaActive(_selectedTaluka)) {
        unawaited(loadFloodRisk(_selectedTaluka, force: true));
        unawaited(loadAlerts(_selectedTaluka, force: true));
      }
    }
  }

  Future<void> openLocationAppSettings() async {
    await _locationService.openAppSettings();
  }

  Future<void> openDeviceLocationSettings() async {
    await _locationService.openLocationSettings();
  }

  /// Manually selects a Ratnagiri District taluka and refreshes feeds.
  Future<void> setSelectedTaluka(String taluka) async {
    final normalized = GeoUtils.findTaluka(taluka).name;
    final changed = _selectedTaluka.toLowerCase() != normalized.toLowerCase();
    _selectedTaluka = normalized;
    _isRatnagiriDistrict = true;
    _profile = _profile.copyWith(taluka: normalized);
    if (_locationStatus != LocationStateStatus.granted) {
      _locationLabel = '$normalized, Maharashtra';
    }
    notifyListeners();

    await _cacheService.saveSelectedLocation(
      taluka: normalized,
      locationLabel: _locationLabel,
    );

    if (changed || _weather == null) {
      _cancelAllModuleRetries();
      final cachedWeather = await _cacheService.loadWeather(normalized);
      final cachedFlood = await _cacheService.loadFloodRisk(normalized);
      final cachedAlerts = await _cacheService.loadAlerts(normalized);
      if (_disposed || !_isTalukaActive(normalized)) return;

      _weather = cachedWeather;
      _weatherError = null;
      _weatherSyncedAt = cachedWeather?.fetchedAt;
      _weatherState =
          cachedWeather != null ? DataLoadState.loaded : DataLoadState.loading;
      _weatherModuleState = cachedWeather != null
          ? ModuleSyncState(
              status: ModuleSyncStatus.cached,
              lastUpdatedAt: cachedWeather.fetchedAt,
              hasData: true,
            )
          : const ModuleSyncState.initial();

      _floodRisk = cachedFlood;
      _floodRiskError = null;
      _floodRiskState =
          cachedFlood != null ? DataLoadState.loaded : DataLoadState.loading;
      _syncRiverSubModuleStates(
        cachedFlood,
        isCached: cachedFlood != null,
        isLoading: cachedFlood == null,
      );

      _alerts = cachedAlerts?.matching ?? const [];
      _districtAlerts = cachedAlerts?.district ?? const [];
      _alertsError = null;
      _alertsSyncedAt = cachedAlerts?.syncedAt;
      _isAlertsCached = cachedAlerts != null;
      _alertsState =
          cachedAlerts != null ? DataLoadState.loaded : DataLoadState.loading;
      _alertsModuleState = cachedAlerts != null
          ? ModuleSyncState(
              status: ModuleSyncStatus.cached,
              lastUpdatedAt: cachedAlerts.syncedAt,
              hasData: cachedAlerts.matching.isNotEmpty ||
                  cachedAlerts.district.isNotEmpty,
            )
          : const ModuleSyncState.initial();

      _safeNotify();
      await Future.wait([
        loadWeather(normalized, force: true),
        loadFloodRisk(normalized, force: true),
        loadAlerts(normalized, force: true),
      ]);
    }
  }

  /// Refreshes weather, flood risk, and active alerts using the single combined
  /// FastAPI `/dashboard/{taluka}` endpoint when available, while isolating
  /// failures per module and falling back automatically to independent calls
  /// (including direct Open-Meteo weather) so one failing API never blanks
  /// unrelated cards.
  Future<void> loadDashboardFeedsForTaluka(
    String taluka, {
    bool force = false,
  }) async {
    if (!force &&
        _inFlightDashboardBundle != null &&
        _activeLoadTaluka == taluka) {
      return _inFlightDashboardBundle!;
    }
    if (!force &&
        _activeLoadTaluka == taluka &&
        _dashboardBundleSyncedAt != null &&
        DateTime.now().difference(_dashboardBundleSyncedAt!) <
            _softRefreshCooldown &&
        _weather != null &&
        !_weather!.isCached &&
        _floodRisk != null &&
        !_floodRisk!.isCached) {
      return;
    }
    _activeLoadTaluka = taluka;

    final future = () async {
      final hasMatchingWeather = _weather != null &&
          _weather!.taluka.toLowerCase() == taluka.toLowerCase();
      if (!hasMatchingWeather) {
        _weatherState = DataLoadState.loading;
        _weatherModuleState = const ModuleSyncState.initial();
      } else {
        _weatherModuleState = _weatherModuleState.copyWith(
          status: ModuleSyncStatus.refreshing,
          clearErrorMessage: true,
        );
      }

      if (_floodRisk == null || !_floodRisk!.hasReliableAssessment) {
        _floodRiskState = DataLoadState.loading;
      }
      _syncRiverSubModuleStates(
        _floodRisk,
        isCached: _isFloodRiskCached,
        isLoading: true,
      );

      if (_alertsState == DataLoadState.idle && _alerts.isEmpty) {
        _alertsState = DataLoadState.loading;
        _alertsModuleState = const ModuleSyncState.initial();
      } else {
        _alertsModuleState = _alertsModuleState.copyWith(
          status: ModuleSyncStatus.refreshing,
          clearErrorMessage: true,
        );
      }

      _weatherError = null;
      _floodRiskError = null;
      _alertsError = null;
      _safeNotify();

      try {
        final bundle = await _apiService.fetchDashboardBundle(
          taluka,
          refresh: force,
        );
        if (bundle == null) {
          // Legacy backend or mock without `/dashboard/{taluka}`: run independently.
          await Future.wait([
            loadWeather(taluka, force: force),
            loadFloodRisk(taluka, force: force),
            loadAlerts(taluka, force: force),
          ]);
          return;
        }

        if (_disposed) return;

        // 1. Weather (save cache for requested taluka; try Open-Meteo fallback if missing).
        if (bundle.weather != null) {
          await _cacheService.saveWeather(taluka, bundle.weather!);
          if (_isTalukaActive(taluka)) {
            _weather = bundle.weather;
            _weatherState = DataLoadState.loaded;
            _weatherError = null;
            _weatherSyncedAt = bundle.weather!.fetchedAt ?? DateTime.now();
            _weatherModuleState = ModuleSyncState(
              status: bundle.weather!.isCached || bundle.weather!.isStale
                  ? ModuleSyncStatus.cached
                  : ModuleSyncStatus.fresh,
              lastUpdatedAt: bundle.weather!.fetchedAt,
              hasData: true,
            );
            _cancelModuleRetry('weather');
          }
        } else if (_isTalukaActive(taluka)) {
          // Try independent weather fetch (which includes direct Open-Meteo fallback).
          unawaited(loadWeather(taluka, force: force));
        }

        // 2. Flood risk & River discharge & History (never overwrite valid cache with empty shell).
        if (bundle.floodRisk != null &&
            bundle.floodRisk!.hasReliableAssessment) {
          await _cacheService.saveFloodRisk(taluka, bundle.floodRisk!);
          if (_isTalukaActive(taluka)) {
            _floodRisk = bundle.floodRisk;
            _floodRiskState = DataLoadState.loaded;
            _floodRiskError = null;
            _isFloodRiskCached = false;
            _syncRiverSubModuleStates(
              bundle.floodRisk,
              isCached: false,
              isLoading: false,
            );
            _cancelModuleRetry('flood');
          }
        } else if (_isTalukaActive(taluka)) {
          final err = bundle.floodError ?? 'Flood-risk telemetry unavailable.';
          _floodRiskError = err;
          if (_floodRisk != null && _floodRisk!.hasReliableAssessment) {
            _floodRisk = _floodRisk!.copyWith(isCached: true);
            _floodRiskState = DataLoadState.loaded;
            _syncRiverSubModuleStates(
              _floodRisk,
              isCached: true,
              error: err,
              isLoading: false,
            );
          } else {
            _floodRiskState = DataLoadState.error;
            _syncRiverSubModuleStates(
              null,
              isCached: false,
              error: err,
              isLoading: false,
            );
          }
        }

        // 3. Community alerts
        final now = DateTime.now();
        await _cacheService.saveAlerts(
          taluka: taluka,
          matchingAlerts: bundle.matchingAlerts,
          districtAlerts: bundle.districtAlerts,
        );
        if (_isTalukaActive(taluka)) {
          _alerts = bundle.matchingAlerts;
          _districtAlerts = bundle.districtAlerts;
          _alertsState = DataLoadState.loaded;
          _alertsError = null;
          _alertsSyncedAt = now;
          _isAlertsCached = false;
          _alertsModuleState = ModuleSyncState(
            status: ModuleSyncStatus.fresh,
            lastUpdatedAt: now,
            hasData: _alerts.isNotEmpty || _districtAlerts.isNotEmpty,
          );
          _cancelModuleRetry('alerts');
          _dashboardBundleSyncedAt = now;
          _recordGlobalSync();
        }
      } on SahaayApiException catch (err) {
        if (err.isNetworkError) {
          _connectivity.reportNetworkFailure();
        }
        // Do NOT fail all 3 modules together — fall back independently so
        // Open-Meteo direct weather or fast endpoints still succeed.
        await Future.wait([
          loadWeather(taluka, force: force),
          loadFloodRisk(taluka, force: force),
          loadAlerts(taluka, force: force),
        ]);
      } catch (_) {
        await Future.wait([
          loadWeather(taluka, force: force),
          loadFloodRisk(taluka, force: force),
          loadAlerts(taluka, force: force),
        ]);
      } finally {
        _inFlightDashboardBundle = null;
        _safeNotify();
      }
    }();

    _inFlightDashboardBundle = future;
    return future;
  }

  Future<void> refreshAllDashboardData() async {
    _isBackgroundSyncing = true;
    notifyListeners();
    try {
      await Future.wait([
        loadWeather(_selectedTaluka, force: true),
        loadFloodRisk(_selectedTaluka, force: true),
        loadAlerts(_selectedTaluka, force: true),
        loadMapOverview(force: true),
        loadShelters(force: true),
        loadIncidents(force: true),
        loadPublicMapIncidents(force: true),
        loadNotifications(force: true),
        _syncEngine.syncPendingOperations(ignoreBackoff: true),
      ]);
    } finally {
      _isInitializingDashboard = false;
      _isBackgroundSyncing = false;
      _safeNotify();
      if (_pendingReconnectRefresh && !_disposed) {
        _pendingReconnectRefresh = false;
        _handleBackendReconnected(onlyRecoverable: true);
      }
    }
  }

  Future<void> syncPendingNow() async {
    await _connectivity.probeBackendReachability(force: true);
    await _syncEngine.syncPendingOperations(ignoreBackoff: true);
  }

  Future<void> retryQueuedOperation(String requestId) =>
      _syncEngine.retryOperation(requestId);

  Future<void> removeQueuedOperation(String requestId) =>
      _syncEngine.removeOperation(requestId);

  Future<void> loadWeather(String taluka, {bool force = false}) async {
    if (!force && _inFlightWeather != null && _activeLoadTaluka == taluka) {
      return _inFlightWeather!;
    }
    _activeLoadTaluka = taluka;

    final future = () async {
      final hasMatching = _weather != null &&
          _weather!.taluka.toLowerCase() == taluka.toLowerCase();
      if (!hasMatching) {
        _weatherState = DataLoadState.loading;
        _weatherModuleState = const ModuleSyncState.initial();
      } else {
        _weatherModuleState = _weatherModuleState.copyWith(
          status: ModuleSyncStatus.refreshing,
          clearErrorMessage: true,
        );
      }
      _weatherError = null;
      _safeNotify();

      try {
        final fresh = await _apiService.fetchWeather(taluka, refresh: force);
        await _cacheService.saveWeather(taluka, fresh);
        if (_disposed || !_isTalukaActive(taluka)) return;

        _weather = fresh;
        _weatherState = DataLoadState.loaded;
        _weatherError = null;
        _weatherSyncedAt = fresh.fetchedAt ?? DateTime.now();
        _weatherModuleState = ModuleSyncState(
          status: fresh.isCached || fresh.isStale
              ? ModuleSyncStatus.cached
              : ModuleSyncStatus.fresh,
          lastUpdatedAt: fresh.fetchedAt,
          hasData: true,
        );
        _cancelModuleRetry('weather');
        _lastWeatherErrorWasNetwork = false;
        if (!fresh.isCached && !fresh.isStale) {
          _recordGlobalSync();
        } else {
          _connectivity.reportNetworkSuccess();
        }
      } catch (err) {
        final isNet = err is SahaayApiException && err.isNetworkError;
        _lastWeatherErrorWasNetwork = isNet;
        if (isNet) {
          _connectivity.reportNetworkFailure();
        }
        if (_disposed || !_isTalukaActive(taluka)) return;
        final errText = err.toString();
        _weatherError = errText;
        if (_weather != null &&
            _weather!.taluka.toLowerCase() == taluka.toLowerCase()) {
          _weather = _weather!.copyWith(
            isCached: true,
            isStale: true,
            weatherStatus: 'stale',
            staleReason: errText,
          );
          _weatherState = DataLoadState.loaded;
          _weatherModuleState = ModuleSyncState(
            status: ModuleSyncStatus.cached,
            lastUpdatedAt: _weather!.fetchedAt,
            errorMessage: errText,
            hasData: true,
          );
        } else {
          _weatherState = DataLoadState.error;
          _weatherModuleState = ModuleSyncState(
            status: ModuleSyncStatus.failed,
            lastUpdatedAt: _weatherSyncedAt,
            errorMessage: errText,
            hasData: false,
          );
        }
        if (_isNetworkExceptionOnly(err)) {
          _scheduleModuleRetry(
            'weather',
            taluka,
            () => loadWeather(taluka, force: true),
          );
        }
      } finally {
        _inFlightWeather = null;
        _safeNotify();
      }
    }();

    _inFlightWeather = future;
    return future;
  }

  Future<void> loadFloodRisk(String taluka, {bool force = false}) async {
    if (!force && _inFlightFlood != null && _activeLoadTaluka == taluka) {
      return _inFlightFlood!;
    }
    _activeLoadTaluka = taluka;

    final future = () async {
      final hasCachedAssessment =
          _floodRisk != null && _floodRisk!.hasReliableAssessment;
      if (!hasCachedAssessment) {
        _floodRiskState = DataLoadState.loading;
      }
      _floodRiskError = null;
      _syncRiverSubModuleStates(
        _floodRisk,
        isCached: _isFloodRiskCached,
        isLoading: true,
      );
      _safeNotify();

      final coord = GeoUtils.findTaluka(taluka);
      RiverTelemetry? river;
      MlFloodPrediction? ml;
      String? lastError;
      var hadNetworkError = false;

      void publishPartialIfAny() {
        if (_disposed || !_isTalukaActive(taluka)) return;
        // Preserve existing valid cached discharge if a partial river payload
        // came back as an empty UNAVAILABLE shell.
        final effectiveRiver =
            (river != null && river!.hasDischargeMeasurement)
                ? river
                : (_floodRisk?.hasVerifiedRiverData == true
                    ? _floodRisk!.riverTelemetry
                    : river);
        final effectiveMl = ml ?? _floodRisk?.mlPrediction;
        final partial = CombinedFloodRisk(
          riverTelemetry: effectiveRiver,
          mlPrediction: effectiveMl,
          fetchedAt: DateTime.now(),
        );
        if (!partial.hasReliableAssessment) return;
        _floodRisk = partial;
        _floodRiskState = DataLoadState.loaded;
        _floodRiskError = null;
        _syncRiverSubModuleStates(
          partial,
          isCached: false,
          isLoading: false,
        );
        _safeNotify();
      }

      try {
        await Future.wait<void>([
          () async {
            try {
              river = await _apiService.fetchRiverTelemetry(
                taluka,
                lat: coord.lat,
                lon: coord.long,
                refresh: force,
              );
              publishPartialIfAny();
            } catch (err) {
              if (_isNetworkExceptionOnly(err)) hadNetworkError = true;
              lastError = err.toString();
            }
          }(),
          () async {
            try {
              ml = await _apiService.predictRisk(taluka);
              publishPartialIfAny();
            } catch (err) {
              if (_isNetworkExceptionOnly(err)) hadNetworkError = true;
              lastError ??= err.toString();
            }
          }(),
        ]);

        final freshRiverValid =
            river != null && river!.hasDischargeMeasurement;
        final freshMl = ml;
        final freshCandidate = CombinedFloodRisk(
          riverTelemetry: freshRiverValid ? river : null,
          mlPrediction: freshMl,
          fetchedAt: DateTime.now(),
        );

        if (freshCandidate.hasReliableAssessment) {
          if (_disposed || !_isTalukaActive(taluka)) {
            await _cacheService.saveFloodRisk(taluka, freshCandidate);
            return;
          }

          // If fresh response had ML but river failed / returned UNAVAILABLE,
          // preserve the previously cached verified river reading separately
          // and honestly mark discharge as cached while keeping assessment live.
          final preservedRiver = freshRiverValid
              ? river
              : (_floodRisk?.hasVerifiedRiverData == true
                  ? _floodRisk!.riverTelemetry
                  : river);
          final resolved = CombinedFloodRisk(
            riverTelemetry: preservedRiver,
            mlPrediction: freshMl,
            fetchedAt: DateTime.now(),
            isCached: false,
          );
          await _cacheService.saveFloodRisk(taluka, resolved);
          _floodRisk = resolved;
          _floodRiskState = DataLoadState.loaded;
          _floodRiskError = null;
          _isFloodRiskCached = false;
          _syncRiverSubModuleStates(
            resolved,
            isCached: false,
            isLoading: false,
          );
          if (!freshRiverValid && _floodRisk?.hasVerifiedRiverData == true) {
            _isRiverDischargeCached = true;
            _riverDischargeModuleState = _riverDischargeModuleState.copyWith(
              status: ModuleSyncStatus.cached,
              errorMessage: lastError ?? 'River gauge unavailable; showing cached reading.',
            );
          }
          _cancelModuleRetry('flood');
          _lastFloodErrorWasNetwork = false;
          _recordGlobalSync();
        } else {
          _lastFloodErrorWasNetwork = hadNetworkError;
          if (hadNetworkError) {
            _connectivity.reportNetworkFailure();
          }
          if (_disposed || !_isTalukaActive(taluka)) return;
          final errText = lastError ?? 'Flood-risk telemetry unavailable.';
          _floodRiskError = errText;
          if (_floodRisk != null && _floodRisk!.hasReliableAssessment) {
            _floodRisk = _floodRisk!.copyWith(isCached: true);
            _floodRiskState = DataLoadState.loaded;
            _syncRiverSubModuleStates(
              _floodRisk,
              isCached: true,
              error: errText,
              isLoading: false,
            );
          } else {
            _floodRiskState = DataLoadState.error;
            _syncRiverSubModuleStates(
              null,
              isCached: false,
              error: errText,
              isLoading: false,
            );
          }
          if (hadNetworkError) {
            _scheduleModuleRetry(
              'flood',
              taluka,
              () => loadFloodRisk(taluka, force: true),
            );
          }
        }
      } finally {
        _inFlightFlood = null;
        _safeNotify();
      }
    }();

    _inFlightFlood = future;
    return future;
  }

  Future<void> loadAlerts(String taluka, {bool force = false}) async {
    if (!force && _inFlightAlerts != null) {
      return _inFlightAlerts!;
    }
    if (!force &&
        _alertsSyncedAt != null &&
        DateTime.now().difference(_alertsSyncedAt!) < _softRefreshCooldown &&
        _alertsState == DataLoadState.loaded &&
        !_isAlertsCached) {
      return;
    }

    final future = () async {
      if (_alertsState == DataLoadState.idle && _alerts.isEmpty) {
        _alertsState = DataLoadState.loading;
        _alertsModuleState = const ModuleSyncState.initial();
      } else {
        _alertsModuleState = _alertsModuleState.copyWith(
          status: ModuleSyncStatus.refreshing,
          clearErrorMessage: true,
        );
      }
      _alertsError = null;
      _safeNotify();

      try {
        final allActive = await _apiService.fetchActiveAlerts(limit: 50);
        final tLow = taluka.trim().toLowerCase();
        final matching = allActive.where((a) {
          final alertTaluka = a.taluka.trim().toLowerCase();
          return alertTaluka == tLow || alertTaluka == 'all';
        }).toList();
        final others = allActive.where((a) {
          final alertTaluka = a.taluka.trim().toLowerCase();
          return alertTaluka != tLow && alertTaluka != 'all';
        }).toList();

        await _cacheService.saveAlerts(
          taluka: taluka,
          matchingAlerts: matching,
          districtAlerts: others,
        );
        if (_disposed || !_isTalukaActive(taluka)) return;

        final now = DateTime.now();
        _alerts = matching;
        _districtAlerts = others;
        _alertsState = DataLoadState.loaded;
        _alertsError = null;
        _alertsSyncedAt = now;
        _isAlertsCached = false;
        _alertsModuleState = ModuleSyncState(
          status: ModuleSyncStatus.fresh,
          lastUpdatedAt: now,
          hasData: matching.isNotEmpty || others.isNotEmpty,
        );
        _cancelModuleRetry('alerts');
        _lastAlertsErrorWasNetwork = false;
        _recordGlobalSync();
      } catch (err) {
        final isNet = err is SahaayApiException && err.isNetworkError;
        _lastAlertsErrorWasNetwork = isNet;
        if (isNet) {
          _connectivity.reportNetworkFailure();
        }
        if (_disposed || !_isTalukaActive(taluka)) return;
        final errText = err.toString();
        _alertsError = errText;
        if (_alerts.isNotEmpty || _districtAlerts.isNotEmpty) {
          _alerts = _alerts.map((a) => a.copyWith(isCached: true)).toList();
          _districtAlerts =
              _districtAlerts.map((a) => a.copyWith(isCached: true)).toList();
          _isAlertsCached = true;
          _alertsState = DataLoadState.loaded;
          _alertsModuleState = ModuleSyncState(
            status: ModuleSyncStatus.cached,
            lastUpdatedAt: _alertsSyncedAt,
            errorMessage: errText,
            hasData: true,
          );
        } else {
          _alertsState = DataLoadState.error;
          _alertsModuleState = ModuleSyncState(
            status: ModuleSyncStatus.failed,
            lastUpdatedAt: _alertsSyncedAt,
            errorMessage: errText,
            hasData: false,
          );
        }
        if (_isNetworkExceptionOnly(err)) {
          _scheduleModuleRetry(
            'alerts',
            taluka,
            () => loadAlerts(taluka, force: true),
          );
        }
      } finally {
        _inFlightAlerts = null;
        _safeNotify();
      }
    }();

    _inFlightAlerts = future;
    return future;
  }

  Future<void> loadMapOverview({bool force = false}) async {
    if (!force && _inFlightMapOverview != null) return _inFlightMapOverview!;
    if (!force &&
        _mapOverviewSyncedAt != null &&
        DateTime.now().difference(_mapOverviewSyncedAt!) <
            _softRefreshCooldown &&
        _talukaOverviews.length >= GeoUtils.talukas.length &&
        !_isMapOverviewCached) {
      return;
    }

    final future = () async {
      if (_talukaOverviews.isEmpty) {
        _mapOverviewState = DataLoadState.loading;
      }
      _mapOverviewError = null;
      notifyListeners();

      try {
        final fresh = await _apiService.fetchAllTalukas(refresh: force);
        if (fresh.isEmpty) {
          throw const SahaayApiException(
            'District flood risk data is temporarily unavailable.',
            isNetworkError: true,
          );
        }

        // Preserve any previously loaded taluka if an upstream batch response
        // only succeeded partially, while keeping fresh values prioritized.
        final merged = <String, TalukaOverview>{
          ..._talukaOverviews,
          ...fresh,
        };
        _talukaOverviews = merged;
        _mapOverviewState = DataLoadState.loaded;
        _mapOverviewSyncedAt = DateTime.now();
        final isIncomplete = fresh.length < GeoUtils.talukas.length;
        _isMapOverviewCached = isIncomplete;
        await _cacheService.saveMapOverview(merged);
        _recordGlobalSync();
      } catch (err) {
        if (err is SahaayApiException && err.isNetworkError) {
          _connectivity.reportNetworkFailure();
        }
        _mapOverviewError = err.toString();
        if (_talukaOverviews.isNotEmpty) {
          _isMapOverviewCached = true;
          _mapOverviewState = DataLoadState.loaded;
        } else {
          _mapOverviewState = DataLoadState.error;
        }
      } finally {
        _inFlightMapOverview = null;
        _safeNotify();
      }
    }();

    _inFlightMapOverview = future;
    return future;
  }

  void _recomputeShelterDistances() {
    final lat = _currentLat;
    final lng = _currentLong;

    final updated = _safeZones.map((zone) {
      if (lat == null || lng == null) {
        return zone.copyWithDistance(null);
      }
      final km = GeoUtils.haversineKm(lat, lng, zone.latitude, zone.longitude);
      final rounded = (km * 10).roundToDouble() / 10;
      return zone.copyWithDistance(rounded);
    }).toList();

    updated.sort((a, b) {
      if (a.distanceKm != null && b.distanceKm != null) {
        return a.distanceKm!.compareTo(b.distanceKm!);
      }
      final pCmp = _priorityRank(a.priority).compareTo(_priorityRank(b.priority));
      if (pCmp != 0) return pCmp;
      return a.name.compareTo(b.name);
    });

    _safeZones = updated;
  }

  static int _priorityRank(String priority) {
    return switch (priority.toLowerCase()) {
      'high' => 0,
      'medium' => 1,
      _ => 2,
    };
  }

  /// Loads actual emergency shelters from Supabase `public.safe_zones` with
  /// SQLite offline fallback, real GPS distances, and realtime updates.
  Future<void> loadShelters({bool force = false}) async {
    final repo = _safeZoneRepo;
    if (repo == null) return;
    if (!force && _inFlightShelters != null) return _inFlightShelters!;
    if (!force &&
        _sheltersSyncedAt != null &&
        DateTime.now().difference(_sheltersSyncedAt!) < _softRefreshCooldown &&
        _safeZones.isNotEmpty &&
        !_isSheltersCached) {
      return;
    }

    final future = () async {
      if (_safeZones.isEmpty) {
        _sheltersState = DataLoadState.loading;
      }
      _sheltersError = null;
      notifyListeners();

      try {
        final liveShelters = await repo.fetchActiveShelters(limit: 100);
        _safeZones = liveShelters;
        _recomputeShelterDistances();
        _sheltersState = DataLoadState.loaded;
        _sheltersError = null;
        final now = DateTime.now();
        _sheltersSyncedAt = now;
        _isSheltersCached = false;
        _emergencyInfoModuleState = ModuleSyncState(
          status: liveShelters.isNotEmpty
              ? ModuleSyncStatus.fresh
              : ModuleSyncStatus.unavailable,
          lastUpdatedAt: now,
          hasData: liveShelters.isNotEmpty,
        );
        await _cacheService.saveSafeZones(liveShelters);
        if (!_connectivity.isOffline) {
          _recordSupabaseSync();
        }
        _safeZoneUnsub ??= repo.subscribeToUpdates(() {
          loadShelters(force: true);
        });
      } catch (err) {
        AppLogger.warn('API', 'shelters_supabase_error', {
          'errorType': err.runtimeType.toString(),
        });
        _sheltersError = 'Unable to load shelters from server. Showing cached data.';
        if (_safeZones.isEmpty) {
          _sheltersState = DataLoadState.error;
          _emergencyInfoModuleState = ModuleSyncState(
            status: ModuleSyncStatus.failed,
            lastUpdatedAt: _sheltersSyncedAt,
            errorMessage: _sheltersError,
            hasData: false,
          );
        } else {
          _isSheltersCached = true;
          _sheltersState = DataLoadState.loaded;
          _emergencyInfoModuleState = ModuleSyncState(
            status: ModuleSyncStatus.cached,
            lastUpdatedAt: _sheltersSyncedAt,
            errorMessage: _sheltersError,
            hasData: true,
          );
        }
      } finally {
        _inFlightShelters = null;
        _safeNotify();
      }
    }();

    _inFlightShelters = future;
    return future;
  }

  /// Loads the authenticated citizen's private incident history from Supabase
  /// with SQLite cache fallback and realtime status updates.
  Future<void> loadIncidents({bool force = false}) async {
    final repo = _incidentRepo;
    final userId = _syncedUserId;
    if (repo == null || userId == null || userId.isEmpty) return;
    if (!force && _inFlightIncidents != null) return _inFlightIncidents!;

    final future = () async {
      if (_incidents.isEmpty) {
        _incidentsState = DataLoadState.loading;
      }
      _incidentsError = null;
      notifyListeners();

      try {
        final rows = await repo.fetchMyIncidents(userId: userId, limit: 40);
        _incidents = rows;
        _incidentsState = DataLoadState.loaded;
        _incidentsError = null;
        _incidentsSyncedAt = DateTime.now();
        _isIncidentsCached = false;
        await _cacheService.saveIncidents(userId, rows);
        _mergePublicIncidentsFromList(
          rows.where((r) => r.isPublicMapVisible).toList(),
        );
        _recordSupabaseSync();
        _incidentsUnsub ??= repo.subscribeToMyIncidents(
          userId: userId,
          onChanged: () => loadIncidents(force: true),
        );
      } catch (err) {
        AppLogger.warn('API', 'incidents_supabase_error', {
          'errorType': err.runtimeType.toString(),
        });
        _incidentsError = 'Unable to reach server for incident history.';
        if (_incidents.isEmpty) {
          _incidentsState = DataLoadState.error;
        } else {
          _isIncidentsCached = true;
          _incidentsState = DataLoadState.loaded;
        }
      } finally {
        _inFlightIncidents = null;
        _safeNotify();
      }
    }();

    _inFlightIncidents = future;
    return future;
  }

  void _mergePublicIncidentsFromList(List<IncidentReport> incoming) {
    if (incoming.isEmpty) return;
    final byId = <String, IncidentReport>{
      for (final item in _publicMapIncidents) item.id: item,
    };
    for (final item in incoming) {
      if (item.isPublicMapVisible) {
        byId[item.id] = item;
      } else {
        byId.remove(item.id);
      }
    }
    final merged = byId.values.toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000)));
    _publicMapIncidents = merged;
    unawaited(_cacheService.savePublicMapIncidents(merged));
  }

  /// Fetches publicly visible map incidents (`community_reported`, `verified`,
  /// `in_progress`, `resolved`) from Supabase and FastAPI backend and subscribes to Realtime.
  Future<void> loadPublicMapIncidents({bool force = false}) async {
    if (!force && _inFlightPublicMapIncidents != null) {
      return _inFlightPublicMapIncidents!;
    }
    if (!force &&
        _publicMapIncidentsSyncedAt != null &&
        DateTime.now().difference(_publicMapIncidentsSyncedAt!) <
            _softRefreshCooldown &&
        _publicMapIncidents.isNotEmpty &&
        !_isPublicMapIncidentsCached) {
      return;
    }
    final future = () async {
      try {
        final combined = <String, IncidentReport>{};
        final repo = _incidentRepo;
        if (repo is RiskWorkflowIncidentRepository) {
          final riskRepo = repo as RiskWorkflowIncidentRepository;
          try {
            final supabasePublic =
                await riskRepo.fetchPublicMapIncidents(limit: 60);
            for (final item in supabasePublic) {
              if (item.isPublicMapVisible) {
                combined[item.id] = item;
              }
            }
            if (riskRepo is SupabaseIncidentRepository &&
                _syncedUserId != null &&
                _syncedUserId!.isNotEmpty) {
              final myVotes = await riskRepo.fetchMyIncidentResponses(
                userId: _syncedUserId!,
              );
              if (myVotes.isNotEmpty) {
                _myVotedIncidentActions.addAll(myVotes);
              }
              final dbThreshold =
                  await riskRepo.fetchCommunityConfirmThreshold();
              if (dbThreshold >= 1) {
                _communityConfirmThreshold = dbThreshold;
              }
            }
            _publicIncidentsUnsub ??= riskRepo.subscribeToPublicMapIncidents(
              onChanged: () => loadPublicMapIncidents(force: true),
            );
          } catch (_) {}
        }
        if (!_connectivity.isOffline) {
          try {
            final backendPublic = await _apiService.fetchPublicMapIncidents();
            for (final item in backendPublic) {
              if (item.isPublicMapVisible) {
                combined.putIfAbsent(item.id, () => item);
              }
            }
          } catch (_) {}
        }
        if (_disposed) return;
        if (combined.isNotEmpty || _publicMapIncidents.isEmpty) {
          // Keep local user's immediately visible submissions even before server echo.
          for (final local in _incidents) {
            if (local.isPublicMapVisible) {
              combined.putIfAbsent(local.id, () => local);
            }
          }
          final nextList = combined.values.toList()
            ..sort((a, b) => (b.createdAt ?? DateTime(2000))
                .compareTo(a.createdAt ?? DateTime(2000)));
          _publicMapIncidents = nextList;
          _publicMapIncidentsSyncedAt = DateTime.now();
          _isPublicMapIncidentsCached = false;
          unawaited(_cacheService.savePublicMapIncidents(nextList));
          _safeNotify();
        }
      } finally {
        _inFlightPublicMapIncidents = null;
      }
    }();
    _inFlightPublicMapIncidents = future;
    return future;
  }

  /// Checks backend for nearby duplicate open reports before submitting.
  Future<List<IncidentReport>> checkPotentialDuplicates({
    required String category,
    required double lat,
    required double long,
  }) async {
    if (_connectivity.isOffline) return const [];
    if (!_hasValidCoordinates(lat, long)) return const [];
    try {
      return await _apiService.checkDuplicateIncidents(
        category: category,
        lat: lat,
        long: long,
      );
    } catch (err) {
      AppLogger.warn('API', 'duplicate_check_failed', {
        'errorType': err.runtimeType.toString(),
      });
      return const [];
    }
  }

  /// Submits or updates a citizen's community verification response
  /// (`confirm`, `cannot_confirm`, `inaccurate`, or `worsened`).
  ///
  /// Enforces:
  /// - Authenticated user required
  /// - Original reporter cannot confirm/respond to their own incident
  /// - Duplicate identical response blocked; switching response updates counts
  /// - Threshold promotes `community_unverified` -> `community_confirmed` (NEVER `officially_verified`)
  /// - Real failures are surfaced cleanly instead of silently dropped
  Future<void> confirmPublicIncident({
    required String incidentId,
    required String voteType,
    String note = '',
  }) async {
    final userId = _syncedUserId;
    if (userId == null || userId.isEmpty) {
      throw StateError('Sign in to confirm or update incident reports.');
    }
    final cleanVote = voteType.trim().toLowerCase();
    if (!const {'confirm', 'cannot_confirm', 'inaccurate', 'worsened'}
        .contains(cleanVote)) {
      throw StateError('Unsupported response type.');
    }
    if (_inFlightVoteIncidentIds.contains(incidentId)) {
      throw StateError('Your response is already being submitted. Please wait.');
    }

    IncidentReport? target;
    for (final inc in _publicMapIncidents) {
      if (inc.id == incidentId) {
        target = inc;
        break;
      }
    }
    if (target == null) {
      for (final inc in _incidents) {
        if (inc.id == incidentId) {
          target = inc;
          break;
        }
      }
    }
    if (target != null && target.userId.isNotEmpty && target.userId == userId) {
      throw StateError(
        'You cannot confirm or respond to your own incident report.',
      );
    }

    final previousVote = _myVotedIncidentActions[incidentId];
    if (previousVote == cleanVote) {
      throw StateError('You already recorded this feedback on this incident.');
    }

    _inFlightVoteIncidentIds.add(incidentId);
    notifyListeners();

    try {
      final repo = _incidentRepo;
      IncidentReport? backendUpdated;
      var saved = false;
      Object? lastErr;

      if (repo is RiskWorkflowIncidentRepository) {
        try {
          await (repo as RiskWorkflowIncidentRepository).confirmIncident(
            incidentId: incidentId,
            userId: userId,
            voteType: cleanVote,
            note: note,
          );
          saved = true;
        } catch (err) {
          lastErr = err;
          final msg = err.toString().toLowerCase();
          if (msg.contains('already') ||
              msg.contains('own incident') ||
              msg.contains('permission denied')) {
            rethrow;
          }
        }
      }

      if (!_connectivity.isOffline) {
        try {
          backendUpdated = await _apiService.confirmIncident(
            incidentId: incidentId,
            userId: userId,
            voteType: cleanVote,
            note: note,
          );
          if (backendUpdated != null) saved = true;
        } catch (err) {
          lastErr ??= err;
          final msg = err.toString().toLowerCase();
          if (msg.contains('own incident') || msg.contains('403')) {
            throw StateError(
              'You cannot confirm or respond to your own incident report.',
            );
          }
        }
      }

      if (!saved) {
        throw lastErr ??
            StateError(
              'Unable to submit your response right now. Check your connection and retry.',
            );
      }

      _myVotedIncidentActions[incidentId] = cleanVote;
      _publicMapIncidents = _publicMapIncidents.map((inc) {
        if (inc.id != incidentId) return inc;
        if (backendUpdated != null) return backendUpdated;

        var nextConfirm = inc.confirmCount;
        var nextCannot = inc.cannotConfirmCount;
        var nextInaccurate = inc.inaccurateCount;
        var nextWorsened = inc.worsenedCount;

        // Decrement previous vote when the same citizen switches response
        if (previousVote == 'confirm' && nextConfirm > 0) nextConfirm--;
        if (previousVote == 'cannot_confirm' && nextCannot > 0) nextCannot--;
        if (previousVote == 'inaccurate' && nextInaccurate > 0) nextInaccurate--;
        if (previousVote == 'worsened' && nextWorsened > 0) nextWorsened--;

        // Increment newly selected response
        if (cleanVote == 'confirm') nextConfirm++;
        if (cleanVote == 'cannot_confirm') nextCannot++;
        if (cleanVote == 'inaccurate') nextInaccurate++;
        if (cleanVote == 'worsened') nextWorsened++;

        // Promote to community_confirmed only; NEVER officially_verified
        final nextCommStatus = inc.resolvedCommunityStatus == 'officially_verified'
            ? 'officially_verified'
            : (nextConfirm >= _communityConfirmThreshold
                ? 'community_confirmed'
                : 'community_unverified');

        return inc.copyWith(
          confirmCount: nextConfirm,
          cannotConfirmCount: nextCannot,
          inaccurateCount: nextInaccurate,
          worsenedCount: nextWorsened,
          communityVerificationStatus: nextCommStatus,
        );
      }).toList();
      unawaited(_cacheService.savePublicMapIncidents(_publicMapIncidents));
      // Refresh authoritative server state asynchronously when Supabase is active
      if (repo is SupabaseIncidentRepository) {
        unawaited(loadPublicMapIncidents(force: true));
      }
    } finally {
      _inFlightVoteIncidentIds.remove(incidentId);
      notifyListeners();
    }
  }

  bool _hasValidCoordinates(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (lat.isNaN || lng.isNaN || !lat.isFinite || !lng.isFinite) return false;
    if (lat == 0.0 && lng == 0.0) return false;
    return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0;
  }

  /// Submits a validated incident report with camera-captured geo-tagged evidence.
  /// When offline or when upload fails due to transient network/timeout errors,
  /// saves photo + GPS + metadata locally in SQLite for priority auto-sync.
  /// Never silently drops upload errors or leaves orphaned images in Storage.
  Future<IncidentReport> submitIncident({
    required String category,
    required String title,
    required String description,
    required String severity,
    required String taluka,
    required String location,
    required CapturedEvidencePhoto evidencePhoto,
    String supportingInfo = '',
    bool threatToSafety = false,
    bool immediatePublicAwareness = false,
    bool allowWithoutGeoVerification = false,
  }) async {
    if (_isSubmittingIncident) {
      throw StateError('An incident submission is already in progress. Please wait.');
    }
    final repo = _incidentRepo;
    final userId = _syncedUserId;
    if (repo == null || userId == null || userId.isEmpty) {
      throw StateError('Please sign in to submit an incident report.');
    }
    final hasValidCoords = _hasValidCoordinates(
      evidencePhoto.latitude,
      evidencePhoto.longitude,
    );
    final hasAnyCoord =
        evidencePhoto.latitude != null || evidencePhoto.longitude != null;
    if (!allowWithoutGeoVerification) {
      if (!evidencePhoto.isGeoVerified || !hasValidCoords) {
        throw StateError(
          'Valid geo-verified camera photograph with GPS coordinates is required.',
        );
      }
    } else if (hasAnyCoord && !hasValidCoords) {
      throw StateError(
        'Selected coordinates are invalid. Pick a valid map location or submit without coordinates.',
      );
    }

    final resolvedLat = hasValidCoords ? evidencePhoto.latitude : null;
    final resolvedLng = hasValidCoords ? evidencePhoto.longitude : null;
    final effectiveGeoVerified = evidencePhoto.isGeoVerified && hasValidCoords;

    _isSubmittingIncident = true;
    _safeNotify();

    final requestId = OfflineDatabaseService.generateRequestId('');
    final submittedBy =
        _profile.fullName.trim().isNotEmpty ? _profile.fullName.trim() : 'Citizen';
    var uploadedPhotoPath = '';

    try {
      if (!_connectivity.isOffline) {
        try {
          IncidentReport created;
          if (repo is SupabaseIncidentRepository) {
            final uploadRes = await repo.uploadEvidenceForBackend(
              userId: userId,
              evidencePhoto: evidencePhoto,
              clientRequestId: requestId,
            );
            uploadedPhotoPath = uploadRes.photoPath;
            final photoUrl = uploadRes.photoUrl;
            final bearerToken = uploadRes.accessToken;

            Map<String, dynamic>? apiRes;
            Object? backendErr;
            try {
              apiRes = await _apiService.submitIncidentReport(
                {
                  'user_id': userId,
                  'submitted_by': submittedBy,
                  'category': category,
                  'title': title.trim(),
                  'description': description.trim(),
                  'severity': severity,
                  'taluka': taluka,
                  'talukaId': taluka.toLowerCase(),
                  'location': location.trim(),
                  'supporting_info': supportingInfo.trim(),
                  'lat': resolvedLat,
                  'long': resolvedLng,
                  'location_accuracy_meters': effectiveGeoVerified
                      ? evidencePhoto.accuracyMeters
                      : null,
                  'is_geo_verified': effectiveGeoVerified,
                  'photo_path': uploadedPhotoPath,
                  'photo_url': photoUrl,
                  'photo_captured_at': evidencePhoto.capturedAtUtc.toUtc().toIso8601String(),
                  'client_request_id': requestId,
                },
                bearerToken: bearerToken,
                clientRequestId: requestId,
              );
            } catch (err) {
              backendErr = err;
              debugPrint('[IncidentSubmit] Backend report call failed, falling back to Supabase: $err');
            }

            if (apiRes != null && apiRes['duplicate_prevented'] == true) {
              await repo.removeUploadedEvidence(uploadedPhotoPath);
              uploadedPhotoPath = '';
              throw StateError(
                (apiRes['message'] ?? 'A similar report was already submitted recently.').toString(),
              );
            }

            final supabaseSync = apiRes?['supabase_sync'];
            final persistedToSupabase =
                supabaseSync is Map && supabaseSync['persisted'] == true;
            final rawInc = apiRes?['incident'];

            if (apiRes != null && persistedToSupabase && rawInc is Map<String, dynamic>) {
              created = IncidentReport.fromSupabase(rawInc, photoSignedUrl: photoUrl);
              uploadedPhotoPath = ''; // Ownership transferred to persisted record
            } else {
              // Persist directly to Supabase `public.incidents` reusing the uploaded photo
              // when Render is sleeping/unreachable OR lacks Supabase persistence credentials.
              if (backendErr != null && !_isTransientNetworkError(backendErr)) {
                await repo.removeUploadedEvidence(uploadedPhotoPath);
                uploadedPhotoPath = '';
                throw backendErr;
              }
              created = await repo.submitIncidentWithRisk(
                userId: userId,
                submittedBy: submittedBy,
                category: category,
                title: title,
                description: description,
                severity: severity,
                taluka: taluka,
                location: location,
                supportingInfo: supportingInfo,
                evidencePhoto: evidencePhoto,
                clientRequestId: requestId,
                threatToSafety: threatToSafety,
                immediatePublicAwareness: immediatePublicAwareness,
                allowWithoutGeoVerification: allowWithoutGeoVerification,
                existingPhotoPath: uploadedPhotoPath,
                existingPhotoUrl: photoUrl,
              );
              uploadedPhotoPath = ''; // Ownership transferred
            }
          } else if (repo is RiskWorkflowIncidentRepository) {
            created = await (repo as RiskWorkflowIncidentRepository).submitIncidentWithRisk(
              userId: userId,
              submittedBy: submittedBy,
              category: category,
              title: title,
              description: description,
              severity: severity,
              taluka: taluka,
              location: location,
              supportingInfo: supportingInfo,
              evidencePhoto: evidencePhoto,
              clientRequestId: requestId,
              threatToSafety: threatToSafety,
              immediatePublicAwareness: immediatePublicAwareness,
            );
          } else {
            created = await repo.submitIncident(
              userId: userId,
              submittedBy: submittedBy,
              category: category,
              title: title,
              description: description,
              severity: severity,
              taluka: taluka,
              location: location,
              supportingInfo: supportingInfo,
              evidencePhoto: evidencePhoto,
              clientRequestId: requestId,
            );
          }

          _incidents = [created, ..._incidents.where((i) => i.id != created.id)];
          if (created.isPublicMapVisible) {
            _mergePublicIncidentsFromList([created]);
            unawaited(loadPublicMapIncidents(force: true));
          }
          _incidentsState = DataLoadState.loaded;
          _incidentsSyncedAt = DateTime.now();
          _isIncidentsCached = false;
          await _cacheService.saveIncidents(userId, _incidents);
          _recordGlobalSync();
          return created;
        } catch (err) {
          if (uploadedPhotoPath.isNotEmpty && repo is SupabaseIncidentRepository) {
            await repo.removeUploadedEvidence(uploadedPhotoPath);
            uploadedPhotoPath = '';
          }
          if (!_isTransientNetworkError(err)) {
            rethrow;
          }
          debugPrint('[IncidentSubmit] Transient failure, queueing offline: $err');
          _connectivity.reportNetworkFailure();
        }
      }

      // Offline or transient network error: persist photo & metadata in SQLite queue.
      final mediaPath = await _cacheService.database.saveOfflineMedia(
        userId: userId,
        fileName: 'incident_$requestId.jpg',
        bytes: evidencePhoto.bytes,
      );

      final now = DateTime.now();
      final op = QueuedSyncOperation(
        requestId: requestId,
        userId: userId,
        type: QueuedOperationType.incident,
        status: QueuedOperationStatus.pending,
        localMediaPath: mediaPath,
        payload: {
          'submittedBy': submittedBy,
          'category': category,
          'title': title.trim(),
          'description': description.trim(),
          'severity': severity,
          'taluka': taluka,
          'location': location.trim(),
          'supportingInfo': supportingInfo.trim(),
          'threatToSafety': threatToSafety,
          'immediatePublicAwareness': immediatePublicAwareness,
          'latitude': resolvedLat,
          'longitude': resolvedLng,
          'accuracyMeters':
              effectiveGeoVerified ? evidencePhoto.accuracyMeters : null,
          'isGeoVerified': effectiveGeoVerified,
          'allowWithoutGeoVerification': allowWithoutGeoVerification,
          'capturedAtUtc': evidencePhoto.capturedAtUtc.toUtc().toIso8601String(),
          'mimeType': evidencePhoto.mimeType,
          'fileName': evidencePhoto.fileName,
        },
        createdAt: now,
        updatedAt: now,
      );
      await _syncEngine.enqueue(op);

      return IncidentReport(
        id: requestId,
        referenceId: 'QUEUED-${requestId.substring(0, 6).toUpperCase()}',
        userId: userId,
        category: category,
        title: title.trim(),
        severity: severity,
        taluka: taluka,
        locationNote: location.trim(),
        description: description.trim(),
        supportingInfo: supportingInfo.trim(),
        latitude: resolvedLat,
        longitude: resolvedLng,
        locationAccuracyMeters:
            effectiveGeoVerified ? evidencePhoto.accuracyMeters : null,
        isGeoVerified: effectiveGeoVerified,
        photoCapturedAt: evidencePhoto.capturedAtUtc,
        submittedBy: submittedBy,
        reportedAtLabel: 'Saved offline • Pending sync',
        status: 'pending_sync',
        threatToSafety: threatToSafety,
        immediatePublicAwareness: immediatePublicAwareness,
        createdAt: now,
      );
    } finally {
      _isSubmittingIncident = false;
      _safeNotify();
    }
  }

  /// Loads Lost & Found reports from Supabase `public.lost_found` with SQLite cache fallback.
  Future<void> loadLostFound({
    String taluka = '',
    String type = '',
    String category = '',
    String status = '',
    String search = '',
    bool force = false,
  }) async {
    final repo = _lostFoundRepo;
    if (repo == null) return;
    if (!force && _inFlightLostFound != null) return _inFlightLostFound!;

    final future = () async {
      if (_lostFoundEntries.isEmpty) {
        _lostFoundState = DataLoadState.loading;
      }
      _lostFoundError = null;
      notifyListeners();

      try {
        final rows = await repo.fetchReports(
          taluka: taluka,
          type: type,
          category: category,
          status: status,
          search: search,
          limit: 50,
        );
        _lostFoundEntries = rows;
        _lostFoundState = DataLoadState.loaded;
        _lostFoundError = null;
        _lostFoundSyncedAt = DateTime.now();
        _isLostFoundCached = false;
        if (taluka.isEmpty &&
            type.isEmpty &&
            category.isEmpty &&
            status.isEmpty &&
            search.isEmpty) {
          await _cacheService.saveLostFound(rows);
        }
        _recordSupabaseSync();
        _lostFoundUnsub ??= repo.subscribeToUpdates(() {
          loadLostFound(
            taluka: taluka,
            type: type,
            category: category,
            status: status,
            search: search,
            force: true,
          );
        });
      } catch (err) {
        AppLogger.warn('API', 'lost_found_supabase_error', {
          'errorType': err.runtimeType.toString(),
        });
        _lostFoundError = 'Unable to sync Lost & Found records right now.';
        if (_lostFoundEntries.isEmpty) {
          _lostFoundState = DataLoadState.error;
        } else {
          _isLostFoundCached = true;
          _lostFoundState = DataLoadState.loaded;
        }
      } finally {
        _inFlightLostFound = null;
        _safeNotify();
      }
    }();

    _inFlightLostFound = future;
    return future;
  }

  /// Publishes a Lost or Found report to Supabase `public.lost_found`,
  /// queueing offline when disconnected or experiencing transient timeouts.
  Future<LostFoundEntry> createLostFoundReport({
    required LostFoundType type,
    required String title,
    required String category,
    required String location,
    required String incidentDate,
    required String description,
    required String contactName,
    required String contactPhone,
    required String contactPreference,
    required String taluka,
    Uint8List? imageBytes,
    String? imageFileName,
    String? imageMimeType,
  }) async {
    final repo = _lostFoundRepo;
    final userId = _syncedUserId;
    if (repo == null || userId == null || userId.isEmpty) {
      throw StateError('Please sign in to submit a Lost & Found report.');
    }

    final requestId = OfflineDatabaseService.generateRequestId('lf');

    if (!_connectivity.isOffline) {
      try {
        final created = await repo.createReport(
          userId: userId,
          type: type,
          title: title,
          category: category,
          location: location,
          incidentDate: incidentDate,
          description: description,
          contactName: contactName,
          contactPhone: contactPhone,
          contactPreference: contactPreference,
          taluka: taluka,
          imageBytes: imageBytes,
          imageFileName: imageFileName,
          imageMimeType: imageMimeType,
          clientRequestId: requestId,
        );

        _lostFoundEntries = [created, ..._lostFoundEntries];
        _lostFoundState = DataLoadState.loaded;
        _lostFoundSyncedAt = DateTime.now();
        _isLostFoundCached = false;
        await _cacheService.saveLostFound(_lostFoundEntries);
        _recordGlobalSync();
        notifyListeners();
        return created;
      } catch (err) {
        if (!_isTransientNetworkError(err)) {
          rethrow;
        }
        _connectivity.reportNetworkFailure();
      }
    }

    String? mediaPath;
    if (imageBytes != null && imageBytes.isNotEmpty) {
      mediaPath = await _cacheService.database.saveOfflineMedia(
        userId: userId,
        fileName: 'lf_$requestId.jpg',
        bytes: imageBytes,
      );
    }

    final now = DateTime.now();
    await _syncEngine.enqueue(
      QueuedSyncOperation(
        requestId: requestId,
        userId: userId,
        type: QueuedOperationType.lostFound,
        status: QueuedOperationStatus.pending,
        localMediaPath: mediaPath,
        payload: {
          'type': type == LostFoundType.lost ? 'LOST' : 'FOUND',
          'title': title.trim(),
          'category': category.trim(),
          'location': location.trim(),
          'incidentDate': incidentDate.trim(),
          'description': description.trim(),
          'contactName': contactName.trim(),
          'contactPhone': contactPhone.trim(),
          'contactPreference': contactPreference.trim(),
          'taluka': taluka.trim(),
          'imageFileName': imageFileName,
          'imageMimeType': imageMimeType,
        },
        createdAt: now,
        updatedAt: now,
      ),
    );

    return LostFoundEntry(
      id: requestId,
      userId: userId,
      type: type,
      title: title.trim(),
      description: description.trim(),
      category: category.trim(),
      location: location.trim(),
      incidentDate: incidentDate.trim(),
      taluka: taluka.trim(),
      status: 'PENDING_SYNC',
      contactName: contactName.trim(),
      contactPhone: contactPhone.trim(),
      contactPreference: contactPreference.trim(),
      createdAt: now,
    );
  }

  /// Deletes a Lost & Found report owned by the authenticated citizen.
  Future<void> deleteLostFoundReport(LostFoundEntry entry) async {
    final repo = _lostFoundRepo;
    final userId = _syncedUserId;
    if (repo == null || userId == null || userId.isEmpty) {
      throw StateError('Authentication required.');
    }
    if (entry.userId != userId) {
      throw StateError('You can only delete your own reports.');
    }

    await repo.deleteReport(
      reportId: entry.id,
      userId: userId,
      imagePath: entry.imagePath,
    );
    _lostFoundEntries =
        _lostFoundEntries.where((e) => e.id != entry.id).toList();
    await _cacheService.saveLostFound(_lostFoundEntries);
    notifyListeners();
  }

  /// Loads persistent taluka-based community incident notifications for the
  /// authenticated citizen with SQLite offline cache and Realtime reconnect catch-up.
  Future<void> loadNotifications({bool force = false}) async {
    final repo = _notificationRepo;
    final userId = _syncedUserId;
    if (repo == null || userId == null || userId.isEmpty) return;
    if (!force && _inFlightNotifications != null) return _inFlightNotifications!;

    final future = () async {
      if (_notifications.isEmpty) {
        _notificationsState = DataLoadState.loading;
      }
      _notificationsError = null;
      notifyListeners();

      try {
        final rows = await repo.fetchMyNotifications(userId: userId, limit: 50);
        _notifications = rows;
        _notificationsState = DataLoadState.loaded;
        _notificationsError = null;
        _notificationsSyncedAt = DateTime.now();
        _isNotificationsCached = false;
        await _cacheService.saveCitizenNotifications(userId, rows);
        _recordSupabaseSync();
        _notificationsUnsub ??= repo.subscribeToMyNotifications(
          userId: userId,
          onChanged: (incoming) {
            if (incoming != null && incoming.id.isNotEmpty) {
              final existingIdx =
                  _notifications.indexWhere((n) => n.id == incoming.id);
              if (existingIdx >= 0) {
                final updated = List<CitizenNotification>.from(_notifications);
                updated[existingIdx] = incoming;
                _notifications = updated;
              } else {
                _notifications = [incoming, ..._notifications];
              }
              _notificationsSyncedAt = DateTime.now();
              _isNotificationsCached = false;
              unawaited(
                _cacheService.saveCitizenNotifications(userId, _notifications),
              );
              notifyListeners();
            } else {
              unawaited(loadNotifications(force: true));
            }
          },
          onReconnected: () {
            unawaited(loadNotifications(force: true));
          },
        );
      } catch (err) {
        AppLogger.warn('API', 'notifications_supabase_error', {
          'errorType': err.runtimeType.toString(),
        });
        _notificationsError = 'Unable to refresh community notifications.';
        if (_notifications.isEmpty) {
          _notificationsState = DataLoadState.error;
        } else {
          _isNotificationsCached = true;
          _notificationsState = DataLoadState.loaded;
        }
      } finally {
        _inFlightNotifications = null;
        _safeNotify();
      }
    }();

    _inFlightNotifications = future;
    return future;
  }

  /// Marks a single citizen notification as read both locally and on Supabase.
  Future<void> markNotificationRead(String notificationId) async {
    final userId = _syncedUserId;
    if (userId == null || userId.isEmpty) return;
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx < 0 || _notifications[idx].isRead) return;

    final now = DateTime.now();
    final updated = List<CitizenNotification>.from(_notifications);
    updated[idx] = updated[idx].copyWith(isRead: true, readAt: now);
    _notifications = updated;
    unawaited(_cacheService.saveCitizenNotifications(userId, _notifications));
    notifyListeners();

    final repo = _notificationRepo;
    if (repo != null && !_connectivity.isOffline) {
      try {
        await repo.markAsRead(notificationId: notificationId, userId: userId);
      } catch (err) {
        debugPrint('[Notifications] Mark-read sync note: $err');
      }
    }
  }

  void markAlertsAsRead() {
    var added = false;
    for (final alert in _alerts) {
      if (_seenAlertIds.add(alert.id)) {
        added = true;
      }
    }
    if (added) notifyListeners();
  }

  void setSafetyCategory(SafetyDisasterCategory category) {
    if (_selectedSafetyCategory == category) return;
    _selectedSafetyCategory = category;
    notifyListeners();
  }

  void resetSosStatus() {
    _sosDeliveryStatus = SosDeliveryStatus.idle;
    _lastSosError = null;
    notifyListeners();
  }

  /// Non-blocking health ping triggered when opening the SOS confirmation dialog
  /// so a sleeping backend (e.g. Render free tier) starts waking up before the
  /// citizen confirms submission.
  void warmUpBackendForSos() {
    if (_connectivity.isOffline) return;
    unawaited(_connectivity.startBackgroundWakeUpProbe());
  }

  bool _hasFreshAccurateGpsFix() {
    if (_currentLat == null || _currentLong == null || _lastGpsFixAt == null) {
      return false;
    }
    if (_locationStatus != LocationStateStatus.granted) return false;
    final age = DateTime.now().difference(_lastGpsFixAt!);
    if (age > _freshGpsMaxAge) return false;
    final accuracy = _lastGpsAccuracyMeters;
    if (accuracy != null && accuracy.isFinite && accuracy > 150.0) {
      return false;
    }
    return true;
  }

  /// Captures verified GPS coordinates and transmits an emergency SOS distress
  /// signal to `POST /sos` with a unique `clientRequestId`.
  ///
  /// Performance & reliability guarantees:
  /// - Blocks concurrent duplicate submissions inside the provider.
  /// - Reuses a fresh (<60s), accurate live GPS fix immediately (0ms wait)
  ///   while refreshing location silently in the background.
  /// - Bounds high-accuracy GPS acquisition (4s with known coords, 6s without)
  ///   so low-end devices / poor sky visibility never stall for 12s+.
  /// - NEVER marks SOS as `sent` unless the backend confirms receipt.
  /// - When offline or unreachable, saves the SOS payload locally in SQLite
  ///   priority-0 queue as [SosDeliveryStatus.queuedOffline].
  Future<bool> submitSosEmergency({
    required String emergencyType,
    required int peopleCount,
    required String notes,
  }) async {
    if (_isSendingSos || _sosDeliveryStatus == SosDeliveryStatus.sending) {
      return false;
    }

    _isSendingSos = true;
    _sosDeliveryStatus = SosDeliveryStatus.sending;
    _lastSosError = null;
    _lastSosId = null;
    notifyListeners();

    final requestId = OfflineDatabaseService.generateRequestId('sos');

    try {
      var lat = _currentLat;
      var lng = _currentLong;

      if (_hasFreshAccurateGpsFix()) {
        // Already have a recent, accurate GPS fix — transmit immediately and
        // refresh location asynchronously in the background.
        unawaited(refreshLocation(requestPermissionIfNeeded: false));
      } else {
        if (lat == null || lng == null) {
          final lastKnown = await _locationService.getLastKnownPosition();
          if (lastKnown != null && lastKnown.hasCoordinates) {
            lat = lastKnown.latitude;
            lng = lastKnown.longitude;
            _currentLat = lat;
            _currentLong = lng;
            _recomputeShelterDistances();
          }
        }

        final hasFallback = lat != null && lng != null;
        final gpsBudget =
            hasFallback ? _sosGpsWaitWithFallback : _sosGpsWaitNoFallback;

        LocationFetchResult? locResult;
        try {
          locResult = await _locationService
              .resolveCurrentPosition(
                requestPermissionIfNeeded: true,
                highAccuracy: true,
              )
              .timeout(gpsBudget);
        } on TimeoutException {
          locResult = null;
        }

        if (locResult != null) {
          _locationStatus = locResult.status;
          _locationErrorMessage = locResult.errorMessage;
          if (locResult.hasCoordinates) {
            lat = locResult.latitude;
            lng = locResult.longitude;
            _currentLat = lat;
            _currentLong = lng;
            _lastGpsFixAt = DateTime.now();
            _lastGpsAccuracyMeters = locResult.accuracyMeters;
            _recomputeShelterDistances();
          } else if (!hasFallback) {
            if (locResult.status == LocationStateStatus.deniedForever ||
                locResult.status == LocationStateStatus.serviceDisabled ||
                locResult.status == LocationStateStatus.denied) {
              _sosDeliveryStatus = SosDeliveryStatus.failed;
              _lastSosError = locResult.errorMessage ??
                  'Location permission is required to send verified GPS coordinates with your SOS.';
              notifyListeners();
              return false;
            }
          }
        }

        if (lat == null || lng == null) {
          final fallback = GeoUtils.findTaluka(_selectedTaluka);
          lat = fallback.lat;
          lng = fallback.long;
        }
      }

      final contactName = _profile.fullName.trim().isNotEmpty
          ? _profile.fullName.trim()
          : 'Citizen';
      final contactPhone = _profile.phone.trim();
      final placeDesc = _locationLabel?.trim().isNotEmpty == true
          ? _locationLabel!.trim()
          : '$_selectedTaluka, Maharashtra';
      final combinedAddress =
          notes.trim().isNotEmpty ? '$placeDesc • ${notes.trim()}' : placeDesc;
      final specialNeeds = notes.trim().isNotEmpty ? notes.trim() : 'None';

      final userId = (_syncedUserId != null && _syncedUserId!.isNotEmpty)
          ? _syncedUserId!
          : 'anonymous_citizen';
      final now = DateTime.now();

      final sosOp = QueuedSyncOperation(
        requestId: requestId,
        userId: userId,
        type: QueuedOperationType.sos,
        status: QueuedOperationStatus.pending,
        payload: {
          'taluka': _selectedTaluka,
          'lat': lat!,
          'long': lng!,
          'victimCount': peopleCount,
          'waterLevel': emergencyType,
          'contactName': contactName,
          'contactPhone': contactPhone,
          'addressDescription': combinedAddress,
          'specialNeeds': specialNeeds,
          'locationSummary':
              '${lat.toStringAsFixed(4)}°N, ${lng.toStringAsFixed(4)}°E ($placeDesc)',
        },
        createdAt: now,
        updatedAt: now,
      );

      if (_connectivity.isOffline) {
        await _syncEngine.enqueue(sosOp);
        _sosDeliveryStatus = SosDeliveryStatus.queuedOffline;
        _lastSosTimestamp = now;
        _lastSosLocationSummary =
            '${lat.toStringAsFixed(4)}°N, ${lng.toStringAsFixed(4)}°E ($placeDesc)';
        _lastSosError =
            'You are offline. SOS is saved locally and will auto-send immediately when connection returns. Call 112 now for urgent help.';
        notifyListeners();
        return false;
      }

      final response = await _apiService.submitSos(
        taluka: _selectedTaluka,
        lat: lat,
        long: lng,
        victimCount: peopleCount,
        waterLevel: emergencyType,
        contactName: contactName,
        contactPhone: contactPhone,
        addressDescription: combinedAddress,
        specialNeeds: specialNeeds,
        clientRequestId: requestId,
      );

      final isSuccess = response['success'] == true || response['sos'] is Map;
      if (!isSuccess) {
        await _syncEngine.enqueue(sosOp);
        _sosDeliveryStatus = SosDeliveryStatus.queuedOffline;
        _lastSosError =
            'EOC server did not confirm SOS receipt. Saved locally for automatic retry — call 112 immediately.';
        notifyListeners();
        return false;
      }

      final sosObj = response['sos'];
      _lastSosId = sosObj is Map ? sosObj['id']?.toString() : null;
      _lastSosTimestamp = DateTime.now();
      _lastSosLocationSummary =
          '${lat.toStringAsFixed(4)}°N, ${lng.toStringAsFixed(4)}°E ($placeDesc)';
      _sosDeliveryStatus = SosDeliveryStatus.sent;
      _lastSosError = null;
      _recordGlobalSync();
      notifyListeners();
      return true;
    } catch (err) {
      if (_isTransientNetworkError(err) &&
          _currentLat != null &&
          _currentLong != null) {
        _connectivity.reportNetworkFailure();
        final placeDesc = _locationLabel?.trim().isNotEmpty == true
            ? _locationLabel!.trim()
            : '$_selectedTaluka, Maharashtra';
        final userId = (_syncedUserId != null && _syncedUserId!.isNotEmpty)
            ? _syncedUserId!
            : 'anonymous_citizen';
        final now = DateTime.now();
        await _syncEngine.enqueue(
          QueuedSyncOperation(
            requestId: requestId,
            userId: userId,
            type: QueuedOperationType.sos,
            status: QueuedOperationStatus.pending,
            payload: {
              'taluka': _selectedTaluka,
              'lat': _currentLat!,
              'long': _currentLong!,
              'victimCount': peopleCount,
              'waterLevel': emergencyType,
              'contactName': _profile.fullName.trim().isNotEmpty
                  ? _profile.fullName.trim()
                  : 'Citizen',
              'contactPhone': _profile.phone.trim(),
              'addressDescription': notes.trim().isNotEmpty
                  ? '$placeDesc • ${notes.trim()}'
                  : placeDesc,
              'specialNeeds': notes.trim().isNotEmpty ? notes.trim() : 'None',
              'locationSummary':
                  '${_currentLat!.toStringAsFixed(4)}°N, ${_currentLong!.toStringAsFixed(4)}°E ($placeDesc)',
            },
            createdAt: now,
            updatedAt: now,
          ),
        );
        _sosDeliveryStatus = SosDeliveryStatus.queuedOffline;
        _lastSosTimestamp = now;
        _lastSosLocationSummary =
            '${_currentLat!.toStringAsFixed(4)}°N, ${_currentLong!.toStringAsFixed(4)}°E ($placeDesc)';
        _lastSosError =
            'Network unstable: SOS saved locally and queued for priority auto-send. Call 112 immediately.';
        notifyListeners();
        return false;
      }

      _sosDeliveryStatus = SosDeliveryStatus.failed;
      _lastSosError = err.toString().isNotEmpty
          ? err.toString()
          : 'Unable to deliver SOS to EOC server. Please call 112 immediately.';
      notifyListeners();
      return false;
    } finally {
      _isSendingSos = false;
    }
  }

  Future<SyncOpAttemptResult> _executeQueuedSos(QueuedSyncOperation op) async {
    try {
      final p = op.payload;
      final response = await _apiService.submitSos(
        taluka: (p['taluka'] ?? _selectedTaluka).toString(),
        lat: (p['lat'] as num).toDouble(),
        long: (p['long'] as num).toDouble(),
        victimCount: (p['victimCount'] as num?)?.toInt() ?? 1,
        waterLevel: (p['waterLevel'] ?? 'Flood / Water Trapped').toString(),
        contactName: (p['contactName'] ?? 'Citizen').toString(),
        contactPhone: (p['contactPhone'] ?? '').toString(),
        addressDescription: (p['addressDescription'] ?? '').toString(),
        specialNeeds: (p['specialNeeds'] ?? 'None').toString(),
        clientRequestId: op.requestId,
      );
      final isSuccess = response['success'] == true || response['sos'] is Map;
      if (!isSuccess) {
        return const SyncOpAttemptResult.transientFailure(
          'Backend did not confirm SOS receipt.',
        );
      }
      final sosObj = response['sos'];
      final remoteId = sosObj is Map ? sosObj['id']?.toString() : null;
      _lastSosId = remoteId;
      _lastSosTimestamp = DateTime.now();
      _lastSosLocationSummary = p['locationSummary']?.toString();
      _sosDeliveryStatus = SosDeliveryStatus.sent;
      _lastSosError = null;
      _recordGlobalSync();
      return SyncOpAttemptResult.success(remoteId: remoteId);
    } on SahaayApiException catch (err) {
      if (err.isNetworkError || (err.statusCode ?? 0) >= 500) {
        return SyncOpAttemptResult.transientFailure(err.message);
      }
      return SyncOpAttemptResult.permanentFailure(err.message);
    } catch (err) {
      if (_isTransientNetworkError(err)) {
        return SyncOpAttemptResult.transientFailure(err.toString());
      }
      return SyncOpAttemptResult.permanentFailure(err.toString());
    }
  }

  Future<SyncOpAttemptResult> _executeQueuedIncident(
    QueuedSyncOperation op,
  ) async {
    final repo = _incidentRepo;
    if (repo == null) {
      return const SyncOpAttemptResult.transientFailure(
        'Incident repository unavailable.',
      );
    }
    try {
      final mediaPath = op.localMediaPath ?? '';
      final bytes = mediaPath.isNotEmpty
          ? await _cacheService.database.readOfflineMedia(mediaPath)
          : null;
      if (bytes == null || bytes.isEmpty) {
        return const SyncOpAttemptResult.permanentFailure(
          'Captured evidence photograph could not be read from local storage.',
        );
      }
      final p = op.payload;
      final queuedLat = (p['latitude'] as num?)?.toDouble();
      final queuedLng = (p['longitude'] as num?)?.toDouble();
      final hasQueuedCoords = _hasValidCoordinates(queuedLat, queuedLng);
      final queuedGeoVerified =
          p['isGeoVerified'] == true && hasQueuedCoords;
      final queuedAllowWithoutGeo = p['allowWithoutGeoVerification'] == true ||
          !queuedGeoVerified;
      final evidence = CapturedEvidencePhoto(
        bytes: bytes,
        fileName: (p['fileName'] ?? 'incident_photo.jpg').toString(),
        mimeType: (p['mimeType'] ?? 'image/jpeg').toString(),
        capturedAtUtc: DateTime.tryParse(
              (p['capturedAtUtc'] ?? '').toString(),
            ) ??
            op.createdAt.toUtc(),
        isGeoVerified: queuedGeoVerified,
        latitude: hasQueuedCoords ? queuedLat : null,
        longitude: hasQueuedCoords ? queuedLng : null,
        accuracyMeters: queuedGeoVerified
            ? (p['accuracyMeters'] as num?)?.toDouble()
            : null,
      );

      IncidentReport created;
      var uploadedPhotoPath = '';
      if (repo is SupabaseIncidentRepository) {
        final uploadRes = await repo.uploadEvidenceForBackend(
          userId: op.userId,
          evidencePhoto: evidence,
          clientRequestId: op.requestId,
        );
        uploadedPhotoPath = uploadRes.photoPath;
        final photoUrl = uploadRes.photoUrl;
        final bearerToken = uploadRes.accessToken;

        try {
          Map<String, dynamic>? apiRes;
          try {
            apiRes = await _apiService.submitIncidentReport(
              {
                'user_id': op.userId,
                'submitted_by': (p['submittedBy'] ?? 'Citizen').toString(),
                'category': (p['category'] ?? 'Waterlogging').toString(),
                'title': (p['title'] ?? '').toString(),
                'description': (p['description'] ?? '').toString(),
                'severity': (p['severity'] ?? 'Moderate').toString(),
                'taluka': (p['taluka'] ?? 'Chiplun').toString(),
                'talukaId': (p['taluka'] ?? 'Chiplun').toString().toLowerCase(),
                'location': (p['location'] ?? '').toString(),
                'supporting_info': (p['supportingInfo'] ?? '').toString(),
                'lat': evidence.latitude,
                'long': evidence.longitude,
                'location_accuracy_meters': evidence.accuracyMeters,
                'is_geo_verified': evidence.isGeoVerified,
                'photo_path': uploadedPhotoPath,
                'photo_url': photoUrl,
                'photo_captured_at': evidence.capturedAtUtc.toUtc().toIso8601String(),
                'client_request_id': op.requestId,
              },
              bearerToken: bearerToken,
              clientRequestId: op.requestId,
            );
          } catch (_) {
            apiRes = null;
          }

          final supabaseSync = apiRes?['supabase_sync'];
          final persistedToSupabase =
              supabaseSync is Map && supabaseSync['persisted'] == true;
          final rawInc = apiRes?['incident'];

          if (apiRes != null && persistedToSupabase && rawInc is Map<String, dynamic>) {
            created = IncidentReport.fromSupabase(rawInc, photoSignedUrl: photoUrl);
          } else {
            created = await repo.submitIncidentWithRisk(
              userId: op.userId,
              submittedBy: (p['submittedBy'] ?? 'Citizen').toString(),
              category: (p['category'] ?? 'Waterlogging').toString(),
              title: (p['title'] ?? '').toString(),
              description: (p['description'] ?? '').toString(),
              severity: (p['severity'] ?? 'Moderate').toString(),
              taluka: (p['taluka'] ?? 'Chiplun').toString(),
              location: (p['location'] ?? '').toString(),
              supportingInfo: (p['supportingInfo'] ?? '').toString(),
              evidencePhoto: evidence,
              clientRequestId: op.requestId,
              threatToSafety: p['threatToSafety'] == true,
              immediatePublicAwareness: p['immediatePublicAwareness'] == true,
              allowWithoutGeoVerification: queuedAllowWithoutGeo,
              existingPhotoPath: uploadedPhotoPath,
              existingPhotoUrl: photoUrl,
            );
          }
          uploadedPhotoPath = '';
        } catch (_) {
          if (uploadedPhotoPath.isNotEmpty) {
            await repo.removeUploadedEvidence(uploadedPhotoPath);
          }
          rethrow;
        }
      } else if (repo is RiskWorkflowIncidentRepository) {
        created = await (repo as RiskWorkflowIncidentRepository).submitIncidentWithRisk(
          userId: op.userId,
          submittedBy: (p['submittedBy'] ?? 'Citizen').toString(),
          category: (p['category'] ?? 'Waterlogging').toString(),
          title: (p['title'] ?? '').toString(),
          description: (p['description'] ?? '').toString(),
          severity: (p['severity'] ?? 'Moderate').toString(),
          taluka: (p['taluka'] ?? 'Chiplun').toString(),
          location: (p['location'] ?? '').toString(),
          supportingInfo: (p['supportingInfo'] ?? '').toString(),
          evidencePhoto: evidence,
          clientRequestId: op.requestId,
          threatToSafety: p['threatToSafety'] == true,
          immediatePublicAwareness: p['immediatePublicAwareness'] == true,
        );
      } else {
        created = await repo.submitIncident(
          userId: op.userId,
          submittedBy: (p['submittedBy'] ?? 'Citizen').toString(),
          category: (p['category'] ?? 'Waterlogging').toString(),
          title: (p['title'] ?? '').toString(),
          description: (p['description'] ?? '').toString(),
          severity: (p['severity'] ?? 'Moderate').toString(),
          taluka: (p['taluka'] ?? 'Chiplun').toString(),
          location: (p['location'] ?? '').toString(),
          supportingInfo: (p['supportingInfo'] ?? '').toString(),
          evidencePhoto: evidence,
          clientRequestId: op.requestId,
        );
      }

      if (!_incidents.any((i) => i.id == created.id)) {
        _incidents = [created, ..._incidents];
      }
      if (created.isPublicMapVisible) {
        _mergePublicIncidentsFromList([created]);
        unawaited(loadPublicMapIncidents(force: true));
      }
      _incidentsState = DataLoadState.loaded;
      _incidentsSyncedAt = DateTime.now();
      _isIncidentsCached = false;
      await _cacheService.saveIncidents(op.userId, _incidents);
      _recordGlobalSync();
      return SyncOpAttemptResult.success(remoteId: created.displayReference);
    } catch (err) {
      if (_isTransientNetworkError(err)) {
        return SyncOpAttemptResult.transientFailure(err.toString());
      }
      return SyncOpAttemptResult.permanentFailure(err.toString());
    }
  }

  Future<SyncOpAttemptResult> _executeQueuedLostFound(
    QueuedSyncOperation op,
  ) async {
    final repo = _lostFoundRepo;
    if (repo == null) {
      return const SyncOpAttemptResult.transientFailure(
        'Lost & Found repository unavailable.',
      );
    }
    try {
      Uint8List? imageBytes;
      final mediaPath = op.localMediaPath ?? '';
      if (mediaPath.isNotEmpty) {
        imageBytes = await _cacheService.database.readOfflineMedia(mediaPath);
      }
      final p = op.payload;
      final type = (p['type'] ?? 'LOST').toString().toUpperCase() == 'FOUND'
          ? LostFoundType.found
          : LostFoundType.lost;
      final created = await repo.createReport(
        userId: op.userId,
        type: type,
        title: (p['title'] ?? '').toString(),
        category: (p['category'] ?? 'Other').toString(),
        location: (p['location'] ?? '').toString(),
        incidentDate: (p['incidentDate'] ?? '').toString(),
        description: (p['description'] ?? '').toString(),
        contactName: (p['contactName'] ?? '').toString(),
        contactPhone: (p['contactPhone'] ?? '').toString(),
        contactPreference: (p['contactPreference'] ?? 'Phone Call').toString(),
        taluka: (p['taluka'] ?? 'Chiplun').toString(),
        imageBytes: imageBytes,
        imageFileName: p['imageFileName']?.toString(),
        imageMimeType: p['imageMimeType']?.toString(),
        clientRequestId: op.requestId,
      );

      if (!_lostFoundEntries.any((e) => e.id == created.id)) {
        _lostFoundEntries = [created, ..._lostFoundEntries];
      }
      _lostFoundState = DataLoadState.loaded;
      _lostFoundSyncedAt = DateTime.now();
      _isLostFoundCached = false;
      await _cacheService.saveLostFound(_lostFoundEntries);
      _recordGlobalSync();
      return SyncOpAttemptResult.success(remoteId: created.id);
    } catch (err) {
      if (_isTransientNetworkError(err)) {
        return SyncOpAttemptResult.transientFailure(err.toString());
      }
      return SyncOpAttemptResult.permanentFailure(err.toString());
    }
  }

  bool _isNetworkExceptionOnly(Object err) {
    if (err is SahaayApiException) {
      return err.isNetworkError;
    }
    return _isTransientNetworkError(err);
  }

  bool _isTransientNetworkError(Object err) {
    if (err is SahaayApiException) {
      return err.isNetworkError || (err.statusCode ?? 0) >= 500;
    }
    if (err is TimeoutException ||
        err is SocketException ||
        err is http.ClientException) {
      return true;
    }
    final msg = err.toString().toLowerCase();
    return msg.contains('socket') ||
        msg.contains('timeout') ||
        msg.contains('timed out') ||
        msg.contains('failed host lookup') ||
        msg.contains('connection');
  }

  void setTabIndex(int index) {
    if (_currentTabIndex == index) return;
    _currentTabIndex = index;
    notifyListeners();
    if (index == 1) {
      if (shouldRefreshMapOverview) {
        loadMapOverview();
      }
      loadPublicMapIncidents();
    }
    if (index == 2 && _incidentsState == DataLoadState.idle) {
      loadIncidents();
    }
    if (index == 3 && _sheltersState == DataLoadState.idle) {
      loadShelters();
    }
  }

  void toggleSmsAlerts(bool value) {
    _smsAlertsEnabled = value;
    notifyListeners();
  }

  void toggleLocationPreview(bool value) {
    _locationSharingPreviewEnabled = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelAllModuleRetries();
    _clearSubscriptions();
    _connectivity.removeOnReconnectListener(_handleBackendReconnected);
    _connectivity.removeListener(_onConnectivityOrSyncChanged);
    _syncEngine.removeListener(_onConnectivityOrSyncChanged);
    _syncEngine.dispose();
    _connectivity.dispose();
    super.dispose();
  }
}
