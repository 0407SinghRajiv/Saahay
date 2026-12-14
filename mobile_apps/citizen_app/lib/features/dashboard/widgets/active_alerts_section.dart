import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/alert_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';

/// Compact Active Alerts section (`/alerts/active`) avoiding bulky empty or error cards.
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
          actionLabel: alerts.isNotEmpty || districtAlerts.isNotEmpty
              ? 'View All'
              : null,
          onActionTap: alerts.isNotEmpty || districtAlerts.isNotEmpty
              ? onViewAll
              : null,
        ),
        const SizedBox(height: 8),
        if (alertsState == DataLoadState.loading && alerts.isEmpty)
          _CompactAlertStrip(
            leading: const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primaryBlue,
              ),
            ),
            text: 'Checking active alerts in $taluka',
          )
        else if (alertsState == DataLoadState.error)
          _CompactAlertStrip(
            leading: const Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: AppColors.warningOrange,
            ),
            text: 'Unable to load alerts',
            actionLabel: 'Retry',
            onAction: onRetry,
          )
        else if (alertsState == DataLoadState.loaded && alerts.isEmpty)
          _CompactAlertStrip(
            backgroundColor: AppColors.safeGreenSoft.withValues(alpha: 0.45),
            borderColor: AppColors.safeGreen.withValues(alpha: 0.2),
            leading: const Icon(
              Icons.check_circle_outline_rounded,
              size: 18,
              color: AppColors.safeGreen,
            ),
            text: 'No active alerts in your area',
          )
        else if (alerts.isNotEmpty)
          ...alerts.take(3).map(
                (alert) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _CompactAlertBanner(
                    alert: alert,
                    onViewDetails: () => onViewAlertDetails(alert),
                  ),
                ),
              )
        else
          _CompactAlertStrip(
            leading: const Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.textMuted,
            ),
            text: 'Tap retry to check alerts in $taluka',
            actionLabel: 'Retry',
            onAction: onRetry,
          ),
        if (alertsState == DataLoadState.loaded &&
            districtAlerts.isNotEmpty) ...[
          const SizedBox(height: 8),
          _CompactAlertStrip(
            leading: const Icon(
              Icons.info_outline_rounded,
              size: 16,
              color: AppColors.textSecondary,
            ),
            text:
                '${districtAlerts.length} other active alert${districtAlerts.length == 1 ? '' : 's'} in Ratnagiri District',
            actionLabel: 'Inspect',
            onAction: onViewAll,
          ),
        ],
      ],
    );
  }
}

class _CompactAlertStrip extends StatelessWidget {
  const _CompactAlertStrip({
    required this.leading,
    required this.text,
    this.backgroundColor = AppColors.surface,
    this.borderColor = AppColors.border,
    this.actionLabel,
    this.onAction,
  });

  final Widget leading;
  final String text;
  final Color backgroundColor;
  final Color borderColor;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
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
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8),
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

class _CompactAlertBanner extends StatelessWidget {
  const _CompactAlertBanner({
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

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusInner),
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        onTap: onViewDetails,
        borderRadius: BorderRadius.circular(AppTheme.radiusInner),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(AppTheme.radiusInner),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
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
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.textMuted,
                                      fontSize: 11.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        alert.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppColors.primaryNavy,
                            ),
                      ),
                      if (alert.description.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          alert.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 8),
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
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'View Details',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: AppColors.primaryBlue,
                                  fontSize: 12.5,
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
            ],
          ),
        ),
      ),
    );
  }
}
