import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/offline/offline_database_service.dart';
import '../features/authentication/data/models/citizen_user_model.dart';
import '../models/alert_model.dart';
import '../models/citizen_notification_model.dart';
import '../models/flood_risk_model.dart';
import '../models/incident_report_model.dart';
import '../models/lost_found_model.dart';
import '../models/safe_zone_model.dart';
import '../models/weather_model.dart';
import 'sahaay_api_service.dart';

/// Cached list result paired with the exact synchronization timestamp.
class CachedCollection<T> {
  const CachedCollection({
    required this.items,
    required this.syncedAt,
  });

  final List<T> items;
  final DateTime syncedAt;
}

/// Non-sensitive local offline-first cache backed by SQLite ([OfflineDatabaseService])
/// and lightweight SharedPreferences settings.
///
/// Auth tokens and credentials are NEVER stored here; those remain exclusively
/// in hardware-backed [SecureStorageService].
class DashboardCacheService {
  DashboardCacheService({OfflineDatabaseService? database})
      : _db = database ?? OfflineDatabaseService();

  final OfflineDatabaseService _db;

  OfflineDatabaseService get database => _db;

  static const String _selectedTalukaKey = 'sahaay_selected_taluka';
  static const String _locationLabelKey = 'sahaay_location_label';
  static const String _lastLatKey = 'sahaay_last_lat';
  static const String _lastLongKey = 'sahaay_last_long';
  static const String _customApiUrlKey = 'sahaay_custom_api_url';
  static const String _lastGlobalSyncKey = 'sahaay_last_global_sync_ms';

  String _weatherKey(String taluka) =>
      'weather_${taluka.trim().toLowerCase()}';
  String _floodKey(String taluka) =>
      'flood_${taluka.trim().toLowerCase()}';
  String _alertsKey(String taluka) =>
      'alerts_${taluka.trim().toLowerCase()}';
  static const String _safeZonesKey = 'safe_zones_all';
  static const String _lostFoundKey = 'lost_found_all';
  static const String _mapOverviewKey = 'map_overview_all';
  static const String _publicMapIncidentsKey = 'public_map_incidents_all';
  String _incidentsKey(String userId) => 'incidents_${userId.trim()}';
  String _notificationsKey(String userId) => 'notifications_${userId.trim()}';
  String _profileKey(String userId) => 'profile_${userId.trim()}';

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCustomApiUrl(String? url) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) return;
      final cleaned = (url ?? '').trim();
      if (cleaned.isEmpty) {
        await prefs.remove(_customApiUrlKey);
      } else {
        await prefs.setString(_customApiUrlKey, cleaned);
      }
    } catch (_) {}
  }

  Future<String?> loadCustomApiUrl() async {
    try {
      final prefs = await _prefs();
      return prefs?.getString(_customApiUrlKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastGlobalSync(DateTime timestamp) async {
    try {
      final prefs = await _prefs();
      await prefs?.setInt(_lastGlobalSyncKey, timestamp.millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<DateTime?> loadLastGlobalSync() async {
    try {
      final prefs = await _prefs();
      final ms = prefs?.getInt(_lastGlobalSyncKey);
      if (ms == null || ms <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSelectedLocation({
    required String taluka,
    String? locationLabel,
    double? lat,
    double? long,
  }) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) return;
      await prefs.setString(_selectedTalukaKey, taluka);
      if (locationLabel != null && locationLabel.isNotEmpty) {
        await prefs.setString(_locationLabelKey, locationLabel);
      }
      if (lat != null && long != null) {
        await prefs.setDouble(_lastLatKey, lat);
        await prefs.setDouble(_lastLongKey, long);
      }
    } catch (_) {}
  }

  Future<({String? taluka, String? locationLabel, double? lat, double? long})>
      loadSelectedLocation() async {
    try {
      final prefs = await _prefs();
      return (
        taluka: prefs?.getString(_selectedTalukaKey),
        locationLabel: prefs?.getString(_locationLabelKey),
        lat: prefs?.getDouble(_lastLatKey),
        long: prefs?.getDouble(_lastLongKey),
      );
    } catch (_) {
      return (taluka: null, locationLabel: null, lat: null, long: null);
    }
  }

  Future<void> saveWeather(String taluka, TalukaWeather weather) async {
    try {
      await _db.putCache(
        key: _weatherKey(taluka),
        category: 'weather',
        payloadJson: jsonEncode(weather.toJson()),
        ttl: const Duration(hours: 24),
      );
    } catch (_) {}
  }

  Future<TalukaWeather?> loadWeather(String taluka) async {
    try {
      final record = await _db.getCache(
        key: _weatherKey(taluka),
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! Map<String, dynamic>) return null;
      final fetchedAt = DateTime.tryParse(
            (decoded['fetched_at'] ?? '').toString(),
          ) ??
          record.syncedAt;
      return TalukaWeather.fromJson(
        decoded,
        fetchedAt: fetchedAt,
        isCached: true,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveFloodRisk(String taluka, CombinedFloodRisk risk) async {
    try {
      await _db.putCache(
        key: _floodKey(taluka),
        category: 'flood_risk',
        payloadJson: jsonEncode(risk.toJson()),
        ttl: const Duration(hours: 24),
      );
    } catch (_) {}
  }

  Future<CombinedFloodRisk?> loadFloodRisk(String taluka) async {
    try {
      final record = await _db.getCache(
        key: _floodKey(taluka),
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! Map<String, dynamic>) return null;
      return CombinedFloodRisk.fromJson(decoded, isCached: true);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveAlerts({
    required String taluka,
    required List<DisasterAlert> matchingAlerts,
    required List<DisasterAlert> districtAlerts,
  }) async {
    try {
      await _db.putCache(
        key: _alertsKey(taluka),
        category: 'alerts',
        payloadJson: jsonEncode({
          'matching': matchingAlerts.map((a) => a.toJson()).toList(),
          'district': districtAlerts.map((a) => a.toJson()).toList(),
        }),
        ttl: const Duration(hours: 12),
      );
    } catch (_) {}
  }

  Future<
      ({
        List<DisasterAlert> matching,
        List<DisasterAlert> district,
        DateTime syncedAt,
      })?> loadAlerts(String taluka) async {
    try {
      final record = await _db.getCache(
        key: _alertsKey(taluka),
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! Map<String, dynamic>) return null;
      final rawMatching =
          (decoded['matching'] as List<dynamic>?) ?? const [];
      final rawDistrict =
          (decoded['district'] as List<dynamic>?) ?? const [];
      return (
        matching: rawMatching
            .whereType<Map<String, dynamic>>()
            .map((j) => DisasterAlert.fromJson(j, isCached: true))
            .toList(),
        district: rawDistrict
            .whereType<Map<String, dynamic>>()
            .map((j) => DisasterAlert.fromJson(j, isCached: true))
            .toList(),
        syncedAt: record.syncedAt,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSafeZones(List<SafeZone> zones) async {
    try {
      await _db.putCache(
        key: _safeZonesKey,
        category: 'shelters',
        payloadJson: jsonEncode(zones.map((z) => z.toJson()).toList()),
        ttl: const Duration(days: 7),
      );
    } catch (_) {}
  }

  Future<CachedCollection<SafeZone>?> loadSafeZones() async {
    try {
      final record = await _db.getCache(
        key: _safeZonesKey,
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! List<dynamic>) return null;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(SafeZone.fromSupabase)
          .toList();
      return CachedCollection(items: list, syncedAt: record.syncedAt);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveIncidents(String userId, List<IncidentReport> items) async {
    if (userId.trim().isEmpty) return;
    try {
      await _db.putCache(
        key: _incidentsKey(userId),
        userScope: userId.trim(),
        category: 'incidents',
        payloadJson: jsonEncode(items.map((i) => i.toJson()).toList()),
        ttl: const Duration(days: 7),
      );
    } catch (_) {}
  }

  Future<CachedCollection<IncidentReport>?> loadIncidents(String userId) async {
    if (userId.trim().isEmpty) return null;
    try {
      final record = await _db.getCache(
        key: _incidentsKey(userId),
        userScope: userId.trim(),
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! List<dynamic>) return null;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(IncidentReport.fromSupabase)
          .toList();
      return CachedCollection(items: list, syncedAt: record.syncedAt);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLostFound(List<LostFoundEntry> items) async {
    try {
      await _db.putCache(
        key: _lostFoundKey,
        category: 'lost_found',
        payloadJson: jsonEncode(items.map((e) => e.toJson()).toList()),
        ttl: const Duration(hours: 24),
      );
    } catch (_) {}
  }

  Future<CachedCollection<LostFoundEntry>?> loadLostFound() async {
    try {
      final record = await _db.getCache(
        key: _lostFoundKey,
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! List<dynamic>) return null;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(LostFoundEntry.fromSupabase)
          .toList();
      return CachedCollection(items: list, syncedAt: record.syncedAt);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveMapOverview(Map<String, TalukaOverview> overviews) async {
    if (overviews.isEmpty) return;
    try {
      final serialized = <String, dynamic>{};
      for (final entry in overviews.entries) {
        serialized[entry.key] = {
          'weather': entry.value.weather.toJson(),
          'risk': entry.value.risk.toJson(),
        };
      }
      await _db.putCache(
        key: _mapOverviewKey,
        category: 'map_overview',
        payloadJson: jsonEncode(serialized),
        ttl: const Duration(hours: 12),
      );
    } catch (_) {}
  }

  Future<({Map<String, TalukaOverview> overviews, DateTime syncedAt})?>
      loadMapOverview() async {
    try {
      final record = await _db.getCache(
        key: _mapOverviewKey,
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! Map<String, dynamic>) return null;
      final out = <String, TalukaOverview>{};
      for (final entry in decoded.entries) {
        final v = entry.value;
        if (v is! Map<String, dynamic>) continue;
        final w = v['weather'];
        final r = v['risk'];
        if (w is Map<String, dynamic> && r is Map<String, dynamic>) {
          out[entry.key] = TalukaOverview(
            taluka: entry.key,
            weather: TalukaWeather.fromJson(
              w,
              fetchedAt: record.syncedAt,
              isCached: true,
            ),
            risk: MlFloodPrediction.fromJson(r),
          );
        }
      }
      if (out.isEmpty) return null;
      return (overviews: out, syncedAt: record.syncedAt);
    } catch (_) {
      return null;
    }
  }

  Future<void> savePublicMapIncidents(List<IncidentReport> items) async {
    try {
      await _db.putCache(
        key: _publicMapIncidentsKey,
        category: 'public_map_incidents',
        payloadJson: jsonEncode(items.map((i) => i.toJson()).toList()),
        ttl: const Duration(days: 7),
      );
    } catch (_) {}
  }

  Future<CachedCollection<IncidentReport>?> loadPublicMapIncidents() async {
    try {
      final record = await _db.getCache(
        key: _publicMapIncidentsKey,
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! List<dynamic>) return null;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(IncidentReport.fromSupabase)
          .toList();
      return CachedCollection(items: list, syncedAt: record.syncedAt);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCitizenNotifications(
    String userId,
    List<CitizenNotification> items,
  ) async {
    if (userId.trim().isEmpty) return;
    try {
      await _db.putCache(
        key: _notificationsKey(userId),
        userScope: userId.trim(),
        category: 'citizen_notifications',
        payloadJson: jsonEncode(items.map((n) => n.toJson()).toList()),
        ttl: const Duration(days: 14),
      );
    } catch (_) {}
  }

  Future<CachedCollection<CitizenNotification>?> loadCitizenNotifications(
    String userId,
  ) async {
    if (userId.trim().isEmpty) return null;
    try {
      final record = await _db.getCache(
        key: _notificationsKey(userId),
        userScope: userId.trim(),
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! List<dynamic>) return null;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map((j) => CitizenNotification.fromJson(j, isCached: true))
          .toList();
      return CachedCollection(items: list, syncedAt: record.syncedAt);
    } catch (_) {
      return null;
    }
  }

  /// Caches non-sensitive citizen display profile scoped to [user.id].
  Future<void> saveProfile(CitizenUser user) async {
    if (user.id.trim().isEmpty) return;
    try {
      await _db.putCache(
        key: _profileKey(user.id),
        userScope: user.id.trim(),
        category: 'profile',
        payloadJson: jsonEncode(user.toJson()),
        ttl: const Duration(days: 30),
      );
    } catch (_) {}
  }

  Future<CitizenUser?> loadProfile(String userId) async {
    if (userId.trim().isEmpty) return null;
    try {
      final record = await _db.getCache(
        key: _profileKey(userId),
        userScope: userId.trim(),
        allowExpired: true,
      );
      if (record == null) return null;
      final decoded = jsonDecode(record.payloadJson);
      if (decoded is! Map<String, dynamic>) return null;
      return CitizenUser.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  /// Purges all private user-scoped cached records, pending sync operations,
  /// and offline media files on logout.
  Future<void> clearUserCache(String userId) async {
    if (userId.trim().isEmpty) return;
    try {
      await _db.clearUserScope(userId.trim());
    } catch (_) {}
  }

  Future<void> pruneExpired() => _db.pruneExpired();
}
