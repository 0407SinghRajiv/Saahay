/// Five-tier flood risk classification aligned with backend GloFAS & ML outputs,
/// including an honest [insufficientData] state when telemetry is unavailable.
enum FloodRiskLevel {
  low,
  moderate,
  high,
  critical,
  insufficientData;

  String get label => switch (this) {
        FloodRiskLevel.low => 'Low',
        FloodRiskLevel.moderate => 'Moderate',
        FloodRiskLevel.high => 'High',
        FloodRiskLevel.critical => 'Severe',
        FloodRiskLevel.insufficientData => 'Insufficient Data',
      };

  String get dashboardHeadline => switch (this) {
        FloodRiskLevel.low => 'LOW RISK',
        FloodRiskLevel.moderate => 'MODERATE RISK',
        FloodRiskLevel.high => 'HIGH RISK',
        FloodRiskLevel.critical => 'SEVERE RISK',
        FloodRiskLevel.insufficientData => 'INSUFFICIENT DATA',
      };
}

/// Timestamped river gauge / model observation from `GET /river-telemetry/{taluka}`.
class RiverObservationPoint {
  const RiverObservationPoint({
    required this.observedAt,
    required this.timeLabel,
    required this.value,
    this.date = '',
    this.unit = 'm³/s',
    this.stationName = '',
    this.status = 'NORMAL',
  });

  final String observedAt;
  final String timeLabel;
  final double value;
  final String date;
  final String unit;
  final String stationName;
  final String status;

  factory RiverObservationPoint.fromJson(Map<String, dynamic> json) {
    return RiverObservationPoint(
      observedAt: (json['observed_at'] ?? '').toString(),
      timeLabel: (json['time_label'] ?? '').toString(),
      value: _toDouble(json['discharge_m3s'] ?? json['value']),
      date: (json['date'] ?? '').toString(),
      unit: (json['unit'] ?? 'm³/s').toString(),
      stationName: (json['station_name'] ?? '').toString(),
      status: (json['status'] ?? 'NORMAL').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'observed_at': observedAt,
        'time_label': timeLabel,
        'value': value,
        'discharge_m3s': value,
        'date': date,
        'unit': unit,
        'station_name': stationName,
        'status': status,
      };
}

/// Daily river discharge point from `GET /river-telemetry/{taluka}`.
class RiverForecastDay {
  const RiverForecastDay({
    required this.date,
    required this.dischargeMaxM3s,
    required this.dischargeMeanM3s,
    required this.status,
    required this.isPeak,
    this.isObserved = false,
    this.isForecast = false,
  });

  final String date;
  final double dischargeMaxM3s;
  final double dischargeMeanM3s;
  final String status;
  final bool isPeak;
  final bool isObserved;
  final bool isForecast;

  factory RiverForecastDay.fromJson(Map<String, dynamic> json) {
    return RiverForecastDay(
      date: (json['date'] ?? '').toString(),
      dischargeMaxM3s: _toDouble(json['discharge_max_m3s']),
      dischargeMeanM3s: _toDouble(json['discharge_mean_m3s']),
      status: (json['status'] ?? 'NORMAL').toString(),
      isPeak: json['is_peak'] == true,
      isObserved: json['is_observed'] == true || json['data_type'] == 'observed',
      isForecast: json['is_forecast'] == true || json['data_type'] == 'forecast',
    );
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'discharge_max_m3s': dischargeMaxM3s,
        'discharge_mean_m3s': dischargeMeanM3s,
        'status': status,
        'is_peak': isPeak,
        'is_observed': isObserved,
        'is_forecast': isForecast,
      };
}

/// ECMWF GloFAS river discharge telemetry from `GET /river-telemetry/{taluka}`.
class RiverTelemetry {
  const RiverTelemetry({
    required this.taluka,
    required this.riverBasin,
    required this.description,
    required this.currentPeakDischargeM3s,
    required this.currentLitersPerSec,
    required this.currentStatus,
    required this.maxRiskLevel,
    required this.warningThresholdM3s,
    required this.dangerThresholdM3s,
    required this.dangerPercentage,
    required this.provider,
    required this.lastUpdated,
    this.normalFlowLabel = '',
    this.peakForecastDischargeM3s = 0,
    this.peakForecastDate = '',
    this.forecast7Days = const [],
    this.historical6Hours = const [],
    this.historical7Days = const [],
    this.forecastFutureDays = const [],
    this.historicalUnavailable = false,
    this.hasDischargeMeasurement = true,
    this.hasVerifiedThresholds = true,
  });

  final String taluka;
  final String riverBasin;
  final String description;
  final double currentPeakDischargeM3s;
  final int currentLitersPerSec;
  final String currentStatus; // NORMAL | WARNING | DANGER | UNAVAILABLE
  final String maxRiskLevel;
  final double warningThresholdM3s;
  final double dangerThresholdM3s;
  final double dangerPercentage;
  final String provider;
  final DateTime? lastUpdated;
  final String normalFlowLabel;
  final double peakForecastDischargeM3s;
  final String peakForecastDate;
  final List<RiverForecastDay> forecast7Days;
  final List<RiverObservationPoint> historical6Hours;
  final List<RiverForecastDay> historical7Days;
  final List<RiverForecastDay> forecastFutureDays;
  final bool historicalUnavailable;
  final bool hasDischargeMeasurement;
  final bool hasVerifiedThresholds;

  factory RiverTelemetry.fromJson(Map<String, dynamic> json) {
    final rawForecast = (json['forecast_7days'] as List<dynamic>?) ?? const [];
    final rawHist6h = (json['historical_6hours'] as List<dynamic>?) ?? const [];
    final rawHist7d = (json['historical_7days'] as List<dynamic>?) ?? const [];
    final rawFuture = (json['forecast_future_days'] as List<dynamic>?) ?? const [];
    final parsedUpdated = DateTime.tryParse(
      (json['last_updated'] ?? '').toString(),
    );
    final rawDischarge = json['current_peak_discharge'];
    final rawStatus =
        (json['current_status'] ?? 'NORMAL').toString().toUpperCase();
    final rawWarn = json['warning_threshold_m3s'];
    final rawDanger = json['danger_threshold_m3s'];
    final warnVal = _toDouble(rawWarn, fallback: 0);
    final dangerVal = _toDouble(rawDanger, fallback: 0);
    final hasDischarge = rawStatus != 'UNAVAILABLE' &&
        rawDischarge != null &&
        (rawDischarge is num || double.tryParse(rawDischarge.toString()) != null);
    final hasThresholds = warnVal > 0 && dangerVal > 0;

    return RiverTelemetry(
      taluka: (json['taluka'] ?? '').toString(),
      riverBasin: (json['river_basin'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      currentPeakDischargeM3s: _toDouble(rawDischarge),
      currentLitersPerSec: _toInt(json['current_liters_per_sec']),
      currentStatus: rawStatus,
      maxRiskLevel: (json['max_risk_level'] ?? 'NORMAL').toString().toUpperCase(),
      warningThresholdM3s: warnVal,
      dangerThresholdM3s: dangerVal,
      dangerPercentage: _toDouble(json['danger_percentage']),
      provider: (json['provider'] ?? 'ECMWF GloFAS').toString(),
      lastUpdated: parsedUpdated,
      normalFlowLabel: (json['normal_flow'] ?? '').toString(),
      peakForecastDischargeM3s: _toDouble(json['peak_forecast_discharge']),
      peakForecastDate: (json['peak_forecast_date'] ?? '').toString(),
      forecast7Days: rawForecast
          .whereType<Map<String, dynamic>>()
          .map(RiverForecastDay.fromJson)
          .toList(),
      historical6Hours: rawHist6h
          .whereType<Map<String, dynamic>>()
          .map(RiverObservationPoint.fromJson)
          .toList(),
      historical7Days: rawHist7d
          .whereType<Map<String, dynamic>>()
          .map(RiverForecastDay.fromJson)
          .toList(),
      forecastFutureDays: rawFuture
          .whereType<Map<String, dynamic>>()
          .map(RiverForecastDay.fromJson)
          .toList(),
      historicalUnavailable: json['historical_unavailable'] == true,
      hasDischargeMeasurement: hasDischarge,
      hasVerifiedThresholds: hasThresholds,
    );
  }

  Map<String, dynamic> toJson() => {
        'taluka': taluka,
        'river_basin': riverBasin,
        'description': description,
        if (hasDischargeMeasurement) 'current_peak_discharge': currentPeakDischargeM3s,
        'current_liters_per_sec': currentLitersPerSec,
        'current_status': currentStatus,
        'max_risk_level': maxRiskLevel,
        'warning_threshold_m3s': warningThresholdM3s,
        'danger_threshold_m3s': dangerThresholdM3s,
        'danger_percentage': dangerPercentage,
        'provider': provider,
        if (lastUpdated != null) 'last_updated': lastUpdated!.toIso8601String(),
        'normal_flow': normalFlowLabel,
        'peak_forecast_discharge': peakForecastDischargeM3s,
        'peak_forecast_date': peakForecastDate,
        'forecast_7days': forecast7Days.map((e) => e.toJson()).toList(),
        'historical_6hours': historical6Hours.map((e) => e.toJson()).toList(),
        'historical_7days': historical7Days.map((e) => e.toJson()).toList(),
        'forecast_future_days': forecastFutureDays.map((e) => e.toJson()).toList(),
        'historical_unavailable': historicalUnavailable,
      };
}

/// Random Forest flood probability result from `POST /predict`.
class MlFloodPrediction {
  const MlFloodPrediction({
    required this.taluka,
    required this.riskLevel,
    required this.probability,
  });

  final String taluka;
  final String riskLevel; // Low | Medium | High
  final double probability;

  factory MlFloodPrediction.fromJson(Map<String, dynamic> json) {
    return MlFloodPrediction(
      taluka: (json['taluka'] ?? '').toString(),
      riskLevel: (json['risk_level'] ?? 'Low').toString(),
      probability: _toDouble(json['probability']),
    );
  }

  Map<String, dynamic> toJson() => {
        'taluka': taluka,
        'risk_level': riskLevel,
        'probability': probability,
      };
}

/// Combined backend flood-risk snapshot (GloFAS river telemetry + ML prediction).
class CombinedFloodRisk {
  const CombinedFloodRisk({
    this.riverTelemetry,
    this.mlPrediction,
    required this.fetchedAt,
    this.isCached = false,
  });

  final RiverTelemetry? riverTelemetry;
  final MlFloodPrediction? mlPrediction;
  final DateTime? fetchedAt;
  final bool isCached;

  bool get hasAnyData => riverTelemetry != null || mlPrediction != null;

  bool get hasVerifiedRiverData =>
      riverTelemetry != null && riverTelemetry!.hasDischargeMeasurement;

  /// True only when at least one genuine measurement (river discharge) or ML
  /// risk assessment exists. False for empty `UNAVAILABLE` telemetry shells.
  bool get hasReliableAssessment =>
      hasVerifiedRiverData || mlPrediction != null;

  /// True when observed river history points exist for Past 6 Hours or Past 7 Days.
  bool get hasHistoryData =>
      riverTelemetry != null &&
      (riverTelemetry!.historical6Hours.isNotEmpty ||
          riverTelemetry!.historical7Days.isNotEmpty ||
          riverTelemetry!.forecast7Days.any((d) => !d.isForecast));

  bool get isAiPredictionOnly =>
      !hasVerifiedRiverData && mlPrediction != null;

  String get sourceAttribution {
    if (hasVerifiedRiverData && mlPrediction != null) {
      return 'ECMWF GloFAS Telemetry • AI Risk Model';
    }
    if (hasVerifiedRiverData) {
      return 'Official GloFAS River Telemetry';
    }
    if (mlPrediction != null) {
      return 'AI Risk Prediction (River Gauge Unavailable)';
    }
    return 'River & Prediction Data Unavailable';
  }

  /// Maps exact backend status strings directly to [FloodRiskLevel]
  /// without arbitrary frontend heuristics. Never returns LOW RISK if
  /// essential data is unavailable.
  FloodRiskLevel get resolvedRiskLevel {
    if (!hasVerifiedRiverData && mlPrediction == null) {
      return FloodRiskLevel.insufficientData;
    }

    final riverStatus = hasVerifiedRiverData
        ? (riverTelemetry?.currentStatus ?? '')
        : '';
    final mlLevel = (mlPrediction?.riskLevel ?? '').toLowerCase();

    if (riverStatus == 'DANGER' || mlLevel == 'critical' || mlLevel == 'severe') {
      return FloodRiskLevel.critical;
    }
    if (mlLevel == 'high') {
      return FloodRiskLevel.high;
    }
    if (riverStatus == 'WARNING' || mlLevel == 'medium' || mlLevel == 'moderate') {
      return FloodRiskLevel.moderate;
    }
    if (hasVerifiedRiverData || mlLevel == 'low') {
      return FloodRiskLevel.low;
    }
    return FloodRiskLevel.insufficientData;
  }

  String get statusSummary {
    return switch (resolvedRiskLevel) {
      FloodRiskLevel.low => 'River flow within normal thresholds',
      FloodRiskLevel.moderate => 'Elevated river level or moderate flood watch',
      FloodRiskLevel.high => 'High flood likelihood in catchment',
      FloodRiskLevel.critical => 'Danger threshold exceeded in river basin',
      FloodRiskLevel.insufficientData =>
        'Essential river telemetry or flood prediction data is unavailable',
    };
  }

  CombinedFloodRisk copyWith({bool? isCached}) {
    return CombinedFloodRisk(
      riverTelemetry: riverTelemetry,
      mlPrediction: mlPrediction,
      fetchedAt: fetchedAt,
      isCached: isCached ?? this.isCached,
    );
  }

  factory CombinedFloodRisk.fromJson(
    Map<String, dynamic> json, {
    bool isCached = false,
  }) {
    final parsedFetchedAt = DateTime.tryParse(
      (json['fetched_at'] ?? '').toString(),
    );
    return CombinedFloodRisk(
      riverTelemetry: json['river_telemetry'] is Map<String, dynamic>
          ? RiverTelemetry.fromJson(
              json['river_telemetry'] as Map<String, dynamic>,
            )
          : null,
      mlPrediction: json['ml_prediction'] is Map<String, dynamic>
          ? MlFloodPrediction.fromJson(
              json['ml_prediction'] as Map<String, dynamic>,
            )
          : null,
      fetchedAt: isCached ? parsedFetchedAt : (parsedFetchedAt ?? DateTime.now()),
      isCached: isCached,
    );
  }

  Map<String, dynamic> toJson() => {
        if (riverTelemetry != null)
          'river_telemetry': riverTelemetry!.toJson(),
        if (mlPrediction != null) 'ml_prediction': mlPrediction!.toJson(),
        if (fetchedAt != null) 'fetched_at': fetchedAt!.toIso8601String(),
      };
}

double _toDouble(dynamic value, {double fallback = 0.0}) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
