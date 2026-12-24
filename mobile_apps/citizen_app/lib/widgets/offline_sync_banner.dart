import 'package:flutter/material.dart';

import '../core/offline/connectivity_service.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/greeting_utils.dart';

/// Subtle, non-blocking connectivity & offline-queue indicator.
///
/// Stays completely hidden during normal operation, routine background sync,
/// and transient backend wake-up probes. Only renders when:
/// - the device is genuinely offline,
/// - offline SOS / incident / lost-found items are queued or failed to sync, or
/// - the backend is confirmed unavailable after wake-up retries are exhausted.
class OfflineSyncBanner extends StatelessWidget {
  const OfflineSyncBanner({
    super.key,
    required this.networkStatus,
    required this.isSyncing,
    required this.pendingCount,
    required this.failedCount,
    this.backendAvailability,
    this.lastSyncAt,
    this.isShowingCachedData = false,
    this.onRetrySync,
  });

  final NetworkStatus networkStatus;
  final bool isSyncing;
  final int pendingCount;
  final int failedCount;
  final BackendAvailability? backendAvailability;
  final DateTime? lastSyncAt;
  final bool isShowingCachedData;
  final VoidCallback? onRetrySync;

  @override
  Widget build(BuildContext context) {
    final isOffline = networkStatus == NetworkStatus.offline;
    final isBackendUnavailable =
        backendAvailability == BackendAvailability.unavailable;
    final hasQueue = pendingCount > 0 || failedCount > 0;
    final showUnavailableBanner = !isOffline &&
        !hasQueue &&
        isBackendUnavailable &&
        networkStatus == NetworkStatus.reconnecting;

    // Never interrupt citizens with a global "Reconnecting to SAHAAY..." banner,
    // routine background-sync spinners, or redundant "Showing cached data" bars.
    if (!isOffline && !hasQueue && !showUnavailableBanner) {
      return const SizedBox.shrink();
    }

    final Color bg;
    final Color border;
    final Color accent;
    final IconData icon;
    final String headline;
    final bool showSpinner = isSyncing && hasQueue && !isOffline;

    if (isOffline) {
      bg = AppColors.warningOrangeSoft;
      border = AppColors.warningOrange.withValues(alpha: 0.35);
      accent = AppColors.warningOrange;
      icon = Icons.cloud_off_rounded;
      headline = hasQueue
          ? 'Offline mode • $pendingCount queued for auto-sync'
          : 'Offline mode • Showing cached data';
    } else if (failedCount > 0) {
      bg = AppColors.emergencyRedSoft;
      border = AppColors.emergencyRed.withValues(alpha: 0.35);
      accent = AppColors.emergencyRed;
      icon = Icons.sync_problem_rounded;
      headline =
          '$failedCount pending item${failedCount == 1 ? '' : 's'} failed to sync';
    } else if (isSyncing && pendingCount > 0) {
      bg = AppColors.primaryBlueSoft;
      border = AppColors.primaryBlue.withValues(alpha: 0.3);
      accent = AppColors.primaryBlue;
      icon = Icons.cloud_sync_outlined;
      headline =
          'Syncing $pendingCount pending item${pendingCount == 1 ? '' : 's'}...';
    } else if (pendingCount > 0) {
      bg = AppColors.warningOrangeSoft;
      border = AppColors.warningOrange.withValues(alpha: 0.3);
      accent = AppColors.warningOrange;
      icon = Icons.schedule_send_outlined;
      headline =
          '$pendingCount offline item${pendingCount == 1 ? '' : 's'} waiting to sync';
    } else {
      bg = AppColors.surfaceSubtle;
      border = AppColors.border;
      accent = AppColors.textSecondary;
      icon = Icons.cloud_queue_rounded;
      headline = 'Server temporarily unavailable • Cached data';
    }

    final rawSyncLabel =
        lastSyncAt != null ? formatUpdatedLabel(lastSyncAt) : null;
    final syncLabel = (rawSyncLabel != null &&
            (!showUnavailableBanner || !rawSyncLabel.contains('just now')))
        ? 'Last sync: ${rawSyncLabel.replaceFirst('Updated ', '')}'
        : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            if (showSpinner)
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: accent,
                ),
              )
            else
              Icon(icon, size: 17, color: accent),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.primaryNavy,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  if (syncLabel != null)
                    Text(
                      syncLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                ],
              ),
            ),
            if (onRetrySync != null && !showSpinner)
              TextButton(
                onPressed: onRetrySync,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(failedCount > 0 ? 'Retry' : 'Sync'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Compact pill showing cache freshness timestamp on individual screens.
class SyncTimestampChip extends StatelessWidget {
  const SyncTimestampChip({
    super.key,
    required this.syncedAt,
    required this.isCached,
    this.isSyncing = false,
  });

  final DateTime? syncedAt;
  final bool isCached;
  final bool isSyncing;

  @override
  Widget build(BuildContext context) {
    if (syncedAt == null && !isCached && !isSyncing) {
      return const SizedBox.shrink();
    }
    final label = isSyncing
        ? 'Syncing...'
        : (isCached
            ? 'Cached • ${formatUpdatedLabel(syncedAt).replaceFirst('Updated ', '')}'
            : formatUpdatedLabel(syncedAt));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(
            isCached ? Icons.offline_pin_outlined : Icons.check_circle_outline,
            size: 14,
            color: isCached ? AppColors.warningOrange : AppColors.safeGreen,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: isCached
                        ? AppColors.warningOrange
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
