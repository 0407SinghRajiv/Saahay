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
    this.conditionOverride,
    this.forecast72h = const [],
    this.isCached = false,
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
  final String? conditionOverride;
  final List<HourlyForecastPoint> forecast72h;
  final bool isCached;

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

  TalukaWeather copyWith({bool? isCached}) {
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
      conditionOverride: conditionOverride,
      forecast72h: forecast72h,
      isCached: isCached ?? this.isCached,
    );
  }

  factory TalukaWeather.fromJson(
    Map<String, dynamic> json, {
    DateTime? fetchedAt,
    bool isCached = false,
  }) {
    final current = (json['current'] as Map<String, dynamic>?) ?? const {};
    final rawForecast = (json['forecast_72h'] as List<dynamic>?) ?? const [];

    return TalukaWeather(
      taluka: (json['taluka'] ?? '').toString(),
      lat: _toDouble(json['lat']),
      long: _toDouble(json['long']),
      temperatureC: _toDouble(current['temperature']),
      humidityPercent: _toDouble(current['humidity']),
      rainfall24hMm: _toDouble(current['rainfall_24h'] ?? current['rainfall']),
      windSpeedKmh: _toDouble(current['wind_speed']),
      observationTime: (current['time'] ?? '').toString(),
      conditionOverride: current['condition']?.toString(),
      fetchedAt: isCached ? fetchedAt : (fetchedAt ?? DateTime.now()),
      forecast72h: rawForecast
          .whereType<Map<String, dynamic>>()
          .map(HourlyForecastPoint.fromJson)
          .toList(),
      isCached: isCached,
    );
  }

  Map<String, dynamic> toJson() => {
        'taluka': taluka,
        'lat': lat,
        'long': long,
        if (fetchedAt != null) 'fetched_at': fetchedAt!.toIso8601String(),
        'current': {
          'temperature': temperatureC,
          'humidity': humidityPercent,
          'rainfall_24h': rainfall24hMm,
          'wind_speed': windSpeedKmh,
          'time': observationTime,
          if (conditionOverride != null) 'condition': conditionOverride,
        },
        'forecast_72h': forecast72h.map((e) => e.toJson()).toList(),
      };
}

double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0.0;
}
