import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/greeting_utils.dart';
import '../../../models/flood_risk_model.dart';
import '../../../models/weather_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Unified, single-card Weather & Flood Watch dashboard section.
///
/// Combines local Open-Meteo weather (`/weather/{taluka}`) with backend
/// ECMWF GloFAS river telemetry (`/river-telemetry/{taluka}`) and ML flood
/// classification (`/predict`) without inventing metrics or hiding API errors.
class WeatherAndFloodSection extends StatelessWidget {
  const WeatherAndFloodSection({
    super.key,
    required this.taluka,
    required this.weatherState,
    required this.weather,
    required this.weatherError,
    required this.floodRiskState,
    required this.floodRisk,
    required this.floodRiskError,
    required this.onRetryWeather,
    required this.onRetryFlood,
    this.onConfigureServer,
    this.clock,
  });

  final String taluka;
  final DataLoadState weatherState;
  final TalukaWeather? weather;
  final String? weatherError;
  final DataLoadState floodRiskState;
  final CombinedFloodRisk? floodRisk;
  final String? floodRiskError;
  final VoidCallback onRetryWeather;
  final VoidCallback onRetryFlood;
  final VoidCallback? onConfigureServer;
  final DateTime Function()? clock;

  IconData _weatherIcon(TalukaWeather w) {
    if (w.rainfall24hMm >= 15.0) return Icons.thunderstorm_outlined;
    if (w.rainfall24hMm >= 0.5) return Icons.water_drop_outlined;
    if (w.humidityPercent >= 85.0) return Icons.cloud_outlined;
    return Icons.wb_sunny_outlined;
  }

  (Color color, Color softColor) _colorsForRisk(FloodRiskLevel level) {
    return switch (level) {
      FloodRiskLevel.low => (AppColors.safeGreen, AppColors.safeGreenSoft),
      FloodRiskLevel.moderate => (
          AppColors.warningYellow,
          AppColors.warningYellowSoft,
        ),
      FloodRiskLevel.high => (
          AppColors.warningOrange,
          AppColors.warningOrangeSoft,
        ),
      FloodRiskLevel.critical => (
          AppColors.emergencyRed,
          AppColors.emergencyRedSoft,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final hasAnyTimeoutOrNetworkError =
        (weatherState == DataLoadState.error && weather == null) ||
            (floodRiskState == DataLoadState.error &&
                (floodRisk == null || !floodRisk!.hasAnyData));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildWeatherSection(context),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            _buildFloodSection(context),
            if (hasAnyTimeoutOrNetworkError && onConfigureServer != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onConfigureServer,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.settings_ethernet_rounded, size: 16),
                  label: const Text(
                    'Server URL',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherSection(BuildContext context) {
    if (weatherState == DataLoadState.loading && weather == null) {
      return const _CompactInlineStatus(
        isLoading: true,
        text: 'Loading weather data...',
      );
    }

    if (weather == null) {
      return _CompactInlineStatus(
        icon: Icons.cloud_off_outlined,
        text: _conciseError(
          weatherError,
          fallback: 'Weather unavailable',
        ),
        actionLabel: 'Retry',
        onAction: onRetryWeather,
      );
    }

    final data = weather!;
    final now = (clock ?? DateTime.now)();
    final isStale = data.isCached || isDataStale(data.fetchedAt, now: now);
    final updatedLabel = formatUpdatedLabel(data.fetchedAt, now: now);
    final riverFlow = floodRisk?.riverTelemetry?.currentPeakDischargeM3s;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${data.temperatureC.toStringAsFixed(1)}°C',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontSize: 34,
                          height: 1.0,
                          letterSpacing: -0.6,
                          color: AppColors.primaryNavy,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    data.conditionLabel,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlueSoft,
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                  ),
                  child: Icon(
                    _weatherIcon(data),
                    color: AppColors.primaryBlue,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 8),
                _FreshnessTag(
                  isCached: data.isCached,
                  isStale: isStale,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          updatedLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isStale ? AppColors.warningOrange : AppColors.textMuted,
                fontSize: 12,
                fontWeight: isStale ? FontWeight.w500 : FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Divider(height: 1),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _CompactMetricCell(
                icon: Icons.water_drop_outlined,
                label: 'Humidity',
                value: '${data.humidityPercent.round()}%',
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _CompactMetricCell(
                icon: Icons.air_rounded,
                label: 'Wind Speed',
                value: '${data.windSpeedKmh.round()} km/h',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _CompactMetricCell(
                icon: Icons.umbrella_outlined,
                label: 'Precipitation (24h)',
                value: '${data.rainfall24hMm.toStringAsFixed(1)} mm',
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: riverFlow != null
                  ? _CompactMetricCell(
                      icon: Icons.waves_outlined,
                      label: 'River Discharge',
                      value: '${riverFlow.toStringAsFixed(1)} m³/s',
                    )
                  : _CompactMetricCell(
                      icon: Icons.schedule_outlined,
                      label: 'Observed',
                      value: _formatObservationClock(data.observationTime),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFloodSection(BuildContext context) {
    if (floodRiskState == DataLoadState.loading && floodRisk == null) {
      return const _CompactInlineStatus(
        isLoading: true,
        text: 'Loading flood-risk telemetry...',
      );
    }

    if (floodRisk == null || !floodRisk!.hasAnyData) {
      return _CompactInlineStatus(
        icon: Icons.waves_outlined,
        text: _conciseError(
          floodRiskError,
          fallback: 'Flood risk unavailable',
        ),
        actionLabel: 'Retry',
        onAction: onRetryFlood,
      );
    }

    final risk = floodRisk!;
    final level = risk.resolvedRiskLevel;
    final (color, softColor) = _colorsForRisk(level);
    final river = risk.riverTelemetry;
    final ml = risk.mlPrediction;
    final now = (clock ?? DateTime.now)();
    final timestamp = (!risk.isCached && risk.fetchedAt != null)
        ? risk.fetchedAt
        : (river?.lastUpdated ?? risk.fetchedAt);
    final isStale = risk.isCached || isDataStale(timestamp, now: now);
    final updatedLabel = formatUpdatedLabel(timestamp, now: now);
    final freshnessPrefix = risk.isCached
        ? 'Cached'
        : (isStale ? 'Stale' : 'Live');

    final gaugeRatio = river != null && river.dangerThresholdM3s > 0
        ? (river.currentPeakDischargeM3s / river.dangerThresholdM3s)
            .clamp(0.04, 1.0)
        : (ml != null ? (ml.probability / 100.0).clamp(0.04, 1.0) : 0.1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Flood Risk: ${level.label.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    river != null && river.riverBasin.isNotEmpty
                        ? river.riverBasin
                        : '$taluka Basin',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusBadge(
              label: '${level.label} Risk',
              color: color,
              backgroundColor: softColor,
              showDot: true,
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: gaugeRatio,
            minHeight: 8,
            backgroundColor: AppColors.surfaceSubtle,
            color: color,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              river != null
                  ? 'Warn ${river.warningThresholdM3s.round()} • Danger ${river.dangerThresholdM3s.round()} m³/s'
                  : (ml != null
                      ? 'Model probability: ${ml.probability.toStringAsFixed(0)}%'
                      : risk.statusSummary),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
            Text(
              '$freshnessPrefix • $updatedLabel',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: isStale
                        ? AppColors.warningOrange
                        : AppColors.textMuted,
                    fontWeight: isStale ? FontWeight.w500 : FontWeight.w400,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ],
        ),
      ],
    );
  }

  String _formatObservationClock(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Live';
    final match = RegExp(r'(\d{2}:\d{2})').firstMatch(trimmed);
    return match?.group(1) ?? trimmed;
  }

  String _conciseError(String? raw, {required String fallback}) {
    if (raw == null || raw.trim().isEmpty) return fallback;
    final lower = raw.toLowerCase();
    if (lower.contains('timed out')) return '$fallback • Request timed out';
    if (lower.contains('reach') || lower.contains('connect')) {
      return '$fallback • Server unreachable';
    }
    return fallback;
  }
}

class _FreshnessTag extends StatelessWidget {
  const _FreshnessTag({
    required this.isCached,
    required this.isStale,
  });

  final bool isCached;
  final bool isStale;

  @override
  Widget build(BuildContext context) {
    final (label, color, bgColor) = isCached
        ? ('Cached', AppColors.warningOrange, AppColors.warningOrangeSoft)
        : (isStale
            ? ('Stale', AppColors.warningOrange, AppColors.warningOrangeSoft)
            : ('Live', AppColors.safeGreen, AppColors.safeGreenSoft));

    return StatusBadge(
      label: label,
      color: color,
      backgroundColor: bgColor,
      showDot: true,
    );
  }
}

class _CompactMetricCell extends StatelessWidget {
  const _CompactMetricCell({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(AppTheme.radiusTag),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.primaryNavy,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactInlineStatus extends StatelessWidget {
  const _CompactInlineStatus({
    this.icon,
    required this.text,
    this.isLoading = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData? icon;
  final String text;
  final bool isLoading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (isLoading)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primaryBlue,
            ),
          )
        else
          Icon(
            icon ?? Icons.info_outline_rounded,
            size: 18,
            color: AppColors.textMuted,
          ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(actionLabel!),
          ),
      ],
    );
  }
}
