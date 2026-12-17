import 'dart:math' as math;

/// Weather forecast point returned by `GET /weather/{taluka}`.
class HourlyForecastPoint {
  const HourlyForecastPoint({
    required this.time,
    required this.rainfallMm,
    required this.temperatureC,
    required this.humidityPercent,
  });

  final String time;
  final double rainfallMm;
  final double temperatureC;
  final double humidityPercent;

  factory HourlyForecastPoint.fromJson(Map<String, dynamic> json) {
    return HourlyForecastPoint(
      time: (json['time'] ?? '').toString(),
      rainfallMm: _toDouble(json['rainfall'] ?? json['rainfall_mm']),
      temperatureC: _toDouble(json['temperature'] ?? json['temp_c']),
      humidityPercent: _toDouble(json['humidity'] ?? json['humidity_pct']),
    );
  }

  Map<String, dynamic> toJson() => {
        'time': time,
        'rainfall': rainfallMm,
        'temperature': temperatureC,
        'humidity': humidityPercent,
      };
}

/// Real-time weather data from the SAHAAY FastAPI backend (`/weather/{taluka}`).
class TalukaWeather {
  const TalukaWeather({
    required this.taluka,
    required this.lat,
    required this.long,
    required this.temperatureC,
    required this.humidityPercent,
    required this.rainfall24hMm,
    required this.windSpeedKmh,
    required this.observationTime,
    required this.fetchedAt,
    this.feelsLikeC,
    this.conditionOverride,
    this.forecast72h = const [],
    this.isCached = false,
    this.isStale = false,
    this.weatherStatus = 'live',
    this.staleReason,
  });

  final String taluka;
  final double lat;
  final double long;
  final double temperatureC;
  final double humidityPercent;
  final double rainfall24hMm;
  final double windSpeedKmh;
  final String observationTime;
  final DateTime? fetchedAt;
  final double? feelsLikeC;
  final String? conditionOverride;
  final List<HourlyForecastPoint> forecast72h;
  final bool isCached;
  final bool isStale;
  final String weatherStatus; // live | cached | stale | unavailable
  final String? staleReason;

  /// Apparent ("Feels like") temperature from backend if provided, or
  /// deterministic Steadman apparent temperature derived from live T/RH/Wind.
  double get resolvedFeelsLikeC {
    if (feelsLikeC != null) return feelsLikeC!;
    final e = (humidityPercent / 100.0) *
        6.105 *
        math.exp((17.27 * temperatureC) / (237.7 + temperatureC));
    final windMs = windSpeedKmh / 3.6;
    return temperatureC + 0.33 * e - 0.70 * windMs - 4.00;
  }

  /// Human-readable condition derived from live rainfall & humidity measurements
  /// when the backend doesn't return an explicit `condition` label.
  String get conditionLabel {
    if (conditionOverride != null && conditionOverride!.trim().isNotEmpty) {
      return conditionOverride!.trim();
    }
    if (rainfall24hMm >= 64.5) return 'Heavy Rain';
    if (rainfall24hMm >= 15.0) return 'Moderate Rain';
    if (rainfall24hMm >= 0.5) return 'Light Showers';
    if (humidityPercent >= 85) return 'Humid & Cloudy';
    return 'Clear / Dry';
  }

  TalukaWeather copyWith({
    bool? isCached,
    bool? isStale,
    String? weatherStatus,
    String? staleReason,
  }) {
    final nextStale = isStale ?? this.isStale;
    final nextCached = isCached ?? this.isCached;
    return TalukaWeather(
      taluka: taluka,
      lat: lat,
      long: long,
      temperatureC: temperatureC,
      humidityPercent: humidityPercent,
      rainfall24hMm: rainfall24hMm,
      windSpeedKmh: windSpeedKmh,
      observationTime: observationTime,
      fetchedAt: fetchedAt,
      feelsLikeC: feelsLikeC,
      conditionOverride: conditionOverride,
      forecast72h: forecast72h,
      isCached: nextCached,
      isStale: nextStale,
      weatherStatus: weatherStatus ?? (nextStale ? 'stale' : (nextCached ? 'cached' : this.weatherStatus)),
      staleReason: staleReason ?? this.staleReason,
    );
  }

  factory TalukaWeather.fromJson(
    Map<String, dynamic> json, {
    DateTime? fetchedAt,
    bool isCached = false,
  }) {
    final current = (json['current'] as Map<String, dynamic>?) ?? const {};
    final rawForecast = (json['forecast_72h'] as List<dynamic>?) ?? const [];
    final rawFeelsLike =
        current['feels_like'] ?? current['apparent_temperature'];

    final backendCached = json['cached'] == true;
    final backendStale = json['stale'] == true;
    final effectiveCached = isCached || backendCached;
    final effectiveStatus = (json['weather_status'] ??
            (backendStale ? 'stale' : (effectiveCached ? 'cached' : 'live')))
        .toString();
    final parsedFetched = DateTime.tryParse(
      (json['fetched_at'] ?? json['last_updated'] ?? '').toString(),
    );
    final resolvedFetched = fetchedAt ?? parsedFetched ?? (effectiveCached ? null : DateTime.now());

    return TalukaWeather(
      taluka: (json['taluka'] ?? '').toString(),
      lat: _toDouble(json['lat']),
      long: _toDouble(json['long']),
      temperatureC: _toDouble(current['temperature']),
      humidityPercent: _toDouble(current['humidity']),
      rainfall24hMm: _toDouble(current['rainfall_24h'] ?? current['rainfall']),
      windSpeedKmh: _toDouble(current['wind_speed']),
      observationTime: (current['time'] ?? '').toString(),
      feelsLikeC:
          rawFeelsLike != null ? _toDouble(rawFeelsLike) : null,
      conditionOverride: current['condition']?.toString(),
      fetchedAt: resolvedFetched,
      forecast72h: rawForecast
          .whereType<Map<String, dynamic>>()
          .map(HourlyForecastPoint.fromJson)
          .toList(),
      isCached: effectiveCached,
      isStale: backendStale || effectiveStatus == 'stale',
      weatherStatus: effectiveStatus,
      staleReason: json['stale_reason']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'taluka': taluka,
        'lat': lat,
        'long': long,
        if (fetchedAt != null) 'fetched_at': fetchedAt!.toIso8601String(),
        'cached': isCached,
        'stale': isStale,
        'weather_status': weatherStatus,
        if (staleReason != null) 'stale_reason': staleReason,
        'current': {
          'temperature': temperatureC,
          'humidity': humidityPercent,
          'rainfall_24h': rainfall24hMm,
          'wind_speed': windSpeedKmh,
          'time': observationTime,
          if (feelsLikeC != null) 'feels_like': feelsLikeC,
          if (conditionOverride != null) 'condition': conditionOverride,
        },
        'forecast_72h': forecast72h.map((e) => e.toJson()).toList(),
      };
}

double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0.0;
}
