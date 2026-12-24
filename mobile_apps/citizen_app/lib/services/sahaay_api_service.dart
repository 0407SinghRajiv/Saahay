import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../core/config/app_config.dart';
import '../core/logging/app_logger.dart';
import '../core/network/secure_http_client.dart';
import '../core/utils/geo_utils.dart';
import '../models/alert_model.dart';
import '../models/flood_risk_model.dart';
import '../models/incident_report_model.dart';
import '../models/safe_zone_model.dart';
import '../models/weather_model.dart';

/// Result from backend `/reverse-geocode` mapped to Ratnagiri District talukas.
class ReverseGeocodeResult {
  const ReverseGeocodeResult({
    required this.displayLabel,
    required this.resolvedTaluka,
    this.distanceKm,
    this.isRatnagiriDistrict = true,
  });

  final String displayLabel;
  final String resolvedTaluka;
  final double? distanceKm;
  final bool isRatnagiriDistrict;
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

/// Combined citizen dashboard snapshot returned by `GET /dashboard/{taluka}`.
class DashboardBundle {
  const DashboardBundle({
    required this.taluka,
    this.weather,
    this.floodRisk,
    this.matchingAlerts = const [],
    this.districtAlerts = const [],
    this.weatherError,
    this.floodError,
    this.alertsError,
    this.serverTime,
  });

  final String taluka;
  final TalukaWeather? weather;
  final CombinedFloodRisk? floodRisk;
  final List<DisasterAlert> matchingAlerts;
  final List<DisasterAlert> districtAlerts;
  final String? weatherError;
  final String? floodError;
  final String? alertsError;
  final DateTime? serverTime;
}

/// Exception raised when a SAHAAY backend call fails or times out.
class SahaayApiException implements Exception {
  const SahaayApiException(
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
    this.maxGetRetries = 1,
    this.retryBaseDelay = const Duration(milliseconds: 350),
  })  : _customClient = client,
        _baseUrl = _normalizeBaseUrl(baseUrl ?? AppConfig.apiBaseUrl);

  final http.Client? _customClient;
  final int maxGetRetries;
  final Duration retryBaseDelay;
  String _baseUrl;
  http.Client? _internalClient;

  String get baseUrl => _baseUrl;

  http.Client get _client {
    if (_customClient != null) return _customClient;
    return _internalClient ??= _createClient(_baseUrl);
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return AppConfig.apiBaseUrl;
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  static http.Client _createClient(String url) {
    final uri = Uri.tryParse(url);
    return SecureHttpClient(
      timeout: AppConfig.telemetryTimeout,
      allowInsecureLocalhost: AppConfig.isLocalOrPrivateUri(uri),
    );
  }

  /// Updates the backend base URL at runtime (e.g. LAN server IP for physical devices).
  void setBaseUrl(String? url) {
    final next = _normalizeBaseUrl(url ?? AppConfig.apiBaseUrl);
    if (next == _baseUrl) return;
    _baseUrl = next;
    if (_customClient == null) {
      _internalClient?.close();
      _internalClient = _createClient(next);
    }
  }

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final raw = '$_baseUrl$path';
    final parsed = Uri.parse(raw);
    if (queryParameters == null || queryParameters.isEmpty) return parsed;
    return parsed.replace(queryParameters: queryParameters);
  }

  Future<void> _delayWithBackoff(int attempt) {
    final baseMs = retryBaseDelay.inMilliseconds * (1 << attempt.clamp(0, 5));
    final cappedMs = min(15000, baseMs);
    final jitterMs = Random().nextInt(min(250, max(1, cappedMs ~/ 4)));
    return Future<void>.delayed(Duration(milliseconds: cappedMs + jitterMs));
  }

  Future<dynamic> _getJson(
    String path, {
    Map<String, String>? queryParameters,
    Duration? timeout,
    int? retries,
  }) async {
    final effectiveTimeout = timeout ?? AppConfig.telemetryTimeout;
    final effectiveRetries = retries ?? maxGetRetries;

    for (var attempt = 0; attempt <= effectiveRetries; attempt++) {
      try {
        final response = await _client
            .get(
              _uri(path, queryParameters),
              headers: const {
                'Accept': 'application/json',
                'Accept-Encoding': 'gzip',
                'Cache-Control': 'no-cache',
              },
            )
            .timeout(effectiveTimeout);

        if (response.statusCode >= 200 && response.statusCode < 300) {
          return jsonDecode(response.body);
        }

        final isTransientStatus = response.statusCode == 429 ||
            response.statusCode == 502 ||
            response.statusCode == 503 ||
            response.statusCode == 504;
        if (isTransientStatus && attempt < effectiveRetries) {
          AppLogger.warn('API', 'get_retry_transient_status', {
            'path': path,
            'status': response.statusCode,
            'attempt': attempt + 1,
          });
          await _delayWithBackoff(attempt);
          continue;
        }
        AppLogger.warn('API', 'get_http_error', {
          'path': path,
          'status': response.statusCode,
        });
        throw SahaayApiException(
          'Service returned status ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      } on TimeoutException {
        AppLogger.warn('API', 'get_timeout', {
          'path': path,
          'attempt': attempt + 1,
          'timeoutSec': effectiveTimeout.inSeconds,
        });
        if (attempt < effectiveRetries) {
          await _delayWithBackoff(attempt);
          continue;
        }
        throw const SahaayApiException(
          'Request timed out. Check connection and retry.',
          isNetworkError: true,
        );
      } on SocketException catch (err) {
        AppLogger.warn('API', 'get_socket_error', {
          'path': path,
          'attempt': attempt + 1,
          'errorType': err.runtimeType.toString(),
        });
        if (attempt < effectiveRetries) {
          await _delayWithBackoff(attempt);
          continue;
        }
        throw const SahaayApiException(
          'Unable to reach SAHAAY server.',
          isNetworkError: true,
        );
      } on http.ClientException catch (err) {
        AppLogger.warn('API', 'get_client_error', {
          'path': path,
          'attempt': attempt + 1,
          'errorType': err.runtimeType.toString(),
        });
        if (attempt < effectiveRetries) {
          await _delayWithBackoff(attempt);
          continue;
        }
        throw const SahaayApiException(
          'Unable to connect to SAHAAY server.',
          isNetworkError: true,
        );
      } on FormatException {
        AppLogger.error('API', 'get_invalid_json', fields: {'path': path});
        throw const SahaayApiException('Received invalid data from server.');
      }
    }
  }

  Future<dynamic> _postJson(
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
          .timeout(timeout ?? AppConfig.telemetryTimeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        String errMsg = 'Service returned status ${response.statusCode}.';
        try {
          final parsedErr = jsonDecode(response.body);
          if (parsedErr is Map<String, dynamic> && parsedErr['detail'] != null) {
            errMsg = parsedErr['detail'].toString();
          }
        } catch (_) {}
        throw SahaayApiException(
          errMsg,
          statusCode: response.statusCode,
        );
      }
      return jsonDecode(response.body);
    } on TimeoutException {
      AppLogger.warn('API', 'post_timeout', {'path': path});
      throw const SahaayApiException(
        'Request timed out. Check connection and retry.',
        isNetworkError: true,
      );
    } on SocketException catch (err) {
      AppLogger.warn('API', 'post_socket_error', {
        'path': path,
        'errorType': err.runtimeType.toString(),
      });
      throw const SahaayApiException(
        'Unable to reach SAHAAY server.',
        isNetworkError: true,
      );
    } on http.ClientException catch (err) {
      AppLogger.warn('API', 'post_client_error', {
        'path': path,
        'errorType': err.runtimeType.toString(),
      });
      throw const SahaayApiException(
        'Unable to connect to SAHAAY server.',
        isNetworkError: true,
      );
    } on FormatException {
      AppLogger.error('API', 'post_invalid_json', fields: {'path': path});
      throw const SahaayApiException('Received invalid data from server.');
    }
  }

  /// Lightweight health check (`GET /health`) used to detect backend reachability
  /// or wake up Render without triggering heavy Open-Meteo queries.
  Future<bool> checkHealth({Duration timeout = const Duration(seconds: 12)}) async {
    try {
      final data = await _getJson(
        '/health',
        timeout: timeout,
        retries: 0,
      );
      final online = data is Map<String, dynamic> && data['status'] == 'online';
      AppLogger.debug('API', 'health_check_result', {'online': online});
      return online;
    } catch (err) {
      AppLogger.warn('API', 'health_check_failed', {
        'errorType': err.runtimeType.toString(),
      });
      return false;
    }
  }

  /// Fetches weather, GloFAS river telemetry, ML flood prediction, and active
  /// alerts in ONE compressed HTTP call (`GET /dashboard/{taluka}`).
  ///
  /// Returns `null` if the server returns 404 (e.g. legacy backend or mock),
  /// allowing the caller to fall back gracefully to individual endpoints.
  Future<DashboardBundle?> fetchDashboardBundle(
    String taluka, {
    int alertsLimit = 20,
    bool refresh = false,
  }) async {
    final encoded = Uri.encodeComponent(taluka);
    try {
      final data = await _getJson(
        '/dashboard/$encoded',
        queryParameters: {
          'alerts_limit': alertsLimit.toString(),
          if (refresh) 'refresh': 'true',
        },
        retries: 0,
      );
      if (data is! Map<String, dynamic>) return null;

      final serverTime = DateTime.tryParse(
        (data['server_time'] ?? '').toString(),
      );
      final now = DateTime.now();

      TalukaWeather? weather;
      final weatherRaw = data['weather'];
      if (weatherRaw is Map<String, dynamic>) {
        weather = TalukaWeather.fromJson(weatherRaw);
      }

      RiverTelemetry? river;
      final riverRaw = data['river_telemetry'];
      if (riverRaw is Map<String, dynamic>) {
        river = RiverTelemetry.fromJson(riverRaw);
      }

      MlFloodPrediction? ml;
      final predRaw = data['prediction'];
      if (predRaw is Map<String, dynamic>) {
        ml = MlFloodPrediction.fromJson(predRaw);
      }

      CombinedFloodRisk? floodRisk;
      if (river != null || ml != null) {
        floodRisk = CombinedFloodRisk(
          riverTelemetry: river,
          mlPrediction: ml,
          fetchedAt: now,
        );
      }

      final matchingAlerts = ((data['alerts'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DisasterAlert.fromJson)
          .toList();
      final districtAlerts =
          ((data['district_alerts'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(DisasterAlert.fromJson)
              .toList();

      final errorsMap = (data['errors'] as Map<String, dynamic>?) ?? const {};

      return DashboardBundle(
        taluka: (data['taluka'] ?? taluka).toString(),
        weather: weather,
        floodRisk: floodRisk,
        matchingAlerts: matchingAlerts,
        districtAlerts: districtAlerts,
        weatherError: errorsMap['weather_and_ml']?.toString(),
        floodError: errorsMap['river_telemetry']?.toString(),
        serverTime: serverTime,
      );
    } on SahaayApiException catch (err) {
      if (err.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Fetches live Open-Meteo weather payload for [taluka] from `GET /weather/{taluka}`,
  /// falling back directly to Open-Meteo if the SAHAAY proxy receives upstream
  /// 502/503/504 throttling or times out during cold starts.
  Future<TalukaWeather> fetchWeather(String taluka, {bool refresh = false}) async {
    final encoded = Uri.encodeComponent(taluka);
    try {
      final data = await _getJson(
        '/weather/$encoded',
        queryParameters: refresh ? {'refresh': 'true'} : null,
      );
      if (data is! Map<String, dynamic> ||
          data['current'] is! Map<String, dynamic>) {
        throw const SahaayApiException('Unexpected weather response format.');
      }
      return TalukaWeather.fromJson(data);
    } on SahaayApiException catch (err) {
      final canFallback = err.statusCode == 502 ||
          err.statusCode == 503 ||
          err.statusCode == 504 ||
          err.isNetworkError;
      if (!canFallback) rethrow;
      return _fetchWeatherDirectlyFromOpenMeteo(taluka);
    }
  }

  Future<Map<String, dynamic>> _fetchRawOpenMeteo(TalukaCoordinate coord) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': coord.lat.toString(),
      'longitude': coord.long.toString(),
      'current':
          'precipitation,relative_humidity_2m,temperature_2m,apparent_temperature,wind_speed_10m',
      'hourly': 'precipitation,relative_humidity_2m,temperature_2m',
      'daily':
          'precipitation_sum,temperature_2m_max,temperature_2m_min,relative_humidity_2m_mean,wind_speed_10m_max,et0_fao_evapotranspiration',
      'past_days': '7',
      'forecast_days': '3',
      'timezone': 'Asia/Kolkata',
    });

    try {
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(AppConfig.telemetryTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SahaayApiException(
          'Weather upstream returned status ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const SahaayApiException('Unexpected Open-Meteo format.');
      }
      return decoded;
    } on TimeoutException {
      throw const SahaayApiException(
        'Request timed out. Check connection and retry.',
        isNetworkError: true,
      );
    } on SocketException {
      throw const SahaayApiException(
        'Unable to reach weather service.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const SahaayApiException(
        'Unable to connect to weather service.',
        isNetworkError: true,
      );
    }
  }

  Future<TalukaWeather> _fetchWeatherDirectlyFromOpenMeteo(String taluka) async {
    final coord = GeoUtils.findTaluka(taluka);
    final raw = await _fetchRawOpenMeteo(coord);

    final current = raw['current'];
    if (current is! Map<String, dynamic> || current['temperature_2m'] == null) {
      throw const SahaayApiException('Unexpected Open-Meteo format.');
    }
    final daily = (raw['daily'] as Map<String, dynamic>?) ?? const {};
    final hourly = (raw['hourly'] as Map<String, dynamic>?) ?? const {};

    final precipSums = (daily['precipitation_sum'] as List<dynamic>?) ?? const [];
    final todayRain = precipSums.length > 7
        ? _asDouble(precipSums[7], _asDouble(current['precipitation'], 0.0))
        : _asDouble(current['precipitation'], 0.0);

    final hourlyTime = (hourly['time'] as List<dynamic>?) ?? const [];
    final hourlyPrecip =
        (hourly['precipitation'] as List<dynamic>?) ?? const [];
    final hourlyTemp =
        (hourly['temperature_2m'] as List<dynamic>?) ?? const [];
    final hourlyHumidity =
        (hourly['relative_humidity_2m'] as List<dynamic>?) ?? const [];

    final currentTime = (current['time'] ?? '').toString();
    final prefix = currentTime.length >= 13
        ? '${currentTime.replaceAll(' ', 'T').substring(0, 13)}:00'
        : '';
    var startIdx = 0;
    if (prefix.isNotEmpty) {
      final found = hourlyTime.indexWhere((e) => e.toString() == prefix);
      if (found >= 0) startIdx = found;
    }

    final forecast72h = <Map<String, dynamic>>[];
    for (var i = startIdx;
        i < hourlyTime.length && forecast72h.length < 72;
        i++) {
      forecast72h.add({
        'time': hourlyTime[i].toString().replaceAll('T', ' '),
        'rainfall': i < hourlyPrecip.length ? _asDouble(hourlyPrecip[i], 0.0) : 0.0,
        'temperature': i < hourlyTemp.length ? _asDouble(hourlyTemp[i], 0.0) : 0.0,
        'humidity': i < hourlyHumidity.length ? _asDouble(hourlyHumidity[i], 0.0) : 0.0,
      });
    }

    return TalukaWeather.fromJson(
      {
        'taluka': coord.name,
        'lat': coord.lat,
        'long': coord.long,
        'current': {
          'rainfall_24h': (todayRain * 10).roundToDouble() / 10,
          'humidity': _asDouble(current['relative_humidity_2m'], 80.0),
          'temperature': _asDouble(current['temperature_2m'], 28.0),
          if (current['apparent_temperature'] != null)
            'feels_like': _asDouble(current['apparent_temperature'], 28.0),
          'wind_speed': _asDouble(current['wind_speed_10m'], 12.0),
          'time': currentTime,
        },
        'forecast_72h': forecast72h,
      },
      fetchedAt: DateTime.now(),
      isCached: false,
    );
  }

  /// Fetches ML flood-risk prediction for [taluka] from `POST /predict`.
  /// When `/predict` fails upstream Open-Meteo lookup (HTTP 502/503/504),
  /// retries with client-fetched Open-Meteo lag features so the backend runs
  /// Random Forest inference locally without external API failure.
  Future<MlFloodPrediction> predictRisk(String taluka) async {
    try {
      final data = await _postJson('/predict', {'taluka': taluka});
      if (data is! Map<String, dynamic>) {
        throw const SahaayApiException('Unexpected flood prediction format.');
      }
      return MlFloodPrediction.fromJson(data);
    } on SahaayApiException catch (err) {
      if (err.statusCode != 502 &&
          err.statusCode != 503 &&
          err.statusCode != 504) {
        rethrow;
      }
      final coord = GeoUtils.findTaluka(taluka);
      final raw = await _fetchRawOpenMeteo(coord);
      final daily = (raw['daily'] as Map<String, dynamic>?) ?? const {};
      final current = (raw['current'] as Map<String, dynamic>?) ?? const {};
      final precip = (daily['precipitation_sum'] as List<dynamic>?) ?? const [];
      final tMax = (daily['temperature_2m_max'] as List<dynamic>?) ?? const [];
      final tMin = (daily['temperature_2m_min'] as List<dynamic>?) ?? const [];
      final winds = (daily['wind_speed_10m_max'] as List<dynamic>?) ?? const [];
      final et0s =
          (daily['et0_fao_evapotranspiration'] as List<dynamic>?) ?? const [];

      // `past_days=7` puts today at index 7 (fallback to last element if shorter).
      final idx = precip.length > 7 ? 7 : (precip.isEmpty ? 0 : precip.length - 1);
      double lagAt(List<dynamic> list, int i, double def) =>
          (i >= 0 && i < list.length) ? _asDouble(list[i], def) : def;

      final r1 = lagAt(precip, idx, 0.0);
      final r2 = lagAt(precip, idx - 1, 0.0);
      final r3 = lagAt(precip, idx - 2, 0.0);
      var sum7 = 0.0;
      for (var i = (idx - 6).clamp(0, precip.length); i <= idx && i < precip.length; i++) {
        sum7 += _asDouble(precip[i], 0.0);
      }

      final now = DateTime.now();
      final isMonsoon = (now.month >= 6 && now.month <= 9) ? 1 : 0;

      final retryData = await _postJson('/predict', {
        'taluka': coord.name,
        'rain_lag1': r1,
        'rain_lag2': r2,
        'rain_lag3': r3,
        'rain_sum_3d': r1 + r2 + r3,
        'rain_sum_7d': sum7,
        'rain_change_1_2': r1 - r2,
        'temp_max_lag1': lagAt(tMax, idx, 30.0),
        'temp_min_lag1': lagAt(tMin, idx, 24.0),
        'humidity_lag1': _asDouble(current['relative_humidity_2m'], 80.0),
        'wind_lag1': lagAt(winds, idx, _asDouble(current['wind_speed_10m'], 12.0)),
        'et0_lag1': lagAt(et0s, idx, 3.0),
        'month': now.month,
        'is_monsoon': isMonsoon,
      });
      if (retryData is! Map<String, dynamic>) {
        throw const SahaayApiException('Unexpected flood prediction format.');
      }
      return MlFloodPrediction.fromJson(retryData);
    }
  }

  /// Fetches ECMWF GloFAS river telemetry from `GET /river-telemetry/{taluka}`.
  Future<RiverTelemetry> fetchRiverTelemetry(
    String taluka, {
    double? lat,
    double? lon,
    bool refresh = false,
  }) async {
    final encoded = Uri.encodeComponent(taluka);
    final query = <String, String>{};
    if (lat != null && lon != null) {
      query['lat'] = lat.toString();
      query['lon'] = lon.toString();
    }
    if (refresh) {
      query['refresh'] = 'true';
    }
    final data = await _getJson(
      '/river-telemetry/$encoded',
      queryParameters: query.isEmpty ? null : query,
    );
    if (data is! Map<String, dynamic> ||
        (!data.containsKey('current_peak_discharge') &&
            !data.containsKey('current_status') &&
            !data.containsKey('river_basin'))) {
      throw const SahaayApiException('Unexpected river telemetry format.');
    }
    return RiverTelemetry.fromJson(data);
  }

  /// Fetches district-wide weather & ML flood risk across all 9 talukas via `GET /all-talukas`.
  Future<Map<String, TalukaOverview>> fetchAllTalukas({bool refresh = false}) async {
    final data = await _getJson(
      '/all-talukas',
      queryParameters: refresh ? {'refresh': 'true'} : null,
    );
    if (data is! Map<String, dynamic>) {
      throw const SahaayApiException('Unexpected district overview format.');
    }
    final status = (data['weather_status'] ?? '').toString().toLowerCase();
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

    // Backend intentionally returns HTTP 200 with `talukas: {}` and
    // `weather_status: "unavailable"` on upstream Open-Meteo outages.
    // The backend itself IS online, so mark `isNetworkError: false` to avoid
    // triggering false "Reconnecting to SAHAAY..." banners.
    if (out.isEmpty || status == 'unavailable') {
      final upstreamErr = data['upstream_error']?.toString().trim();
      AppLogger.warn('API', 'district_upstream_unavailable', {
        'weatherStatus': status,
      });
      throw SahaayApiException(
        (upstreamErr != null && upstreamErr.isNotEmpty)
            ? 'District telemetry unavailable: $upstreamErr'
            : 'District flood risk data is temporarily unavailable.',
        isNetworkError: false,
      );
    }
    return out;
  }

  /// Fetches verified broadcasted disaster alerts from `GET /alerts/active`.
  Future<List<DisasterAlert>> fetchActiveAlerts({
    String? taluka,
    int? limit,
    int offset = 0,
  }) async {
    final query = <String, String>{};
    if (taluka != null && taluka.trim().isNotEmpty) {
      query['taluka'] = taluka.trim();
    }
    if (limit != null) {
      query['limit'] = limit.toString();
      query['offset'] = offset.toString();
    }
    final data = await _getJson(
      '/alerts/active',
      queryParameters: query.isEmpty ? null : query,
    );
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
    var mentionsRatnagiri = false;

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
        mentionsRatnagiri =
            combinedSearch.toLowerCase().contains('ratnagiri');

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

    final isWithinDistrict =
        mentionsRatnagiri || matchedTaluka != null || nearest.distanceKm <= 85.0;

    final displayLabel = placeName != null
        ? (stateName != null ? '$placeName, $stateName' : placeName)
        : '$talukaName, Maharashtra';

    return ReverseGeocodeResult(
      displayLabel: displayLabel,
      resolvedTaluka: talukaName,
      distanceKm: distKm,
      isRatnagiriDistrict: isWithinDistrict,
    );
  }

  /// Fetches active safe relief shelters from `GET /shelters`.
  Future<List<SafeZone>> fetchShelters({
    String? taluka,
    int? limit,
    int offset = 0,
  }) async {
    final query = <String, String>{};
    if (taluka != null && taluka.trim().isNotEmpty) {
      query['taluka'] = taluka.trim();
    }
    if (limit != null) {
      query['limit'] = limit.toString();
      query['offset'] = offset.toString();
    }
    final data = await _getJson(
      '/shelters',
      queryParameters: query.isEmpty ? null : query,
    );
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
        latitude: _asDouble(raw['latitude'] ?? raw['lat'], 0.0),
        longitude: _asDouble(raw['longitude'] ?? raw['long'], 0.0),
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

  /// Submits a citizen incident directly through backend classification & publishing workflow (`POST /incidents/report`).
  Future<Map<String, dynamic>> submitIncidentReport(
    Map<String, dynamic> payload, {
    String? bearerToken,
    String? clientRequestId,
  }) async {
    final headers = <String, String>{};
    if (bearerToken != null && bearerToken.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${bearerToken.trim()}';
    }
    if (clientRequestId != null && clientRequestId.trim().isNotEmpty) {
      headers['X-Idempotency-Key'] = clientRequestId.trim();
    }
    final data = await _postJson(
      '/incidents/report',
      payload,
      extraHeaders: headers.isEmpty ? null : headers,
    );
    if (data is Map<String, dynamic>) return data;
    throw const SahaayApiException('Unexpected incident report response.');
  }

  /// Evaluates backend-configurable risk classification rules.
  Future<Map<String, dynamic>?> classifyIncident({
    required String category,
    required String severity,
    String title = '',
    String description = '',
    bool threatToSafety = false,
    bool immediatePublicAwareness = false,
  }) async {
    try {
      final data = await _postJson('/incidents/classify', {
        'category': category,
        'severity': severity,
        'title': title,
        'description': description,
        'threat_to_safety': threatToSafety,
        'immediate_public_awareness': immediatePublicAwareness,
      });
      if (data is Map<String, dynamic>) return data;
    } catch (_) {}
    return null;
  }

  /// Checks for recent nearby duplicate reports in the backend store.
  /// Uses a short 5-second timeout so a sleeping Render backend never stalls submission.
  Future<List<IncidentReport>> checkDuplicateIncidents({
    required String category,
    required double lat,
    required double long,
  }) async {
    try {
      final data = await _postJson(
        '/incidents/check-duplicates',
        {
          'category': category,
          'lat': lat,
          'long': long,
        },
        timeout: const Duration(seconds: 5),
      );
      if (data is Map<String, dynamic> && data['duplicates'] is List) {
        return (data['duplicates'] as List)
            .whereType<Map<String, dynamic>>()
            .map(IncidentReport.fromSupabase)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Fetches public map incidents (`community_reported`, `verified`, `resolved`) from backend.
  Future<List<IncidentReport>> fetchPublicMapIncidents({String? taluka}) async {
    final query = <String, String>{};
    if (taluka != null && taluka.trim().isNotEmpty && taluka.trim().toLowerCase() != 'all') {
      query['taluka'] = taluka.trim();
    }
    final data = await _getJson(
      '/incidents/map',
      queryParameters: query.isEmpty ? null : query,
    );
    if (data is Map<String, dynamic> && data['incidents'] is List) {
      return (data['incidents'] as List)
          .whereType<Map<String, dynamic>>()
          .map(IncidentReport.fromSupabase)
          .toList();
    }
    return const [];
  }

  /// Submits a citizen confirmation / inaccuracy / worsened vote to backend.
  Future<IncidentReport?> confirmIncident({
    required String incidentId,
    required String userId,
    required String voteType,
    String note = '',
  }) async {
    final data = await _postJson('/incidents/$incidentId/confirm', {
      'user_id': userId,
      'vote_type': voteType,
      'note': note,
    });
    if (data is Map<String, dynamic> && data['incident'] is Map<String, dynamic>) {
      return IncidentReport.fromSupabase(
        data['incident'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Submits an emergency SOS distress beacon to `POST /sos` with optional
  /// [clientRequestId] for backend idempotency deduplication and a bounded
  /// [timeout] (25s default, down from the 45s telemetry default).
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
    String? clientRequestId,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final headers = <String, String>{};
    if (clientRequestId != null && clientRequestId.trim().isNotEmpty) {
      headers['X-Idempotency-Key'] = clientRequestId.trim();
    }
    final data = await _postJson(
      '/sos',
      {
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
        if (clientRequestId != null && clientRequestId.trim().isNotEmpty)
          'client_request_id': clientRequestId.trim(),
      },
      extraHeaders: headers.isEmpty ? null : headers,
      timeout: timeout,
    );
    if (data is Map<String, dynamic>) return data;
    return {'success': true};
  }
}

int _asInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

double _asDouble(dynamic value, double fallback) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}
