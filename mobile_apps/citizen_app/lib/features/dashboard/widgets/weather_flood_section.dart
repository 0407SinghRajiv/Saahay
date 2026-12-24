import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/greeting_utils.dart';
import '../../../models/flood_risk_model.dart';
import '../../../models/weather_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';
import 'dashboard_illustrations.dart';

enum _TrendWindow { sixHours, sevenDay }

/// Redesigned Weather Hero Card + River Monitoring Card + River Level Trend Card
/// matching the SAHAAY reference dashboard while strictly rendering genuine
/// backend weather (`/weather/{taluka}`), GloFAS river telemetry
/// (`/river-telemetry/{taluka}`), and ML flood predictions (`/predict`).
class WeatherAndFloodSection extends StatefulWidget {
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
    this.riverHistoryState,
    this.riverHistoryError,
    this.isRiverDischargeCached = false,
    this.isOfflineSession = false,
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
  final DataLoadState? riverHistoryState;
  final String? riverHistoryError;
  final bool isRiverDischargeCached;
  final VoidCallback onRetryWeather;
  final VoidCallback onRetryFlood;
  final bool isOfflineSession;
  final VoidCallback? onConfigureServer;
  final DateTime Function()? clock;

  @override
  State<WeatherAndFloodSection> createState() => _WeatherAndFloodSectionState();
}

class _WeatherAndFloodSectionState extends State<WeatherAndFloodSection> {
  _TrendWindow _trendWindow = _TrendWindow.sevenDay;

  void _showRiverDetailsSheet(
    BuildContext context,
    CombinedFloodRisk risk,
    String taluka,
  ) {
    final river = risk.riverTelemetry;
    final ml = risk.mlPrediction;
    final level = risk.resolvedRiskLevel;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  FloodRiskShieldBadge(level: level, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          river != null && river.riverBasin.isNotEmpty
                              ? river.riverBasin
                              : '$taluka Basin',
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                color: AppColors.primaryNavy,
                              ),
                        ),
                        Text(
                          risk.sourceAttribution,
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DetailRow(
                      label: 'Resolved Status',
                      value: level.dashboardHeadline,
                    ),
                    if (river != null && river.hasDischargeMeasurement) ...[
                      _DetailRow(
                        label: 'Official River Flow',
                        value:
                            '${river.currentPeakDischargeM3s.toStringAsFixed(1)} m³/s (${river.currentLitersPerSec} L/s)',
                      ),
                      if (river.hasVerifiedThresholds)
                        _DetailRow(
                          label: 'Verified Thresholds',
                          value:
                              'Warning ${river.warningThresholdM3s.round()} m³/s • Danger ${river.dangerThresholdM3s.round()} m³/s',
                        ),
                      _DetailRow(
                        label: 'Telemetry Provider',
                        value: river.provider,
                      ),
                    ] else
                      const _DetailRow(
                        label: 'Official River Gauge',
                        value: 'Unavailable for this update',
                      ),
                    if (ml != null)
                      _DetailRow(
                        label: 'AI Flood Model',
                        value:
                            '${ml.riskLevel} (${ml.probability.toStringAsFixed(0)}% probability)',
                      ),
                  ],
                ),
              ),
              if (river != null && river.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  river.description,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasAnyTimeoutOrNetworkError =
        (widget.weatherState == DataLoadState.error && widget.weather == null) &&
            (widget.floodRiskState == DataLoadState.error &&
                (widget.floodRisk == null ||
                    !widget.floodRisk!.hasReliableAssessment));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WeatherHeroCard(
          taluka: widget.taluka,
          weatherState: widget.weatherState,
          weather: widget.weather,
          weatherError: widget.weatherError,
          riverTelemetry: widget.floodRisk?.riverTelemetry,
          isRiverDischargeCached:
              widget.isRiverDischargeCached || (widget.floodRisk?.isCached ?? false),
          isOfflineSession: widget.isOfflineSession,
          clock: widget.clock,
          onRetryWeather: widget.onRetryWeather,
        ),
        const SizedBox(height: 12),
        _FloodMonitoringCard(
          taluka: widget.taluka,
          floodRiskState: widget.floodRiskState,
          floodRisk: widget.floodRisk,
          floodRiskError: widget.floodRiskError,
          isOfflineSession: widget.isOfflineSession,
          clock: widget.clock,
          onRetryFlood: widget.onRetryFlood,
          onTapDetails: widget.floodRisk != null &&
                  widget.floodRisk!.hasReliableAssessment
              ? () => _showRiverDetailsSheet(
                    context,
                    widget.floodRisk!,
                    widget.taluka,
                  )
              : null,
        ),
        const SizedBox(height: 12),
        _RiverLevelTrendCard(
          taluka: widget.taluka,
          historyState: widget.riverHistoryState ?? widget.floodRiskState,
          historyError: widget.riverHistoryError,
          river: widget.floodRisk?.riverTelemetry,
          trendWindow: _trendWindow,
          onSelectWindow: (w) => setState(() => _trendWindow = w),
          onRetry: widget.onRetryFlood,
        ),
        if (widget.floodRisk?.riverTelemetry != null &&
            widget.floodRisk!.riverTelemetry!.forecastFutureDays.isNotEmpty) ...[
          const SizedBox(height: 12),
          _RiverForecastSection(
            river: widget.floodRisk!.riverTelemetry!,
          ),
        ],
        if (hasAnyTimeoutOrNetworkError && widget.onConfigureServer != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: widget.onConfigureServer,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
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
    );
  }
}

class _WeatherHeroCard extends StatelessWidget {
  const _WeatherHeroCard({
    required this.taluka,
    required this.weatherState,
    required this.weather,
    required this.weatherError,
    required this.riverTelemetry,
    required this.isRiverDischargeCached,
    required this.isOfflineSession,
    required this.onRetryWeather,
    this.clock,
  });

  final String taluka;
  final DataLoadState weatherState;
  final TalukaWeather? weather;
  final String? weatherError;
  final RiverTelemetry? riverTelemetry;
  final bool isRiverDischargeCached;
  final bool isOfflineSession;
  final VoidCallback onRetryWeather;
  final DateTime Function()? clock;

  String _conciseError(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Weather unavailable';
    final lower = raw.toLowerCase();
    if (lower.contains('timed out')) return 'Weather unavailable • Request timed out';
    if (lower.contains('reach') || lower.contains('connect')) {
      return 'Weather unavailable • Server unreachable';
    }
    return 'Weather unavailable';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.weatherBlueTop,
            AppColors.weatherBlueBottom,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x281976D2),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildWeatherBody(context),
            const SizedBox(height: 14),
            _RiverThresholdsStrip(
              riverTelemetry: riverTelemetry,
              isCached: isRiverDischargeCached,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherBody(BuildContext context) {
    if (weatherState == DataLoadState.loading && weather == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            SizedBox(width: 12),
            Flexible(
              child: Text(
                'Loading weather data...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (weather == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.cloud_off_outlined,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _conciseError(weatherError),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onRetryWeather,
              style: TextButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final data = weather!;
    final now = (clock ?? DateTime.now)();
    final explicitlyStale = data.isStale || data.weatherStatus == 'stale';
    final isStale = explicitlyStale || (!data.isCached && isDataStale(data.fetchedAt, now: now));
    final updatedLabel = formatUpdatedLabel(data.fetchedAt, now: now);
    final statusLabel = isOfflineSession
        ? 'OFFLINE'
        : (explicitlyStale
            ? 'STALE'
            : (data.isCached
                ? 'CACHED'
                : (isStale ? 'STALE' : 'LIVE')));
    final statusDotColor = (statusLabel == 'LIVE')
        ? const Color(0xFF4ADE80)
        : (statusLabel == 'CACHED'
            ? const Color(0xFF38BDF8)
            : const Color(0xFFFBBF24));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                updatedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: statusDotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        statusLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  key: const ValueKey('weather_manual_refresh_btn'),
                  onTap: weatherState == DataLoadState.loading
                      ? null
                      : onRetryWeather,
                  borderRadius: BorderRadius.circular(12),
                  child: Tooltip(
                    message: 'Refresh weather data',
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.refresh_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (isStale) ...[
          const SizedBox(height: 4),
          Text(
            'Weather feed stale — showing last successful reading.',
            style: TextStyle(
              color: const Color(0xFFFDE68A),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final isVeryNarrow = constraints.maxWidth < 330;
            final metricsRow = Row(
              children: [
                Expanded(
                  child: _HeroMetricColumn(
                    icon: Icons.water_drop_outlined,
                    label: 'Humidity',
                    value: '${data.humidityPercent.round()}%',
                  ),
                ),
                const _HeroVerticalDivider(),
                Expanded(
                  child: _HeroMetricColumn(
                    icon: Icons.air_rounded,
                    label: 'Wind Speed',
                    value: '${data.windSpeedKmh.round()} km/h',
                  ),
                ),
                const _HeroVerticalDivider(),
                Expanded(
                  child: _HeroMetricColumn(
                    icon: Icons.cloud_queue_rounded,
                    label: 'Precipitation',
                    value: '${data.rainfall24hMm.toStringAsFixed(1)} mm',
                  ),
                ),
              ],
            );

            final tempCluster = Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Weather3DIllustration(
                  rainfall24hMm: data.rainfall24hMm,
                  humidityPercent: data.humidityPercent,
                  size: isVeryNarrow ? 50 : 58,
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${data.temperatureC.toStringAsFixed(1)}°C',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: isVeryNarrow ? 26 : 30,
                          fontWeight: FontWeight.w700,
                          height: 1.05,
                          letterSpacing: -0.6,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        data.conditionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Feels like ${data.resolvedFeelsLikeC.round()}°C',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w400,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            if (isVeryNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tempCluster,
                  const SizedBox(height: 12),
                  metricsRow,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 5, child: tempCluster),
                const SizedBox(width: 8),
                Expanded(flex: 6, child: metricsRow),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _HeroVerticalDivider extends StatelessWidget {
  const _HeroVerticalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 38,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: Colors.white.withValues(alpha: 0.22),
    );
  }
}

class _HeroMetricColumn extends StatelessWidget {
  const _HeroMetricColumn({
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
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 17, color: Colors.white.withValues(alpha: 0.9)),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.82),
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _RiverThresholdsStrip extends StatelessWidget {
  const _RiverThresholdsStrip({
    required this.riverTelemetry,
    this.isCached = false,
  });

  final RiverTelemetry? riverTelemetry;
  final bool isCached;

  @override
  Widget build(BuildContext context) {
    final hasDischarge =
        riverTelemetry != null && riverTelemetry!.hasDischargeMeasurement;
    final hasThresholds =
        riverTelemetry != null && riverTelemetry!.hasVerifiedThresholds;

    final dischargeText = hasDischarge
        ? '${riverTelemetry!.currentPeakDischargeM3s.toStringAsFixed(1)} m³/s'
        : 'N/A';
    final warnText = hasThresholds
        ? '${riverTelemetry!.warningThresholdM3s.round()} m³/s'
        : 'Unverified';
    final dangerText = hasThresholds
        ? '${riverTelemetry!.dangerThresholdM3s.round()} m³/s'
        : 'Unverified';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ThresholdCell(
              icon: Icons.waves_rounded,
              iconColor: AppColors.primaryBlue,
              iconBg: AppColors.primaryBlueSoft,
              label: 'River Discharge',
              value: dischargeText,
            ),
          ),
          Container(
            width: 1,
            height: 28,
            color: AppColors.border,
            margin: const EdgeInsets.symmetric(horizontal: 6),
          ),
          Expanded(
            child: _ThresholdCell(
              icon: Icons.warning_amber_rounded,
              iconColor: AppColors.warningOrange,
              iconBg: AppColors.warningOrangeSoft,
              label: 'Warning Threshold',
              value: warnText,
            ),
          ),
          Container(
            width: 1,
            height: 28,
            color: AppColors.border,
            margin: const EdgeInsets.symmetric(horizontal: 6),
          ),
          Expanded(
            child: _ThresholdCell(
              icon: Icons.error_outline_rounded,
              iconColor: AppColors.emergencyRed,
              iconBg: AppColors.emergencyRedSoft,
              label: 'Danger Threshold',
              value: dangerText,
            ),
          ),
        ],
      ),
    );
  }
}

class _ThresholdCell extends StatelessWidget {
  const _ThresholdCell({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: iconColor),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppColors.primaryNavy,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FloodMonitoringCard extends StatelessWidget {
  const _FloodMonitoringCard({
    required this.taluka,
    required this.floodRiskState,
    required this.floodRisk,
    required this.floodRiskError,
    required this.isOfflineSession,
    required this.onRetryFlood,
    this.onTapDetails,
    this.clock,
  });

  final String taluka;
  final DataLoadState floodRiskState;
  final CombinedFloodRisk? floodRisk;
  final String? floodRiskError;
  final bool isOfflineSession;
  final VoidCallback onRetryFlood;
  final VoidCallback? onTapDetails;
  final DateTime Function()? clock;

  String _conciseError(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Flood risk unavailable';
    final lower = raw.toLowerCase();
    if (lower.contains('timed out')) {
      return 'Flood risk unavailable • Request timed out';
    }
    if (lower.contains('reach') || lower.contains('connect')) {
      return 'Flood risk unavailable • Server unreachable';
    }
    return 'Flood risk unavailable';
  }

  @override
  Widget build(BuildContext context) {
    if (floodRiskState == DataLoadState.loading && floodRisk == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
          boxShadow: const [
            BoxShadow(
              color: AppColors.cardShadow,
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primaryBlue,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Loading river & flood monitoring...',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (floodRisk == null || !floodRisk!.hasReliableAssessment) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.borderStrong),
        ),
        child: Row(
          children: [
            const FloodRiskShieldBadge(
              level: FloodRiskLevel.insufficientData,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'INSUFFICIENT DATA',
                    style: TextStyle(
                      color: AppColors.primaryNavy,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _conciseError(floodRiskError),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onRetryFlood,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final risk = floodRisk!;
    final level = risk.resolvedRiskLevel;
    final river = risk.riverTelemetry;
    final now = (clock ?? DateTime.now)();
    final timestamp = (!risk.isCached && risk.fetchedAt != null)
        ? risk.fetchedAt
        : (river?.lastUpdated ?? risk.fetchedAt);
    final isStale = risk.isCached || isDataStale(timestamp, now: now);
    final updatedLabel = formatUpdatedLabel(timestamp, now: now);

    final (
      bgColor,
      borderColor,
      accentColor,
    ) = switch (level) {
      FloodRiskLevel.low => (
          AppColors.safeGreenCardBg,
          AppColors.safeGreenCardBorder,
          AppColors.safeGreen,
        ),
      FloodRiskLevel.moderate => (
          AppColors.warningYellowSoft,
          const Color(0xFFFCD34D),
          AppColors.warningYellow,
        ),
      FloodRiskLevel.high => (
          AppColors.warningOrangeSoft,
          const Color(0xFFFDBA74),
          AppColors.warningOrange,
        ),
      FloodRiskLevel.critical => (
          AppColors.emergencyRedSoft,
          const Color(0xFFFCA5A5),
          AppColors.emergencyRed,
        ),
      FloodRiskLevel.insufficientData => (
          AppColors.surfaceSubtle,
          AppColors.borderStrong,
          AppColors.textSecondary,
        ),
    };

    // Never display fake LIVE status!
    final (liveLabel, liveColor, liveBg) = isOfflineSession
        ? ('Offline', AppColors.warningOrange, AppColors.warningOrangeSoft)
        : risk.isCached
            ? ('Cached', AppColors.warningOrange, AppColors.warningOrangeSoft)
            : isStale
                ? ('Stale', AppColors.warningOrange, AppColors.warningOrangeSoft)
                : risk.hasVerifiedRiverData
                    ? ('Live', AppColors.safeGreen, Colors.white)
                    : ('AI Estimate', AppColors.primaryBlue, Colors.white);

    final basinLabel = river != null && river.riverBasin.isNotEmpty
        ? river.riverBasin
        : '$taluka Basin';

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor, width: 1.2),
      ),
      child: InkWell(
        onTap: onTapDetails,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              FloodRiskShieldBadge(level: level, size: 42),
              const SizedBox(width: 12),
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      level.dashboardHeadline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      basinLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      risk.isAiPredictionOnly
                          ? 'AI Prediction (Gauge Unavailable)'
                          : 'Official GloFAS Telemetry',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 44,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: borderColor,
              ),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    StatusBadge(
                      label: liveLabel,
                      color: liveColor,
                      backgroundColor: liveBg,
                      showDot: true,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            updatedLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isStale
                                  ? AppColors.warningOrange
                                  : AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: onRetryFlood,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.refresh_rounded,
                              size: 14,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: accentColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RiverLevelTrendCard extends StatelessWidget {
  const _RiverLevelTrendCard({
    required this.taluka,
    required this.historyState,
    required this.historyError,
    required this.river,
    required this.trendWindow,
    required this.onSelectWindow,
    required this.onRetry,
  });

  final String taluka;
  final DataLoadState historyState;
  final String? historyError;
  final RiverTelemetry? river;
  final _TrendWindow trendWindow;
  final ValueChanged<_TrendWindow> onSelectWindow;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final obs6h = river?.historical6Hours ?? const <RiverObservationPoint>[];
    final hist7d = (river?.historical7Days.isNotEmpty ?? false)
        ? river!.historical7Days
        : (river?.forecast7Days.where((d) => !d.isForecast).toList() ??
            const <RiverForecastDay>[]);

    final points6h = obs6h
        .map(
          (o) => RiverForecastDay(
            date: o.timeLabel.isNotEmpty ? o.timeLabel : o.observedAt,
            dischargeMaxM3s: o.value,
            dischargeMeanM3s: o.value,
            status: o.status,
            isPeak: false,
            isObserved: true,
          ),
        )
        .toList();
    final labels6h = obs6h
        .map((o) => o.timeLabel.isNotEmpty ? o.timeLabel : o.observedAt)
        .toList();

    final is6h = trendWindow == _TrendWindow.sixHours;
    final activePoints = is6h ? points6h : hist7d;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlueSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  size: 17,
                  color: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'River Level Trend',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      is6h
                          ? 'Observed readings — Past 6 Hours'
                          : 'Observed history — Past 7 Days',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 10.5,
                            color: AppColors.textMuted,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TrendModeButton(
                  label: 'Past 6 Hours',
                  selected: is6h,
                  onTap: () => onSelectWindow(_TrendWindow.sixHours),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TrendModeButton(
                  label: 'Past 7 Days',
                  selected: !is6h,
                  onTap: () => onSelectWindow(_TrendWindow.sevenDay),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (historyState == DataLoadState.loading && river == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            )
          else if (activePoints.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.show_chart_rounded,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      historyState == DataLoadState.error
                          ? (is6h
                              ? 'Unable to load 6-hour river observations for $taluka.'
                              : 'Unable to load 7-day river observations for $taluka.')
                          : (is6h
                              ? 'No 6-hour river observations recorded yet for $taluka. Real readings populate without synthetic interpolation.'
                              : 'Historical 7-day river observations are currently unavailable for $taluka.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (historyState == DataLoadState.error)
                    TextButton(
                      onPressed: onRetry,
                      child: const Text('Retry'),
                    ),
                ],
              ),
            )
          else
            RiverTrendChartCanvas(
              points: activePoints,
              customLabels: is6h ? labels6h : null,
              warningThresholdM3s: river!.warningThresholdM3s,
              dangerThresholdM3s: river!.dangerThresholdM3s,
              showThresholds: river!.hasVerifiedThresholds,
            ),
        ],
      ),
    );
  }
}

class _TrendModeButton extends StatelessWidget {
  const _TrendModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryBlue : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.primaryBlue : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _RiverForecastSection extends StatelessWidget {
  const _RiverForecastSection({required this.river});

  final RiverTelemetry river;

  @override
  Widget build(BuildContext context) {
    final future = river.forecastFutureDays;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_graph_rounded,
                size: 16,
                color: AppColors.primaryBlue,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'River Forecast (Predicted)',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.primaryNavy,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlueSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'FORECAST',
                  style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: future.take(7).map((day) {
                final isDanger = day.status == 'DANGER';
                final isWarn = day.status == 'WARNING';
                return Container(
                  width: 72,
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDanger
                          ? AppColors.emergencyRed.withValues(alpha: 0.5)
                          : isWarn
                              ? AppColors.warningOrange.withValues(alpha: 0.5)
                              : AppColors.border,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        day.date.length >= 10 ? day.date.substring(5) : day.date,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        day.dischargeMaxM3s.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: isDanger
                              ? AppColors.emergencyRed
                              : isWarn
                                  ? AppColors.warningOrange
                                  : AppColors.primaryNavy,
                        ),
                      ),
                      const Text(
                        'm³/s est.',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
