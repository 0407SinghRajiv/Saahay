import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/alert_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Redesigned Active Disaster Alerts card matching the reference light red/pink
/// container with landscape thumbnail, active alert count badge, issuing
/// authority, timestamp, and View Details navigation.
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
    if (alertsState == DataLoadState.loading && alerts.isEmpty) {
      return _AlertStatusCard(
        backgroundColor: AppColors.surface,
        borderColor: AppColors.border,
        leading: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.primaryBlue,
          ),
        ),
        text: 'Checking active alerts in $taluka...',
      );
    }

    if (alertsState == DataLoadState.error) {
      return _AlertStatusCard(
        backgroundColor: AppColors.warningOrangeSoft,
        borderColor: AppColors.warningOrange.withValues(alpha: 0.3),
        leading: const Icon(
          Icons.warning_amber_rounded,
          size: 20,
          color: AppColors.warningOrange,
        ),
        text: 'Unable to load alerts',
        actionLabel: 'Retry',
        onAction: onRetry,
      );
    }

    if (alertsState == DataLoadState.loaded && alerts.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AlertStatusCard(
            backgroundColor: AppColors.safeGreenSoft.withValues(alpha: 0.6),
            borderColor: AppColors.safeGreen.withValues(alpha: 0.25),
            leading: const Icon(
              Icons.check_circle_outline_rounded,
              size: 20,
              color: AppColors.safeGreen,
            ),
            text: 'No active alerts in your area',
            trailingBadge: districtAlerts.isNotEmpty
                ? TextButton(
                    onPressed: onViewAll,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text('${districtAlerts.length} in District'),
                  )
                : null,
          ),
        ],
      );
    }

    if (alerts.isEmpty) {
      return _AlertStatusCard(
        backgroundColor: AppColors.surface,
        borderColor: AppColors.border,
        leading: const Icon(
          Icons.info_outline_rounded,
          size: 20,
          color: AppColors.textMuted,
        ),
        text: 'Tap retry to check alerts in $taluka',
        actionLabel: 'Retry',
        onAction: onRetry,
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.alertPinkBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.alertPinkBorder, width: 1.2),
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
                  color: AppColors.emergencyRed.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.warning_rounded,
                  size: 17,
                  color: AppColors.emergencyRed,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Active Alerts',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.primaryNavy,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              GestureDetector(
                onTap: onViewAll,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.emergencyRed.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${alerts.length} Active',
                    style: const TextStyle(
                      color: AppColors.emergencyRed,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...alerts.take(2).map(
                (alert) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ActiveAlertRow(
                    alert: alert,
                    onViewDetails: () => onViewAlertDetails(alert),
                  ),
                ),
              ),
          if (alerts.length > 2 || districtAlerts.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onViewAll,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.emergencyRed,
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.list_alt_rounded, size: 15),
                label: Text(
                  alerts.length > 2
                      ? 'View all ${alerts.length} alerts'
                      : '${districtAlerts.length} other alert${districtAlerts.length == 1 ? '' : 's'} in Ratnagiri District',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActiveAlertRow extends StatelessWidget {
  const _ActiveAlertRow({
    required this.alert,
    required this.onViewDetails,
  });

  final DisasterAlert alert;
  final VoidCallback onViewDetails;

  @override
  Widget build(BuildContext context) {
    final (severityLabel, sevColor, sevSoft) = switch (alert.severity) {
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

    return Material(
      color: Colors.white.withValues(alpha: 0.78),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onViewDetails,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 72,
                  height: 54,
                  child: Image.asset(
                    AppConstants.alertFloodThumbAssetPath,
                    fit: BoxFit.cover,
                    cacheWidth: 220,
                    errorBuilder: (_, _, _) => Container(
                      color: sevSoft,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.flood_rounded,
                        color: sevColor,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusBadge(
                          label: '$severityLabel • ${alert.disasterType}',
                          color: sevColor,
                          backgroundColor: sevSoft,
                          showDot: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      alert.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                    ),
                    if (alert.description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        alert.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 11.5,
                            ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 12,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${alert.issuedAtLabel} • ${alert.issuingAuthority} • ${alert.taluka}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.textMuted,
                                      fontSize: 10.5,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.emergencyRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View Details',
                      style: TextStyle(
                        color: AppColors.emergencyRed,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 14,
                      color: AppColors.emergencyRed,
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

class _AlertStatusCard extends StatelessWidget {
  const _AlertStatusCard({
    required this.leading,
    required this.text,
    required this.backgroundColor,
    required this.borderColor,
    this.actionLabel,
    this.onAction,
    this.trailingBadge,
  });

  final Widget leading;
  final String text;
  final Color backgroundColor;
  final Color borderColor;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailingBadge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          ?trailingBadge,
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
