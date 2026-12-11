import 'package:flutter/foundation.dart';

import '../core/utils/geo_utils.dart';
import '../features/authentication/data/models/citizen_user_model.dart';
import '../models/alert_model.dart';
import '../models/citizen_profile_model.dart';
import '../models/flood_risk_model.dart';
import '../models/incident_report_model.dart';
import '../models/lost_found_model.dart';
import '../models/safe_zone_model.dart';
import '../models/safety_tip_model.dart';
import '../models/weather_model.dart';
import '../services/citizen_data_service.dart';
import '../services/dashboard_cache_service.dart';
import '../services/location_service.dart';
import '../services/sahaay_api_service.dart';
import '../services/safety_tips_service.dart';

enum DataLoadState { idle, loading, loaded, error }

/// Holds Citizen App feature state, GPS/location resolution, independent
/// weather/flood/alert feeds, and authenticated user profile sync.
class CitizenAppProvider extends ChangeNotifier {
  CitizenAppProvider({
    CitizenDataService? dataService,
    SahaayApiService? apiService,
    LocationService? locationService,
    DashboardCacheService? cacheService,
    SafetyTipsService? safetyTipsService,
    bool initialLoggedIn = false,
    this.enableAutoInit = true,
  })  : _dataService = dataService ?? CitizenDataService(),
        _apiService = apiService ?? SahaayApiService(),
        _locationService = locationService ?? const GeolocatorLocationService(),
        _cacheService = cacheService ?? DashboardCacheService(),
        _safetyTipsService = safetyTipsService ?? const SafetyTipsService(),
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
    _safeZones = _dataService.getSampleSafeZones();
    _incidents = List<IncidentReport>.from(
      _dataService.getSampleIncidentReports(),
    );
    _lostFoundEntries = List<LostFoundEntry>.from(
      _dataService.getSampleLostFoundEntries(),
    );
    _selectedTaluka = _profile.taluka;
  }

  final CitizenDataService _dataService;
  final SahaayApiService _apiService;
  final LocationService _locationService;
  final DashboardCacheService _cacheService;
  final SafetyTipsService _safetyTipsService;
  final bool enableAutoInit;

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

  // Dashboard initialization & single-flight guards
  bool _dashboardInitialized = false;
  bool _hasAttemptedLocation = false;
  String? _activeLoadTaluka;
  Future<void>? _inFlightWeather;
  Future<void>? _inFlightFlood;
  Future<void>? _inFlightAlerts;
  Future<void>? _inFlightMapOverview;

  // Location state
  LocationStateStatus _locationStatus = LocationStateStatus.initial;
  String? _locationLabel;
  double? _currentLat;
  double? _currentLong;
  String? _locationErrorMessage;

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

  // Safety tips selection
  SafetyDisasterCategory _selectedSafetyCategory = SafetyDisasterCategory.flood;

  // Getters
  int get currentTabIndex => _currentTabIndex;
  bool get isLoggedIn => _isLoggedIn;
  String get selectedTaluka => _selectedTaluka;
  CitizenProfile get profile => _profile;
  List<DisasterAlert> get alerts => List.unmodifiable(_alerts);
  List<DisasterAlert> get districtAlerts => List.unmodifiable(_districtAlerts);
  List<SafeZone> get safeZones => List.unmodifiable(_safeZones);
  List<IncidentReport> get incidents => List.unmodifiable(_incidents);
  List<LostFoundEntry> get lostFoundEntries =>
      List.unmodifiable(_lostFoundEntries);
  bool get smsAlertsEnabled => _smsAlertsEnabled;
  bool get locationSharingPreviewEnabled => _locationSharingPreviewEnabled;

  LocationStateStatus get locationStatus => _locationStatus;
  String? get locationLabel => _locationLabel;
  double? get currentLat => _currentLat;
  double? get currentLong => _currentLong;
  String? get locationErrorMessage => _locationErrorMessage;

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

  /// Syncs authenticated [CitizenUser] from [AuthProvider] into Citizen App state.
  void syncAuthenticatedUser(CitizenUser? user) {
    if (user == null) {
      if (_isLoggedIn || _syncedUserId != null) {
        _isLoggedIn = false;
        _syncedUserId = null;
        _currentTabIndex = 0;
        _dashboardInitialized = false;
        _hasAttemptedLocation = false;
        _alerts = const [];
        _districtAlerts = const [];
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
    final changed = !_isLoggedIn ||
        _syncedUserId != user.id ||
        _profile.fullName != nextProfile.fullName ||
        _profile.email != nextProfile.email ||
        _profile.phone != nextProfile.phone ||
        _profile.role != nextProfile.role;

    if (!changed) return;

    _isLoggedIn = true;
    _syncedUserId = user.id;
    _profile = nextProfile;
    _selectedTaluka = nextProfile.taluka;
    notifyListeners();
  }

  /// One-time initialization of location and live dashboard data.
  /// Safe to invoke from `initState` / post-frame callback without duplicate calls.
  Future<void> initializeDashboard() async {
    if (!enableAutoInit || _dashboardInitialized) return;
    _dashboardInitialized = true;

    final saved = await _cacheService.loadSelectedLocation();
    if (saved.taluka != null && saved.taluka!.isNotEmpty) {
      _selectedTaluka = saved.taluka!;
      _profile = _profile.copyWith(taluka: _selectedTaluka);
    }
    if (saved.locationLabel != null && saved.locationLabel!.isNotEmpty) {
      _locationLabel = saved.locationLabel;
    }

    await _hydrateCachedData(_selectedTaluka);

    // Load telemetry, alerts, shelters, and location concurrently without blocking UI.
    await Future.wait([
      refreshLocation(requestPermissionIfNeeded: true, onlyIfFirstTime: true),
      loadDashboardFeedsForTaluka(_selectedTaluka),
      loadShelters(),
    ]);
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

  /// Resolves GPS coordinates once permission is granted and reverse-geocodes
  /// via SAHAAY backend (`/reverse-geocode`).
  Future<void> refreshLocation({
    bool requestPermissionIfNeeded = true,
    bool onlyIfFirstTime = false,
  }) async {
    if (onlyIfFirstTime && _hasAttemptedLocation) return;
    _hasAttemptedLocation = true;

    _locationStatus = LocationStateStatus.loading;
    _locationErrorMessage = null;
    notifyListeners();

    final result = await _locationService.resolveCurrentPosition(
      requestPermissionIfNeeded: requestPermissionIfNeeded,
    );

    _locationStatus = result.status;
    _locationErrorMessage = result.errorMessage;

    if (!result.hasCoordinates) {
      notifyListeners();
      return;
    }

    _currentLat = result.latitude;
    _currentLong = result.longitude;

    final resolved = await _apiService.reverseGeocode(
      result.latitude!,
      result.longitude!,
    );

    _locationLabel = resolved.displayLabel;
    final previousTaluka = _selectedTaluka;
    _selectedTaluka = resolved.resolvedTaluka;
    _profile = _profile.copyWith(taluka: _selectedTaluka);

    await _cacheService.saveSelectedLocation(
      taluka: _selectedTaluka,
      locationLabel: _locationLabel,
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
      loadShelters(),
    ]);
  }

  Future<void> loadWeather(String taluka, {bool force = false}) async {
    if (!force && _inFlightWeather != null && _activeLoadTaluka == taluka) {
      return _inFlightWeather!;
    }
    _activeLoadTaluka = taluka;

    final future = () async {
      if (_weather == null || _weather!.taluka.toLowerCase() != taluka.toLowerCase()) {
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

      await Future.wait<void>([
        () async {
          try {
            river = await _apiService.fetchRiverTelemetry(
              taluka,
              lat: coord.lat,
              lon: coord.long,
            );
          } catch (err) {
            lastError = err.toString();
          }
        }(),
        () async {
          try {
            ml = await _apiService.predictRisk(taluka);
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

  Future<void> loadShelters() async {
    try {
      final liveShelters = await _apiService.fetchShelters();
      if (liveShelters.isNotEmpty) {
        _safeZones = liveShelters;
        notifyListeners();
      }
    } catch (_) {
      // Keep existing shelter directory when backend is offline.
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

  void setTabIndex(int index) {
    if (_currentTabIndex == index) return;
    _currentTabIndex = index;
    notifyListeners();
    if (index == 1 && _mapOverviewState == DataLoadState.idle) {
      loadMapOverview();
    }
  }

  void addTemplateIncident(IncidentReport report) {
    _incidents.insert(0, report);
    notifyListeners();
  }

  void addTemplateLostFound(LostFoundEntry entry) {
    _lostFoundEntries.insert(0, entry);
    notifyListeners();
  }

  void toggleSmsAlerts(bool value) {
    _smsAlertsEnabled = value;
    notifyListeners();
  }

  void toggleLocationPreview(bool value) {
    _locationSharingPreviewEnabled = value;
    notifyListeners();
  }
}
