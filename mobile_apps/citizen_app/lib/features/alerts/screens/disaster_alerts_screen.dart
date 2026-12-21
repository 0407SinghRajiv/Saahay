import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/alert_model.dart';
import '../../../models/citizen_notification_model.dart';
import '../../../models/incident_report_model.dart';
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
        provider.loadPublicMapIncidents();
      }
    });
  }

  Future<void> _submitCommunityResponse(
    BuildContext context,
    CitizenAppProvider provider,
    CitizenNotification notification,
    String voteType,
  ) async {
    try {
      await provider.markNotificationRead(notification.id);
      await provider.confirmPublicIncident(
        incidentId: notification.incidentId,
        voteType: voteType,
      );
      if (!context.mounted) return;
      final label = switch (voteType) {
        'confirm' => 'Confirmation recorded.',
        'cannot_confirm' => 'Response saved: Cannot Confirm.',
        'inaccurate' => 'Flagged as incorrect for review.',
        _ => 'Response saved.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
    } catch (err) {
      if (!context.mounted) return;
      final msg = err is StateError ? err.message.toString() : 'Unable to save response. Please retry.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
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
                    (notif) {
                      final inc = provider.findIncidentForNotification(notif);
                      final isOwn = inc != null && provider.isOwnIncident(inc);
                      final myVote = provider.myVoteForIncident(notif.incidentId);
                      final isSubmitting =
                          provider.isSubmittingVoteForIncident(notif.incidentId);
                      return _CommunityNotificationCard(
                        notification: notif,
                        incident: inc,
                        isOwnReport: isOwn,
                        myVote: myVote,
                        isSubmittingVote: isSubmitting,
                        confirmThreshold: provider.communityConfirmThreshold,
                        onTap: () =>
                            _openIncidentNotification(context, provider, notif),
                        onRespond: (voteType) => _submitCommunityResponse(
                          context,
                          provider,
                          notif,
                          voteType,
                        ),
                      );
                    },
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
    required this.onRespond,
    this.incident,
    this.isOwnReport = false,
    this.myVote,
    this.isSubmittingVote = false,
    this.confirmThreshold = IncidentReport.defaultCommunityConfirmThreshold,
  });

  final CitizenNotification notification;
  final IncidentReport? incident;
  final bool isOwnReport;
  final String? myVote;
  final bool isSubmittingVote;
  final int confirmThreshold;
  final VoidCallback onTap;
  final ValueChanged<String> onRespond;

  (String label, Color color, Color soft) _statusBadgeStyle() {
    final resolved = incident?.resolvedCommunityStatus ??
        (notification.isUnverifiedReport
            ? 'community_unverified'
            : 'officially_verified');
    return switch (resolved) {
      'officially_verified' => (
          'Officially Verified',
          AppColors.safeGreen,
          AppColors.safeGreenSoft,
        ),
      'community_confirmed' => (
          'Community Confirmed',
          AppColors.primaryBlue,
          AppColors.primaryBlueSoft,
        ),
      _ => (
          'Community Unverified',
          AppColors.warningOrange,
          AppColors.warningOrangeSoft,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isUnread = !notification.isRead;
    final (statusLabel, badgeColor, badgeSoft) = _statusBadgeStyle();
    final categoryLabel = (incident?.category.isNotEmpty == true)
        ? incident!.category
        : notification.incidentCategory;
    final descriptionText = (incident?.description.isNotEmpty == true)
        ? incident!.description
        : notification.message;
    final locationText = (incident?.locationNote.isNotEmpty == true)
        ? '${incident!.taluka} • ${incident!.locationNote}'
        : notification.taluka;
    final timeText = (incident?.reportedAtLabel.isNotEmpty == true)
        ? incident!.reportedAtLabel
        : notification.timeLabel;
    final photoUrl = incident?.photoSignedUrl ?? '';
    final confirmCount = incident?.confirmCount ?? 0;
    final cannotConfirmCount = incident?.cannotConfirmCount ?? 0;
    final inaccurateCount = incident?.inaccurateCount ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
                    label: statusLabel,
                    color: badgeColor,
                    backgroundColor: badgeSoft,
                    showDot: true,
                  ),
                  StatusBadge(
                    label: categoryLabel,
                    color: AppColors.primaryNavy,
                    backgroundColor: AppColors.surfaceSubtle,
                  ),
                  Text(
                    timeText,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                (incident?.title.isNotEmpty == true)
                    ? incident!.title
                    : notification.title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.primaryNavy,
                      fontWeight: isUnread ? FontWeight.w700 : FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 3),
              Text(
                locationText,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.w500,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                descriptionText,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
              ),
              if (photoUrl.isNotEmpty) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                  child: Image.network(
                    photoUrl,
                    height: 140,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _CountChip(
                    icon: Icons.thumb_up_alt_outlined,
                    label: 'Confirmed: $confirmCount/$confirmThreshold',
                    color: AppColors.safeGreen,
                  ),
                  _CountChip(
                    icon: Icons.help_outline_rounded,
                    label: 'Cannot Confirm: $cannotConfirmCount',
                    color: AppColors.textSecondary,
                  ),
                  _CountChip(
                    icon: Icons.flag_outlined,
                    label: 'Incorrect: $inaccurateCount',
                    color: AppColors.warningOrange,
                  ),
                ],
              ),
              if (isOwnReport) ...[
                const SizedBox(height: 8),
                Text(
                  'Your report — you cannot confirm or respond to your own incident.',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontStyle: FontStyle.italic,
                      ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ResponseButton(
                    label: 'Confirm Incident',
                    icon: Icons.thumb_up_alt_outlined,
                    selected: myVote == 'confirm',
                    disabled: isOwnReport || isSubmittingVote || myVote == 'confirm',
                    activeColor: AppColors.safeGreen,
                    onPressed: () => onRespond('confirm'),
                  ),
                  _ResponseButton(
                    label: 'Cannot Confirm',
                    icon: Icons.help_outline_rounded,
                    selected: myVote == 'cannot_confirm',
                    disabled: isOwnReport ||
                        isSubmittingVote ||
                        myVote == 'cannot_confirm',
                    activeColor: AppColors.primaryBlue,
                    onPressed: () => onRespond('cannot_confirm'),
                  ),
                  _ResponseButton(
                    label: 'Report as Incorrect',
                    icon: Icons.flag_outlined,
                    selected: myVote == 'inaccurate',
                    disabled:
                        isOwnReport || isSubmittingVote || myVote == 'inaccurate',
                    activeColor: AppColors.emergencyRed,
                    onPressed: () => onRespond('inaccurate'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onTap,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.location_on_outlined, size: 16),
                  label: Text(
                    notification.hasCoordinates
                        ? 'View on Map (${notification.latitude!.toStringAsFixed(4)}, ${notification.longitude!.toStringAsFixed(4)})'
                        : 'View on Map',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.primaryNavy,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
        ],
      ),
    );
  }
}

class _ResponseButton extends StatelessWidget {
  const _ResponseButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.disabled,
    required this.activeColor,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool disabled;
  final Color activeColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (selected) {
      return FilledButton.icon(
        onPressed: null,
        style: FilledButton.styleFrom(
          disabledBackgroundColor: activeColor.withValues(alpha: 0.16),
          disabledForegroundColor: activeColor,
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        icon: Icon(icon, size: 15),
        label: Text(label, style: const TextStyle(fontSize: 12)),
      );
    }
    return OutlinedButton.icon(
      onPressed: disabled ? null : onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12)),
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
