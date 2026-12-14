import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/flood_risk_model.dart';
import '../models/weather_model.dart';

/// Non-sensitive local cache for weather, flood risk, and last selected location.
///
/// Auth tokens and credentials are NEVER stored here; those remain in
/// hardware-backed [SecureStorageService].
class DashboardCacheService {
  static const String _selectedTalukaKey = 'sahaay_selected_taluka';
  static const String _locationLabelKey = 'sahaay_location_label';
  static const String _lastLatKey = 'sahaay_last_lat';
  static const String _lastLongKey = 'sahaay_last_long';
  static const String _customApiUrlKey = 'sahaay_custom_api_url';

  String _weatherKey(String taluka) =>
      'sahaay_weather_${taluka.trim().toLowerCase()}';
  String _floodKey(String taluka) =>
      'sahaay_flood_${taluka.trim().toLowerCase()}';

  Future<void> saveCustomApiUrl(String? url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_customApiUrlKey);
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
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_selectedTalukaKey, taluka);
      if (locationLabel != null && locationLabel.isNotEmpty) {
        await prefs.setString(_locationLabelKey, locationLabel);
      }
      if (lat != null && long != null) {
        await prefs.setDouble(_lastLatKey, lat);
        await prefs.setDouble(_lastLongKey, long);
      }
    } catch (_) {
      // Cache persistence is best-effort and non-fatal.
    }
  }

  Future<({String? taluka, String? locationLabel, double? lat, double? long})>
      loadSelectedLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (
        taluka: prefs.getString(_selectedTalukaKey),
        locationLabel: prefs.getString(_locationLabelKey),
        lat: prefs.getDouble(_lastLatKey),
        long: prefs.getDouble(_lastLongKey),
      );
    } catch (_) {
      return (taluka: null, locationLabel: null, lat: null, long: null);
    }
  }

  Future<void> saveWeather(String taluka, TalukaWeather weather) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_weatherKey(taluka), jsonEncode(weather.toJson()));
    } catch (_) {}
  }

  Future<TalukaWeather?> loadWeather(String taluka) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_weatherKey(taluka));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final fetchedAt = DateTime.tryParse(
        (decoded['fetched_at'] ?? '').toString(),
      );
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
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_floodKey(taluka), jsonEncode(risk.toJson()));
    } catch (_) {}
  }

  Future<CombinedFloodRisk?> loadFloodRisk(String taluka) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_floodKey(taluka));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return CombinedFloodRisk.fromJson(decoded, isCached: true);
    } catch (_) {
      return null;
    }
  }
}
