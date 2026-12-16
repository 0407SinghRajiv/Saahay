import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/authority_offline_banner.dart';
import '../../../widgets/command_status_badge.dart';
import '../../../widgets/kpi_metric_card.dart';
import '../../../widgets/sahaay_command_logo.dart';

/// Main Command Dashboard for the SAHAAY Authority App.
class AuthorityDashboardScreen extends StatelessWidget {
  const AuthorityDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();
    final columns = ResponsiveUtils.gridColumns(context, compact: 2, wide: 4);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const SahaayCommandLogo(size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('SAHAAY Command'),
                  Text(
                    provider.profile.jurisdiction,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Switch Jurisdiction',
            icon: const Icon(Icons.map_outlined),
            onSelected: provider.setJurisdiction,
            itemBuilder: (_) => AppConstants.jurisdictions
                .map((j) => PopupMenuItem(value: j, child: Text(j)))
                .toList(),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: provider.refreshCommandDashboard,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ResponsiveUtils.pagePadding(context),
            child: ResponsiveContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuthorityOfflineBanner(
                    networkStatus: provider.networkStatus,
                    isSyncing: provider.isSyncing,
                    pendingCount: provider.pendingSyncCount,
                    failedCount: provider.failedSyncCount,
                    lastSyncAt: provider.lastSyncAt,
                    isShowingCached: provider.isShowingCached,
                    onRetrySync: provider.syncPendingNow,
                  ),
                  _CommandHeaderBanner(
                    officerName: provider.profile.name,
                    role: provider.profile.role,
                    onPublishAlert: () =>
                        Navigator.of(context).pushNamed(AppRoutes.publishAlerts),
                  ),
                const SizedBox(height: 18),
                Text(
                  'Operational KPIs (Sample)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                GridView(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 148,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    KpiMetricCard(
                      title: 'Pending SOS',
                      value: '${provider.pendingSosCount}',
                      subtitle: 'Needs triage',
                      icon: Icons.sos_rounded,
                      accentColor: AppColors.emergencyRed,
                      onTap: () => provider.setTabIndex(2),
                    ),
                    KpiMetricCard(
                      title: 'Open Incidents',
                      value: '${provider.openIncidentsCount}',
                      subtitle: 'Field reports',
                      icon: Icons.report_problem_rounded,
                      accentColor: AppColors.warningOrange,
                      onTap: () => provider.setTabIndex(3),
                    ),
                    KpiMetricCard(
                      title: 'Available Beds',
                      value: '${provider.totalAvailableBeds}',
                      subtitle: 'Across safe zones',
                      icon: Icons.night_shelter_rounded,
                      accentColor: AppColors.safeGreen,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.safeZoneManagement),
                    ),
                    KpiMetricCard(
                      title: 'Rescue Units',
                      value: '${provider.rescueTeams.length}',
                      subtitle: 'NDRF / SDRF / Med',
                      icon: Icons.directions_boat_rounded,
                      accentColor: AppColors.primaryBlue,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.rescueOperations),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  'Command Modules',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                GridView(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 148,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _CommandModuleCard(
                      title: 'Live Monitoring',
                      subtitle: 'River gauges & AI risk',
                      icon: Icons.radar_rounded,
                      color: AppColors.primaryBlue,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.liveMonitoring),
                    ),
                    _CommandModuleCard(
                      title: 'SOS Requests',
                      subtitle: 'Triage distress queue',
                      icon: Icons.sos_rounded,
                      color: AppColors.emergencyRed,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.sosRequests),
                    ),
                    _CommandModuleCard(
                      title: 'Incident Mgmt',
                      subtitle: 'Assign & resolve',
                      icon: Icons.assignment_turned_in_rounded,
                      color: AppColors.warningOrange,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.incidentManagement),
                    ),
                    _CommandModuleCard(
                      title: 'Publish Alerts',
                      subtitle: 'Draft & broadcast',
                      icon: Icons.campaign_rounded,
                      color: AppColors.emergencyRed,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.publishAlerts),
                    ),
                    _CommandModuleCard(
                      title: 'Rescue Ops',
                      subtitle: 'Boats & task forces',
                      icon: Icons.health_and_safety_rounded,
                      color: AppColors.primaryNavy,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.rescueOperations),
                    ),
                    _CommandModuleCard(
                      title: 'Safe Zones',
                      subtitle: 'Capacity & status',
                      icon: Icons.home_work_rounded,
                      color: AppColors.safeGreen,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.safeZoneManagement),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

class _CommandHeaderBanner extends StatelessWidget {
  const _CommandHeaderBanner({
    required this.officerName,
    required this.role,
    required this.onPublishAlert,
  });

  final String officerName;
  final String role;
  final VoidCallback onPublishAlert;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryNavy, AppColors.navySurface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const CommandStatusBadge(
                label: 'COMMAND ONLINE • TEMPLATE',
                color: Colors.white,
                backgroundColor: AppColors.primaryBlue,
                icon: Icons.verified_user_rounded,
              ),
              Text(
                role.split(' ').first,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            officerName,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Monitor basin risk, verify citizen SOS alerts, and coordinate rescue deployments.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onPublishAlert,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.emergencyRed,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.campaign_rounded),
            label: const Text('Publish Disaster Alert'),
          ),
        ],
      ),
    );
  }
}

class _CommandModuleCard extends StatelessWidget {
  const _CommandModuleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
