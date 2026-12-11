import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// Live Disaster Monitoring UI template (River Telemetry & AI Risk overview).
class LiveMonitoringScreen extends StatefulWidget {
  const LiveMonitoringScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<LiveMonitoringScreen> createState() => _LiveMonitoringScreenState();
}

class _LiveMonitoringScreenState extends State<LiveMonitoringScreen> {
  String _riskFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final basins = context.watch<AuthorityAppProvider>().basins.where((b) {
      if (_riskFilter == 'All') return true;
      return b.riskLevel.toLowerCase() == _riskFilter.toLowerCase();
    }).toList();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Live Disaster Monitoring'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlueSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.hub_rounded,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hydrological Telemetry & GIS Map Slot',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Template placeholder for live GloFAS streamflow, IMD weather, and AI risk feed.',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['All', 'Danger', 'Warning', 'Watch', 'Normal']
                        .map(
                          (filter) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(filter),
                              selected: _riskFilter == filter,
                              onSelected: (_) =>
                                  setState(() => _riskFilter = filter),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 14),
                ...basins.map((basin) {
                  final (color, soft) = switch (basin.riskLevel) {
                    'Danger' => (
                        AppColors.emergencyRed,
                        AppColors.emergencyRedSoft,
                      ),
                    'Warning' => (
                        AppColors.warningOrange,
                        AppColors.warningOrangeSoft,
                      ),
                    'Watch' => (
                        AppColors.primaryBlue,
                        AppColors.primaryBlueSoft,
                      ),
                    _ => (AppColors.safeGreen, AppColors.safeGreenSoft),
                  };

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  basin.taluka,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                CommandStatusBadge(
                                  label: basin.riskLevel.toUpperCase(),
                                  color: color,
                                  backgroundColor: soft,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              basin.riverBasin,
                              style: const TextStyle(
                                color: AppColors.primaryBlue,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Discharge: ${basin.dischargeLabel}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    '24h Rain: ${basin.rainfall24hLabel}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(basin.statusNote),
                          ],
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
    );
  }
}
