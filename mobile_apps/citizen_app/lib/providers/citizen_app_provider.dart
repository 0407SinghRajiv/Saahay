import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/camera/camera_capture_service.dart';
import '../core/constants/app_constants.dart';
import '../core/utils/geo_utils.dart';
import '../features/authentication/data/models/citizen_user_model.dart';
import '../features/incidents/data/repositories/incident_repository.dart';
import '../features/lost_found/data/repositories/lost_found_repository.dart';
import '../features/safe_zones/data/safe_zone_repository.dart';
import '../models/alert_model.dart';
import '../models/citizen_profile_model.dart';
import '../models/flood_risk_model.dart';
import '../models/incident_report_model.dart';
import '../models/lost_found_model.dart';
import '../models/safe_zone_model.dart';
import '../models/safety_tip_model.dart';
import '../models/weather_model.dart';
import '../services/dashboard_cache_service.dart';
import '../services/location_service.dart';
import '../services/sahaay_api_service.dart';
import '../services/safety_tips_service.dart';

enum DataLoadState { idle, loading, loaded, error }

/// Holds Citizen App feature state, GPS/location resolution, independent
/// weather/flood/alert feeds, Supabase shelters/incidents/lost&found sync,
/// and authenticated user profile state.
class CitizenAppProvider extends ChangeNotifier {
  CitizenAppProvider({
    SahaayApiService? apiService,
    LocationService? locationService,
    DashboardCacheService? cacheService,
    SafetyTipsService? safetyTipsService,
    SafeZoneRepository? safeZoneRepository,
    IncidentRepository? incidentRepository,
    LostFoundRepository? lostFoundRepository,
    CameraCaptureService? cameraService,
    bool initialLoggedIn = false,
    this.enableAutoInit = true,
  })  : _apiService = apiService ?? SahaayApiService(),
        _locationService = locationService ?? const GeolocatorLocationService(),
        _cacheService = cacheService ?? DashboardCacheService(),
        _safetyTipsService = safetyTipsService ?? const SafetyTipsService(),
        _customSafeZoneRepository = safeZoneRepository,
        _customIncidentRepository = incidentRepository,
        _customLostFoundRepository = lostFoundRepository,
        _customCameraService = cameraService,
        _isLoggedIn = initialLoggedIn {
    _initDefaults();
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
  final CameraCaptureService? _customCameraService;
  final bool enableAutoInit;

  SafeZoneRepository? _lazySafeZoneRepo;
  IncidentRepository? _lazyIncidentRepo;
  LostFoundRepository? _lazyLostFoundRepo;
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
  late List<LostFoundEntry> _lostFoundEntries;

  bool _smsAlertsEnabled = true;
  bool _locationSharingPreviewEnabled = true;
  String? _syncedUserId;
  CitizenUser? _authenticatedUser;

  // Realtime cleanup callbacks
  void Function()? _safeZoneUnsub;
  void Function()? _incidentsUnsub;
  void Function()? _lostFoundUnsub;

  // Dashboard initialization & single-flight guards
  bool _dashboardInitialized = false;
  bool _hasAttemptedLocation = false;
  String? _activeLoadTaluka;
  Future<void>? _inFlightWeather;
  Future<void>? _inFlightFlood;
  Future<void>? _inFlightAlerts;
  Future<void>? _inFlightMapOverview;
  Future<void>? _inFlightShelters;
  Future<void>? _inFlightIncidents;
  Future<void>? _inFlightLostFound;

  // Location state
  LocationStateStatus _locationStatus = LocationStateStatus.initial;
  bool _isRefreshingLocation = false;
  String? _locationLabel;
  double? _currentLat;
  double? _currentLong;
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

  // Safe zones state
  DataLoadState _sheltersState = DataLoadState.idle;
  String? _sheltersError;

  // Incident reports state
  DataLoadState _incidentsState = DataLoadState.idle;
  String? _incidentsError;

  // Lost & Found state
  DataLoadState _lostFoundState = DataLoadState.idle;
  String? _lostFoundError;

  // Safety tips selection
  SafetyDisasterCategory _selectedSafetyCategory = SafetyDisasterCategory.flood;

  // Getters
  int get currentTabIndex => _currentTabIndex;
  bool get isLoggedIn => _isLoggedIn;
  String get selectedTaluka => _selectedTaluka;
  CitizenProfile get profile => _profile;
  CitizenUser? get authenticatedUser => _authenticatedUser;
  List<DisasterAlert> get alerts => List.unmodifiable(_alerts);
  List<DisasterAlert> get districtAlerts => List.unmodifiable(_districtAlerts);
  List<SafeZone> get safeZones => List.unmodifiable(_safeZones);
  List<IncidentReport> get incidents => List.unmodifiable(_incidents);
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
      _alerts.where((a) => !_seenAlertIds.contains(a.id)).length;

  DataLoadState get mapOverviewState => _mapOverviewState;
  Map<String, TalukaOverview> get talukaOverviews =>
      Map.unmodifiable(_talukaOverviews);
  String? get mapOverviewError => _mapOverviewError;

  SafetyDisasterCategory get selectedSafetyCategory => _selectedSafetyCategory;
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
    _lostFoundUnsub?.call();
    _lostFoundUnsub = null;
  }

  /// Syncs authenticated [CitizenUser] from [AuthProvider] into Citizen App state.
  void syncAuthenticatedUser(CitizenUser? user) {
    if (user == null) {
      if (_isLoggedIn || _syncedUserId != null) {
        _clearSubscriptions();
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
        _lostFoundEntries = const [];
        _sheltersState = DataLoadState.idle;
        _incidentsState = DataLoadState.idle;
        _lostFoundState = DataLoadState.idle;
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
    }
    notifyListeners();
  }

  /// One-time initialization of location and live dashboard data.
  /// Safe to invoke from `initState` / post-frame callback without duplicate calls.
  Future<void> initializeDashboard() async {
    if (!enableAutoInit || _dashboardInitialized) return;
    _dashboardInitialized = true;

    final customServerUrl = await _cacheService.loadCustomApiUrl();
    if (customServerUrl != null && customServerUrl.isNotEmpty) {
      _apiService.setBaseUrl(customServerUrl);
    }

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

    // Grab cached OS GPS coordinates in <20ms if not already present so the
    // dashboard & shelter distances render instantaneously without waiting for GPS lock.
    if (_currentLat == null || _currentLong == null) {
      final quickFix = await _locationService.getLastKnownPosition();
      if (quickFix != null && quickFix.hasCoordinates) {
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
      }
    }

    if (restoredAnyLocation) {
      notifyListeners();
    }

    await _hydrateCachedData(_selectedTaluka);

    // Load telemetry, alerts, shelters, and capture real GPS concurrently in background.
    await Future.wait([
      refreshLocation(
        requestPermissionIfNeeded: true,
        onlyIfFirstTime: true,
        silentIfKnown: restoredAnyLocation,
      ),
      loadDashboardFeedsForTaluka(_selectedTaluka),
      loadShelters(),
      loadIncidents(),
    ]);
  }

  /// Updates the SAHAAY backend server URL (helpful for physical Android testing on LAN)
  /// and retries all dashboard feeds immediately.
  Future<void> updateServerUrl(String? url) async {
    await _cacheService.saveCustomApiUrl(url);
    _apiService.setBaseUrl(url);
    notifyListeners();
    await refreshAllDashboardData();
  }

  Future<void> _hydrateCachedData(String taluka) async {
    final cachedWeather = await _cacheService.loadWeather(taluka);
    final cachedFlood = await _cacheService.loadFloodRisk(taluka);
    var updated = false;

    if (cachedWeather != null && _weather == null) {
      _weather = cachedWeather;
      _weatherState = DataLoadState.loaded;
      updated = true;
    }
    if (cachedFlood != null && _floodRisk == null) {
      _floodRisk = cachedFlood;
      _floodRiskState = DataLoadState.loaded;
      updated = true;
    }
    if (updated) notifyListeners();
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
    notifyListeners();

    final result = await _locationService.resolveCurrentPosition(
      requestPermissionIfNeeded: requestPermissionIfNeeded,
    );

    _isRefreshingLocation = false;
    _locationStatus = result.status;
    _locationErrorMessage = result.errorMessage;

    if (!result.hasCoordinates) {
      notifyListeners();
      return;
    }

    _currentLat = result.latitude;
    _currentLong = result.longitude;
    _recomputeShelterDistances();
    notifyListeners();

    final resolved = await _apiService.reverseGeocode(
      result.latitude!,
      result.longitude!,
    );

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

    notifyListeners();

    if (previousTaluka.toLowerCase() != _selectedTaluka.toLowerCase()) {
      await loadDashboardFeedsForTaluka(_selectedTaluka, force: true);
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
      _weather = null;
      _floodRisk = null;
      _alerts = const [];
      _districtAlerts = const [];
      _alertsError = null;
      await _hydrateCachedData(normalized);
      await loadDashboardFeedsForTaluka(normalized, force: true);
    }
  }

  /// Refreshes weather, flood risk, and active alerts independently.
  Future<void> loadDashboardFeedsForTaluka(
    String taluka, {
    bool force = false,
  }) async {
    await Future.wait([
      loadWeather(taluka, force: force),
      loadFloodRisk(taluka, force: force),
      loadAlerts(taluka, force: force),
    ]);
  }

  Future<void> refreshAllDashboardData() async {
    await Future.wait([
      loadDashboardFeedsForTaluka(_selectedTaluka, force: true),
      loadShelters(force: true),
      loadIncidents(force: true),
    ]);
  }

  Future<void> loadWeather(String taluka, {bool force = false}) async {
    if (!force && _inFlightWeather != null && _activeLoadTaluka == taluka) {
      return _inFlightWeather!;
    }
    _activeLoadTaluka = taluka;

    final future = () async {
      if (_weather == null ||
          _weather!.taluka.toLowerCase() != taluka.toLowerCase()) {
        _weatherState = DataLoadState.loading;
      }
      _weatherError = null;
      notifyListeners();

      try {
        final fresh = await _apiService.fetchWeather(taluka);
        _weather = fresh;
        _weatherState = DataLoadState.loaded;
        _weatherError = null;
        await _cacheService.saveWeather(taluka, fresh);
      } catch (err) {
        _weatherError = err.toString();
        if (_weather != null &&
            _weather!.taluka.toLowerCase() == taluka.toLowerCase()) {
          _weather = _weather!.copyWith(isCached: true);
          _weatherState = DataLoadState.loaded;
        } else {
          _weatherState = DataLoadState.error;
        }
      } finally {
        _inFlightWeather = null;
        notifyListeners();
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
      if (_floodRisk == null) {
        _floodRiskState = DataLoadState.loading;
      }
      _floodRiskError = null;
      notifyListeners();

      final coord = GeoUtils.findTaluka(taluka);
      RiverTelemetry? river;
      MlFloodPrediction? ml;
      String? lastError;

      void publishPartialIfAny() {
        if (river == null && ml == null) return;
        final partial = CombinedFloodRisk(
          riverTelemetry: river,
          mlPrediction: ml,
          fetchedAt: DateTime.now(),
        );
        _floodRisk = partial;
        _floodRiskState = DataLoadState.loaded;
        _floodRiskError = null;
        notifyListeners();
      }

      await Future.wait<void>([
        () async {
          try {
            river = await _apiService.fetchRiverTelemetry(
              taluka,
              lat: coord.lat,
              lon: coord.long,
            );
            publishPartialIfAny();
          } catch (err) {
            lastError = err.toString();
          }
        }(),
        () async {
          try {
            ml = await _apiService.predictRisk(taluka);
            publishPartialIfAny();
          } catch (err) {
            lastError ??= err.toString();
          }
        }(),
      ]);

      if (river != null || ml != null) {
        final combined = CombinedFloodRisk(
          riverTelemetry: river,
          mlPrediction: ml,
          fetchedAt: DateTime.now(),
        );
        _floodRisk = combined;
        _floodRiskState = DataLoadState.loaded;
        _floodRiskError = null;
        await _cacheService.saveFloodRisk(taluka, combined);
      } else {
        _floodRiskError = lastError ?? 'Flood-risk telemetry unavailable.';
        if (_floodRisk != null) {
          _floodRisk = _floodRisk!.copyWith(isCached: true);
          _floodRiskState = DataLoadState.loaded;
        } else {
          _floodRiskState = DataLoadState.error;
        }
      }

      _inFlightFlood = null;
      notifyListeners();
    }();

    _inFlightFlood = future;
    return future;
  }

  Future<void> loadAlerts(String taluka, {bool force = false}) async {
    if (!force && _inFlightAlerts != null) {
      return _inFlightAlerts!;
    }

    final future = () async {
      if (_alertsState == DataLoadState.idle) {
        _alertsState = DataLoadState.loading;
      }
      _alertsError = null;
      notifyListeners();

      try {
        final allActive = await _apiService.fetchActiveAlerts();
        final tLow = taluka.trim().toLowerCase();
        final matching = allActive.where((a) {
          final alertTaluka = a.taluka.trim().toLowerCase();
          return alertTaluka == tLow || alertTaluka == 'all';
        }).toList();
        final others = allActive.where((a) {
          final alertTaluka = a.taluka.trim().toLowerCase();
          return alertTaluka != tLow && alertTaluka != 'all';
        }).toList();

        _alerts = matching;
        _districtAlerts = others;
        _alertsState = DataLoadState.loaded;
        _alertsError = null;
      } catch (err) {
        _alerts = const [];
        _districtAlerts = const [];
        _alertsError = err.toString();
        _alertsState = DataLoadState.error;
      } finally {
        _inFlightAlerts = null;
        notifyListeners();
      }
    }();

    _inFlightAlerts = future;
    return future;
  }

  Future<void> loadMapOverview({bool force = false}) async {
    if (!force && _inFlightMapOverview != null) return _inFlightMapOverview!;

    final future = () async {
      _mapOverviewState = DataLoadState.loading;
      _mapOverviewError = null;
      notifyListeners();

      try {
        _talukaOverviews = await _apiService.fetchAllTalukas();
        _mapOverviewState = DataLoadState.loaded;
      } catch (err) {
        _mapOverviewError = err.toString();
        _mapOverviewState = DataLoadState.error;
      } finally {
        _inFlightMapOverview = null;
        notifyListeners();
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

  /// Loads actual emergency shelters from Supabase `public.safe_zones`,
  /// computes real GPS distances, and subscribes to live updates.
  Future<void> loadShelters({bool force = false}) async {
    final repo = _safeZoneRepo;
    if (repo == null) return;
    if (!force && _inFlightShelters != null) return _inFlightShelters!;

    final future = () async {
      if (_safeZones.isEmpty) {
        _sheltersState = DataLoadState.loading;
      }
      _sheltersError = null;
      notifyListeners();

      try {
        final liveShelters = await repo.fetchActiveShelters();
        _safeZones = liveShelters;
        _recomputeShelterDistances();
        _sheltersState = DataLoadState.loaded;
        _sheltersError = null;
        _safeZoneUnsub ??= repo.subscribeToUpdates(() {
          loadShelters(force: true);
        });
      } catch (err) {
        _sheltersError = 'Unable to load shelters from Supabase. Please retry.';
        if (_safeZones.isEmpty) {
          _sheltersState = DataLoadState.error;
        } else {
          _sheltersState = DataLoadState.loaded;
        }
      } finally {
        _inFlightShelters = null;
        notifyListeners();
      }
    }();

    _inFlightShelters = future;
    return future;
  }

  /// Loads the authenticated citizen's private incident history from Supabase
  /// and subscribes to authority verification/resolution updates.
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
        final rows = await repo.fetchMyIncidents(userId: userId);
        _incidents = rows;
        _incidentsState = DataLoadState.loaded;
        _incidentsError = null;
        _incidentsUnsub ??= repo.subscribeToMyIncidents(
          userId: userId,
          onChanged: () => loadIncidents(force: true),
        );
      } catch (err) {
        _incidentsError = 'Unable to load your incident history right now.';
        if (_incidents.isEmpty) {
          _incidentsState = DataLoadState.error;
        }
      } finally {
        _inFlightIncidents = null;
        notifyListeners();
      }
    }();

    _inFlightIncidents = future;
    return future;
  }

  /// Submits a validated incident report with camera-captured geo-tagged evidence.
  Future<IncidentReport> submitIncident({
    required String category,
    required String title,
    required String description,
    required String severity,
    required String taluka,
    required String location,
    required CapturedEvidencePhoto evidencePhoto,
    String supportingInfo = '',
  }) async {
    final repo = _incidentRepo;
    final userId = _syncedUserId;
    if (repo == null || userId == null || userId.isEmpty) {
      throw StateError('Please sign in to submit an incident report.');
    }

    final created = await repo.submitIncident(
      userId: userId,
      submittedBy: _profile.fullName.isNotEmpty ? _profile.fullName : 'Citizen',
      category: category,
      title: title,
      description: description,
      severity: severity,
      taluka: taluka,
      location: location,
      supportingInfo: supportingInfo,
      evidencePhoto: evidencePhoto,
    );

    _incidents = [created, ..._incidents];
    _incidentsState = DataLoadState.loaded;
    notifyListeners();
    return created;
  }

  /// Loads Lost & Found reports from Supabase `public.lost_found`.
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
        );
        _lostFoundEntries = rows;
        _lostFoundState = DataLoadState.loaded;
        _lostFoundError = null;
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
        _lostFoundError = 'Unable to load Lost & Found records right now.';
        if (_lostFoundEntries.isEmpty) {
          _lostFoundState = DataLoadState.error;
        }
      } finally {
        _inFlightLostFound = null;
        notifyListeners();
      }
    }();

    _inFlightLostFound = future;
    return future;
  }

  /// Publishes a Lost or Found report to Supabase `public.lost_found`.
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
    );

    _lostFoundEntries = [created, ..._lostFoundEntries];
    _lostFoundState = DataLoadState.loaded;
    notifyListeners();
    return created;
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
    notifyListeners();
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

  void setTabIndex(int index) {
    if (_currentTabIndex == index) return;
    _currentTabIndex = index;
    notifyListeners();
    if (index == 1 && _mapOverviewState == DataLoadState.idle) {
      loadMapOverview();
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
    _clearSubscriptions();
    super.dispose();
  }
}
