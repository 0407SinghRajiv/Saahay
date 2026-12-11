import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/greeting_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/flood_risk_model.dart';
import '../../../models/weather_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Cohesive section presenting local weather telemetry (`/weather/{taluka}`)
/// alongside backend flood-risk & river telemetry (`/river-telemetry/{taluka}` + `/predict`).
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

  @override
  Widget build(BuildContext context) {
    final isWide = !ResponsiveUtils.isCompact(context);

    final weatherCard = _WeatherCard(
      taluka: taluka,
      state: weatherState,
      weather: weather,
      error: weatherError,
      onRetry: onRetryWeather,
    );

    final floodCard = _FloodRiskCard(
      taluka: taluka,
      state: floodRiskState,
      floodRisk: floodRisk,
      error: floodRiskError,
      onRetry: onRetryFlood,
    );

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: weatherCard),
          const SizedBox(width: 12),
          Expanded(child: floodCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        weatherCard,
        const SizedBox(height: 12),
        floodCard,
      ],
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({
    required this.taluka,
    required this.state,
    required this.weather,
    required this.error,
    required this.onRetry,
  });

  final String taluka;
  final DataLoadState state;
  final TalukaWeather? weather;
  final String? error;
  final VoidCallback onRetry;

  IconData _weatherIcon(TalukaWeather w) {
    if (w.rainfall24hMm >= 15.0) return Icons.thunderstorm_outlined;
    if (w.rainfall24hMm >= 0.5) return Icons.water_drop_outlined;
    if (w.humidityPercent >= 85.0) return Icons.cloud_outlined;
    return Icons.wb_sunny_outlined;
  }

  @override
  Widget build(BuildContext context) {
    if (state == DataLoadState.loading && weather == null) {
      return const _SectionLoadingCard(
        title: 'Local Weather',
        subtitle: 'Fetching weather data...',
      );
    }

    if (weather == null) {
      return _SectionUnavailableCard(
        icon: Icons.cloud_off_outlined,
        title: 'Weather unavailable',
        message: error ?? 'Connect to SAHAAY service to load live weather.',
        onRetry: onRetry,
      );
    }

    final data = weather!;
    final updatedText = data.isCached
        ? '${formatUpdatedLabel(data.fetchedAt)} • Cached'
        : formatUpdatedLabel(data.fetchedAt);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$taluka Weather',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    updatedText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlueSoft,
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                  ),
                  child: Icon(
                    _weatherIcon(data),
                    color: AppColors.primaryBlue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${data.temperatureC.toStringAsFixed(1)}°C',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              color: AppColors.primaryNavy,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.conditionLabel,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh weather',
                  onPressed: onRetry,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppTheme.radiusInner),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _WeatherStat(
                      icon: Icons.water_drop_outlined,
                      label: 'Humidity',
                      value: '${data.humidityPercent.round()}%',
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: AppColors.border,
                  ),
                  Expanded(
                    child: _WeatherStat(
                      icon: Icons.umbrella_outlined,
                      label: 'Rain (24h)',
                      value: '${data.rainfall24hMm.toStringAsFixed(1)} mm',
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: AppColors.border,
                  ),
                  Expanded(
                    child: _WeatherStat(
                      icon: Icons.air_rounded,
                      label: 'Wind',
                      value: '${data.windSpeedKmh.round()} km/h',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeatherStat extends StatelessWidget {
  const _WeatherStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: AppColors.textMuted),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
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
    );
  }
}

class _FloodRiskCard extends StatelessWidget {
  const _FloodRiskCard({
    required this.taluka,
    required this.state,
    required this.floodRisk,
    required this.error,
    required this.onRetry,
  });

  final String taluka;
  final DataLoadState state;
  final CombinedFloodRisk? floodRisk;
  final String? error;
  final VoidCallback onRetry;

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
    if (state == DataLoadState.loading && floodRisk == null) {
      return const _SectionLoadingCard(
        title: 'Flood Risk & River Watch',
        subtitle: 'Querying ECMWF GloFAS river telemetry...',
      );
    }

    if (floodRisk == null || !floodRisk!.hasAnyData) {
      return _SectionUnavailableCard(
        icon: Icons.waves_outlined,
        title: 'Flood risk unavailable',
        message: error ??
            'Backend river telemetry and flood prediction are currently unavailable.',
        onRetry: onRetry,
      );
    }

    final risk = floodRisk!;
    final level = risk.resolvedRiskLevel;
    final (color, softColor) = _colorsForRisk(level);
    final river = risk.riverTelemetry;
    final ml = risk.mlPrediction;
    final updatedLabel = risk.isCached
        ? '${formatUpdatedLabel(river?.lastUpdated ?? risk.fetchedAt)} • Cached'
        : formatUpdatedLabel(river?.lastUpdated ?? risk.fetchedAt);

    final gaugeRatio = river != null && river.dangerThresholdM3s > 0
        ? (river.currentPeakDischargeM3s / river.dangerThresholdM3s)
            .clamp(0.04, 1.0)
        : (ml != null ? (ml.probability / 100.0).clamp(0.04, 1.0) : 0.1);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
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
                        'Flood Risk Status',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppColors.primaryNavy,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        river != null && river.riverBasin.isNotEmpty
                            ? river.riverBasin
                            : '$taluka Catchment',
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
            const SizedBox(height: 16),
            if (river != null) ...[
              Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  Text(
                    river.currentPeakDischargeM3s.toStringAsFixed(1),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: AppColors.primaryNavy,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      'm³/s stream flow',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: gaugeRatio,
                minHeight: 8,
                backgroundColor: AppColors.surfaceSubtle,
                color: color,
              ),
            ),
            const SizedBox(height: 8),
            if (river != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Warn: ${river.warningThresholdM3s.round()} m³/s',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: AppColors.textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Danger: ${river.dangerThresholdM3s.round()} m³/s',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: AppColors.textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ),
                ],
              )
            else
              Text(
                risk.statusSummary,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    ml != null
                        ? 'Model probability: ${ml.probability.toStringAsFixed(0)}%'
                        : 'ECMWF GloFAS telemetry',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  updatedLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: AppColors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLoadingCard extends StatelessWidget {
  const _SectionLoadingCard({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionUnavailableCard extends StatelessWidget {
  const _SectionUnavailableCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              ),
              child: Icon(icon, size: 20, color: AppColors.textMuted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
