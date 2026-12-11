import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';

/// District-wide Ratnagiri risk & river basin explorer powered by `/all-talukas`.
class DisasterMapScreen extends StatefulWidget {
  const DisasterMapScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DisasterMapScreen> createState() => _DisasterMapScreenState();
}

class _DisasterMapScreenState extends State<DisasterMapScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CitizenAppProvider>();
      if (provider.mapOverviewState == DataLoadState.idle) {
        provider.loadMapOverview();
      }
    });
  }

  (Color color, Color soft) _riskColors(String riskLevel) {
    return switch (riskLevel.toLowerCase()) {
      'high' => (AppColors.warningOrange, AppColors.warningOrangeSoft),
      'critical' => (AppColors.emergencyRed, AppColors.emergencyRedSoft),
      'medium' || 'moderate' => (
          AppColors.warningYellow,
          AppColors.warningYellowSoft,
        ),
      _ => (AppColors.safeGreen, AppColors.safeGreenSoft),
    };
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final selected = GeoUtils.findTaluka(provider.selectedTaluka);
    final overviews = provider.talukaOverviews;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Disaster Map'),
        actions: [
          IconButton(
            tooltip: 'Refresh District Telemetry',
            onPressed: () => provider.loadMapOverview(force: true),
            icon: const Icon(
              Icons.refresh_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => provider.loadMapOverview(force: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ResponsiveUtils.pagePadding(context),
            child: ResponsiveContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryBlueSoft,
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.radiusControl,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.public_outlined,
                                  size: 20,
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Ratnagiri District • ${selected.name}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: AppColors.primaryNavy,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${selected.riverBasin} (${selected.lat.toStringAsFixed(2)}°N, ${selected.long.toStringAsFixed(2)}°E)',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => provider.setTabIndex(3),
                                icon: const Icon(
                                  Icons.shield_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  'Safe Zones (${provider.safeZones.length})',
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () => provider.setTabIndex(0),
                                icon: const Icon(
                                  Icons.dashboard_outlined,
                                  size: 18,
                                ),
                                label: const Text('Open Taluka Dashboard'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: 'Monitored Talukas & River Basins',
                    actionLabel:
                        provider.mapOverviewState == DataLoadState.loading
                            ? 'Syncing...'
                            : 'Refresh',
                    onActionTap: () => provider.loadMapOverview(force: true),
                  ),
                  const SizedBox(height: 12),
                  if (provider.mapOverviewState == DataLoadState.error)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_off_outlined,
                                size: 20,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  provider.mapOverviewError ??
                                      'District telemetry unavailable. Tap a taluka to inspect locally.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    provider.loadMapOverview(force: true),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ...GeoUtils.talukas.map((taluka) {
                    final overview = overviews[taluka.name];
                    final isCurrent = taluka.name.toLowerCase() ==
                        provider.selectedTaluka.toLowerCase();
                    final riskLabel = overview?.risk.riskLevel;
                    final (badgeColor, badgeSoft) =
                        _riskColors(riskLabel ?? 'Low');

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusCard),
                          side: BorderSide(
                            color: isCurrent
                                ? AppColors.primaryBlue
                                : AppColors.border,
                            width: isCurrent ? 1.5 : 1,
                          ),
                        ),
                        child: InkWell(
                          onTap: () => provider.setSelectedTaluka(taluka.name),
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusCard),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            taluka.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  color: AppColors.primaryNavy,
                                                ),
                                          ),
                                          if (isCurrent) ...[
                                            const SizedBox(width: 8),
                                            const StatusBadge(
                                              label: 'Selected',
                                              color: AppColors.primaryBlue,
                                              backgroundColor:
                                                  AppColors.primaryBlueSoft,
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        taluka.riverBasin,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      if (overview != null) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          '${overview.weather.temperatureC.toStringAsFixed(1)}°C • '
                                          '${overview.weather.rainfall24hMm.toStringAsFixed(1)} mm rain • '
                                          '${overview.weather.humidityPercent.round()}% humidity',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: AppColors.textSecondary,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                if (riskLabel != null)
                                  StatusBadge(
                                    label: '$riskLabel Risk',
                                    color: badgeColor,
                                    backgroundColor: badgeSoft,
                                    showDot: true,
                                  )
                                else
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 20,
                                    color: AppColors.textMuted,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
