import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/config/app_config.dart';
import '../core/network/secure_http_client.dart';
import '../core/utils/geo_utils.dart';
import '../models/alert_model.dart';
import '../models/flood_risk_model.dart';
import '../models/safe_zone_model.dart';
import '../models/weather_model.dart';

/// Result from backend `/reverse-geocode` mapped to Ratnagiri District talukas.
class ReverseGeocodeResult {
  const ReverseGeocodeResult({
    required this.displayLabel,
    required this.resolvedTaluka,
    this.distanceKm,
  });

  final String displayLabel;
  final String resolvedTaluka;
  final double? distanceKm;
}

/// Summary for one taluka returned by `GET /all-talukas`.
class TalukaOverview {
  const TalukaOverview({
    required this.taluka,
    required this.weather,
    required this.risk,
  });

  final String taluka;
  final TalukaWeather weather;
  final MlFloodPrediction risk;
}

/// Exception raised when a SAHAAY backend call fails or times out.
class SahaayApiException implements Exception {
  const SahaayApiException(this.message, {this.isNetworkError = false});

  final String message;
  final bool isNetworkError;

  @override
  String toString() => message;
}

/// Gateway to the existing SAHAAY FastAPI backend services used by the website.
///
/// Endpoints consumed:
/// - `GET /weather/{taluka}`
/// - `GET /all-talukas`
/// - `POST /predict`
/// - `GET /river-telemetry/{taluka}`
/// - `GET /alerts/active`
/// - `GET /reverse-geocode`
/// - `GET /shelters`
/// - `POST /sos`
class SahaayApiService {
  SahaayApiService({
    http.Client? client,
    String? baseUrl,
  })  : _baseUrl = baseUrl ?? AppConfig.apiBaseUrl,
        _client = client ??
            SecureHttpClient(
              timeout: AppConfig.telemetryTimeout,
              allowInsecureLocalhost: AppConfig.isLocalDevBackend,
            );

  final String _baseUrl;
  final http.Client _client;

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final raw = '$_baseUrl$path';
    final parsed = Uri.parse(raw);
    if (queryParameters == null || queryParameters.isEmpty) return parsed;
    return parsed.replace(queryParameters: queryParameters);
  }

  Future<dynamic> _getJson(
    String path, {
    Map<String, String>? queryParameters,
  }) async {
    try {
      final response = await _client
          .get(
            _uri(path, queryParameters),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(AppConfig.telemetryTimeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SahaayApiException(
          'Service returned status ${response.statusCode}.',
        );
      }
      return jsonDecode(response.body);
    } on TimeoutException {
      throw const SahaayApiException(
        'Request timed out. Check connection and retry.',
        isNetworkError: true,
      );
    } on SocketException {
      throw const SahaayApiException(
        'Unable to reach SAHAAY server.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const SahaayApiException(
        'Unable to connect to SAHAAY server.',
        isNetworkError: true,
      );
    } on FormatException {
      throw const SahaayApiException('Received invalid data from server.');
    }
  }

  Future<dynamic> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _client
          .post(
            _uri(path),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(AppConfig.telemetryTimeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SahaayApiException(
          'Service returned status ${response.statusCode}.',
        );
      }
      return jsonDecode(response.body);
    } on TimeoutException {
      throw const SahaayApiException(
        'Request timed out. Check connection and retry.',
        isNetworkError: true,
      );
    } on SocketException {
      throw const SahaayApiException(
        'Unable to reach SAHAAY server.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const SahaayApiException(
        'Unable to connect to SAHAAY server.',
        isNetworkError: true,
      );
    } on FormatException {
      throw const SahaayApiException('Received invalid data from server.');
    }
  }

  /// Fetches live Open-Meteo weather payload for [taluka] from `GET /weather/{taluka}`.
  Future<TalukaWeather> fetchWeather(String taluka) async {
    final encoded = Uri.encodeComponent(taluka);
    final data = await _getJson('/weather/$encoded');
    if (data is! Map<String, dynamic>) {
      throw const SahaayApiException('Unexpected weather response format.');
    }
    return TalukaWeather.fromJson(data);
  }

  /// Fetches ML flood-risk prediction for [taluka] from `POST /predict`.
  Future<MlFloodPrediction> predictRisk(String taluka) async {
    final data = await _postJson('/predict', {'taluka': taluka});
    if (data is! Map<String, dynamic>) {
      throw const SahaayApiException('Unexpected flood prediction format.');
    }
    return MlFloodPrediction.fromJson(data);
  }

  /// Fetches ECMWF GloFAS river telemetry from `GET /river-telemetry/{taluka}`.
  Future<RiverTelemetry> fetchRiverTelemetry(
    String taluka, {
    double? lat,
    double? lon,
  }) async {
    final encoded = Uri.encodeComponent(taluka);
    final query = <String, String>{};
    if (lat != null && lon != null) {
      query['lat'] = lat.toString();
      query['lon'] = lon.toString();
    }
    final data = await _getJson(
      '/river-telemetry/$encoded',
      queryParameters: query.isEmpty ? null : query,
    );
    if (data is! Map<String, dynamic>) {
      throw const SahaayApiException('Unexpected river telemetry format.');
    }
    return RiverTelemetry.fromJson(data);
  }

  /// Fetches district-wide weather & ML flood risk across all 9 talukas via `GET /all-talukas`.
  Future<Map<String, TalukaOverview>> fetchAllTalukas() async {
    final data = await _getJson('/all-talukas');
    if (data is! Map<String, dynamic>) {
      throw const SahaayApiException('Unexpected district overview format.');
    }
    final talukasMap = (data['talukas'] as Map<String, dynamic>?) ?? const {};
    final out = <String, TalukaOverview>{};

    for (final entry in talukasMap.entries) {
      final value = entry.value;
      if (value is! Map<String, dynamic>) continue;
      final weatherRaw = value['weather'];
      final riskRaw = value['risk'];
      if (weatherRaw is Map<String, dynamic> &&
          riskRaw is Map<String, dynamic>) {
        out[entry.key] = TalukaOverview(
          taluka: entry.key,
          weather: TalukaWeather.fromJson(weatherRaw),
          risk: MlFloodPrediction.fromJson(riskRaw),
        );
      }
    }
    return out;
  }

  /// Fetches verified broadcasted disaster alerts from `GET /alerts/active`.
  Future<List<DisasterAlert>> fetchActiveAlerts({String? taluka}) async {
    final query = (taluka != null && taluka.trim().isNotEmpty)
        ? {'taluka': taluka.trim()}
        : null;
    final data = await _getJson('/alerts/active', queryParameters: query);
    if (data is! List<dynamic>) {
      throw const SahaayApiException('Unexpected alerts response format.');
    }
    return data
        .whereType<Map<String, dynamic>>()
        .map(DisasterAlert.fromJson)
        .toList();
  }

  /// Reverse geocodes coordinates via `GET /reverse-geocode?lat=...&lon=...`,
  /// matching `frontend/src/hooks/useGeolocation.js` town & Haversine mapping.
  Future<ReverseGeocodeResult> reverseGeocode(double lat, double lon) async {
    String? placeName;
    String? stateName;
    String? matchedTaluka;

    try {
      final data = await _getJson(
        '/reverse-geocode',
        queryParameters: {
          'lat': lat.toString(),
          'lon': lon.toString(),
        },
      );

      if (data is Map<String, dynamic>) {
        final address =
            (data['address'] as Map<String, dynamic>?) ?? const {};
        final displayName = (data['display_name'] ?? '').toString();
        final combinedSearch = '$displayName ${jsonEncode(address)}';
        matchedTaluka = GeoUtils.lookupTalukaByTown(combinedSearch);

        final rawLocality = address['city'] ??
            address['town'] ??
            address['village'] ??
            address['suburb'] ??
            address['county'] ??
            address['state_district'];
        if (rawLocality != null && rawLocality.toString().trim().isNotEmpty) {
          placeName = rawLocality.toString().trim();
        }
        final rawState = address['state'];
        if (rawState != null && rawState.toString().trim().isNotEmpty) {
          stateName = rawState.toString().trim();
        }
      }
    } catch (_) {
      // Fallback gracefully to nearest Ratnagiri taluka using Haversine below.
    }

    final nearest = GeoUtils.findNearestTaluka(lat, lon);
    final talukaName = matchedTaluka ?? nearest.taluka.name;
    final targetCoord = GeoUtils.findTaluka(talukaName);
    final distKm = (GeoUtils.haversineKm(
              lat,
              lon,
              targetCoord.lat,
              targetCoord.long,
            ) *
            10)
        .roundToDouble() /
        10;

    final displayLabel = placeName != null
        ? (stateName != null ? '$placeName, $stateName' : placeName)
        : '$talukaName, Maharashtra';

    return ReverseGeocodeResult(
      displayLabel: displayLabel,
      resolvedTaluka: talukaName,
      distanceKm: distKm,
    );
  }

  /// Fetches active safe relief shelters from `GET /shelters`.
  Future<List<SafeZone>> fetchShelters({String? taluka}) async {
    final query = (taluka != null && taluka.trim().isNotEmpty)
        ? {'taluka': taluka.trim()}
        : null;
    final data = await _getJson('/shelters', queryParameters: query);
    if (data is! List<dynamic>) {
      throw const SahaayApiException('Unexpected shelters response format.');
    }

    return data.whereType<Map<String, dynamic>>().map((raw) {
      final total = _asInt(raw['total_capacity'] ?? raw['capacity'], 100);
      final occupied = _asInt(raw['occupied_beds'] ?? raw['current_occupancy'], 0);
      final facilitiesRaw = raw['facilities'];
      final facilities = facilitiesRaw is List
          ? facilitiesRaw.map((e) => e.toString()).toList()
          : <String>[];

      return SafeZone(
        id: (raw['id'] ?? '').toString(),
        name: (raw['name'] ?? 'Relief Shelter').toString(),
        taluka: (raw['taluka'] ?? 'Chiplun').toString(),
        address: (raw['address'] ?? '').toString(),
        distanceKm: 1.5,
        elevationMeters: _asInt(raw['elevation_meters'], 35),
        totalCapacity: total,
        occupiedBeds: occupied,
        facilities: facilities,
        contactNumber:
            (raw['emergency_contact'] ?? raw['contact'] ?? '02352-222233')
                .toString(),
      );
    }).toList();
  }

  /// Submits an emergency SOS distress beacon to `POST /sos`.
  Future<Map<String, dynamic>> submitSos({
    required String taluka,
    required double lat,
    required double long,
    required int victimCount,
    required String waterLevel,
    required String contactName,
    required String contactPhone,
    required String addressDescription,
    String specialNeeds = 'None',
  }) async {
    final data = await _postJson('/sos', {
      'talukaId': taluka.toLowerCase(),
      'taluka': taluka,
      'lat': lat,
      'long': long,
      'victim_count': victimCount,
      'water_level': waterLevel,
      'special_needs': specialNeeds,
      'contact_name': contactName,
      'contact_phone': contactPhone,
      'address_description': addressDescription,
      'priority': 'CRITICAL',
    });
    if (data is Map<String, dynamic>) return data;
    return {'success': true};
  }
}

int _asInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
