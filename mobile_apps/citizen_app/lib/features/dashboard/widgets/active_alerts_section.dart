import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/alert_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';

/// Active disaster alerts feed on the Citizen Home Dashboard (`/alerts/active`).
class ActiveAlertsSection extends StatelessWidget {
  const ActiveAlertsSection({
    super.key,
    required this.taluka,
    required this.alertsState,
    required this.alerts,
    required this.districtAlerts,
    required this.error,
    required this.onRetry,
    required this.onViewAll,
    required this.onViewAlertDetails,
  });

  final String taluka;
  final DataLoadState alertsState;
  final List<DisasterAlert> alerts;
  final List<DisasterAlert> districtAlerts;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onViewAll;
  final ValueChanged<DisasterAlert> onViewAlertDetails;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Active Alerts',
          actionLabel: 'View All',
          onActionTap: onViewAll,
        ),
        const SizedBox(height: 12),
        if (alertsState == DataLoadState.loading && alerts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Row(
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
                    child: Text('Checking active alerts for your area...'),
                  ),
                ],
              ),
            ),
          )
        else if (alertsState == DataLoadState.error)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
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
                      error ?? 'Unable to load active alerts.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: onRetry,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        else if (alerts.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.safeGreenSoft,
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusControl),
                    ),
                    child: const Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: AppColors.safeGreen,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No active alerts in your area.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...alerts.take(3).map(
                (alert) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _HomeAlertCard(
                    alert: alert,
                    onViewDetails: () => onViewAlertDetails(alert),
                  ),
                ),
              ),
        if (districtAlerts.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${districtAlerts.length} other active alert${districtAlerts.length == 1 ? '' : 's'} in Ratnagiri District',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Inspect'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _HomeAlertCard extends StatelessWidget {
  const _HomeAlertCard({
    required this.alert,
    required this.onViewDetails,
  });

  final DisasterAlert alert;
  final VoidCallback onViewDetails;

  @override
  Widget build(BuildContext context) {
    final (severityLabel, color, softColor) = switch (alert.severity) {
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

    return Card(
      child: InkWell(
        onTap: onViewDetails,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: StatusBadge(
                      label: '$severityLabel • ${alert.disasterType}',
                      color: color,
                      backgroundColor: softColor,
                      showDot: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    alert.issuedAtLabel,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                alert.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.primaryNavy,
                    ),
              ),
              if (alert.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  alert.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${alert.taluka} • ${alert.basin}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'View Details',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: AppColors.primaryBlue,
                          fontSize: 13,
                        ),
                  ),
                  const SizedBox(width: 2),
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
    );
  }
}
