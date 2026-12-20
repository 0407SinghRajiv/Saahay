import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/alert_model.dart';
import '../../../models/citizen_notification_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/offline_sync_banner.dart';
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';

/// Disaster Alerts list for the SAHAAY Citizen App.
class DisasterAlertsScreen extends StatefulWidget {
  const DisasterAlertsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DisasterAlertsScreen> createState() => _DisasterAlertsScreenState();
}

class _DisasterAlertsScreenState extends State<DisasterAlertsScreen> {
  AlertSeverity? _selectedFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CitizenAppProvider>();
      provider.markAlertsAsRead();
      if (provider.enableAutoInit) {
        provider.loadNotifications();
      }
    });
  }

  Future<void> _openIncidentNotification(
    BuildContext context,
    CitizenAppProvider provider,
    CitizenNotification notification,
  ) async {
    await provider.markNotificationRead(notification.id);
    provider.focusIncidentOnMap(notification.incidentId, switchToMapTab: true);
    if (!context.mounted) return;
    if (!widget.embedded && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final allAlerts = provider.alerts;
    final communityNotifications = provider.notifications;
    final filteredAlerts = _selectedFilter == null
        ? allAlerts
        : allAlerts.where((a) => a.severity == _selectedFilter).toList();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Disaster Alerts'),
        actions: [
          IconButton(
            tooltip: 'Refresh alerts',
            onPressed: () {
              provider.loadAlerts(
                provider.selectedTaluka,
                force: true,
              );
              provider.loadNotifications(force: true);
            },
            icon: const Icon(
              Icons.refresh_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OfflineSyncBanner(
                  networkStatus: provider.networkStatus,
                  isSyncing: provider.isBackgroundSyncing,
                  pendingCount: provider.pendingSyncCount,
                  failedCount: provider.failedSyncCount,
                  lastSyncAt: provider.alertsSyncedAt ?? provider.lastSyncAt,
                  isShowingCachedData: provider.isAlertsCached,
                  onRetrySync: () {
                    provider.loadAlerts(
                      provider.selectedTaluka,
                      force: true,
                    );
                    provider.loadNotifications(force: true);
                  },
                ),
                SyncTimestampChip(
                  syncedAt: provider.alertsSyncedAt,
                  isCached: provider.isAlertsCached,
                  isSyncing: provider.alertsState == DataLoadState.loading,
                ),
                if (communityNotifications.isNotEmpty) ...[
                  SectionHeader(
                    title:
                        'Local Incident Alerts (${provider.unreadNotificationCount} unread)',
                    actionLabel: 'Refresh',
                    onActionTap: () => provider.loadNotifications(force: true),
                  ),
                  const SizedBox(height: 8),
                  ...communityNotifications.map(
                    (notif) => _CommunityNotificationCard(
                      notification: notif,
                      onTap: () =>
                          _openIncidentNotification(context, provider, notif),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text('All (${allAlerts.length})'),
                        selected: _selectedFilter == null,
                        onSelected: (_) => setState(() => _selectedFilter = null),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Critical'),
                        selected: _selectedFilter == AlertSeverity.critical,
                        onSelected: (_) => setState(
                          () => _selectedFilter = AlertSeverity.critical,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Warning'),
                        selected: _selectedFilter == AlertSeverity.warning,
                        onSelected: (_) => setState(
                          () => _selectedFilter = AlertSeverity.warning,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Advisory'),
                        selected: _selectedFilter == AlertSeverity.advisory,
                        onSelected: (_) => setState(
                          () => _selectedFilter = AlertSeverity.advisory,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (provider.alertsState == DataLoadState.loading &&
                    allAlerts.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else if (provider.alertsState == DataLoadState.error &&
                    allAlerts.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 20,
                            color: AppColors.warningOrange,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Unable to load alerts',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: AppColors.primaryNavy,
                                    fontWeight: FontWeight.w500,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => provider.loadAlerts(
                              provider.selectedTaluka,
                              force: true,
                            ),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (filteredAlerts.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 28,
                            color: AppColors.safeGreen,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _selectedFilter == null
                                ? 'No active alerts in your area'
                                : 'No alerts matching this severity filter',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...filteredAlerts.map((alert) => _AlertCard(alert: alert)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommunityNotificationCard extends StatelessWidget {
  const _CommunityNotificationCard({
    required this.notification,
    required this.onTap,
  });

  final CitizenNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isUnread = !notification.isRead;
    final badgeColor = notification.isUnverifiedReport
        ? AppColors.warningOrange
        : AppColors.emergencyRed;
    final badgeSoft = notification.isUnverifiedReport
        ? AppColors.warningOrangeSoft
        : AppColors.emergencyRedSoft;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          side: BorderSide(
            color: isUnread
                ? badgeColor.withValues(alpha: 0.45)
                : AppColors.border,
            width: isUnread ? 1.4 : 1.0,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      label: notification.isUnverifiedReport
                          ? 'Citizen Report • Unverified'
                          : 'Verified Incident',
                      color: badgeColor,
                      backgroundColor: badgeSoft,
                      showDot: isUnread,
                    ),
                    StatusBadge(
                      label: notification.taluka,
                      color: AppColors.primaryBlue,
                      backgroundColor: AppColors.primaryBlueSoft,
                    ),
                    Text(
                      notification.timeLabel,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  notification.title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.primaryNavy,
                        fontWeight: isUnread ? FontWeight.w700 : FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  notification.message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: AppColors.primaryBlue,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        notification.hasCoordinates
                            ? 'View exact marker (${notification.latitude!.toStringAsFixed(4)}, ${notification.longitude!.toStringAsFixed(4)})'
                            : 'Open on Disaster Map',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: AppColors.primaryBlue,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: AppColors.primaryBlue,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert});

  final DisasterAlert alert;

  @override
  Widget build(BuildContext context) {
    final (label, color, softColor) = switch (alert.severity) {
      AlertSeverity.critical => (
          'Critical',
          AppColors.emergencyRed,
          AppColors.emergencyRedSoft,
        ),
      AlertSeverity.warning => (
          'Warning',
          AppColors.warningOrange,
          AppColors.warningOrangeSoft,
        ),
      AlertSeverity.advisory => (
          'Advisory',
          AppColors.primaryBlue,
          AppColors.primaryBlueSoft,
        ),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      label: label,
                      color: color,
                      backgroundColor: softColor,
                      showDot: true,
                    ),
                    Text(
                      alert.issuedAtLabel,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                alert.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.primaryNavy,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                '${alert.taluka} • ${alert.basin}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.w500,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                alert.description,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        alert.guidance,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.primaryNavy,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
