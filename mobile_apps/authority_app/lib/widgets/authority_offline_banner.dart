import 'package:flutter/material.dart';

import '../core/offline/authority_connectivity_service.dart';
import '../core/theme/app_colors.dart';

class AuthorityOfflineBanner extends StatelessWidget {
  const AuthorityOfflineBanner({
    super.key,
    required this.networkStatus,
    required this.isSyncing,
    required this.pendingCount,
    required this.failedCount,
    this.lastSyncAt,
    this.isShowingCached = false,
    this.onRetrySync,
  });

  final AuthorityNetworkStatus networkStatus;
  final bool isSyncing;
  final int pendingCount;
  final int failedCount;
  final DateTime? lastSyncAt;
  final bool isShowingCached;
  final VoidCallback? onRetrySync;

  String _formatSyncAge(DateTime? ts) {
    if (ts == null) return 'Not yet synced';
    final diff = DateTime.now().difference(ts);
    if (diff.inSeconds < 45) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final isOffline = networkStatus == AuthorityNetworkStatus.offline;
    final isReconnecting = networkStatus == AuthorityNetworkStatus.reconnecting;
    final hasQueue = pendingCount > 0 || failedCount > 0;

    if (!isOffline &&
        !isReconnecting &&
        !isSyncing &&
        !hasQueue &&
        !isShowingCached) {
      return const SizedBox.shrink();
    }

    final Color bg;
    final Color accent;
    final IconData icon;
    final String headline;

    if (isOffline) {
      bg = AppColors.warningOrangeSoft;
      accent = AppColors.warningOrange;
      icon = Icons.cloud_off_rounded;
      headline = hasQueue
          ? 'Offline mode • $pendingCount command${pendingCount == 1 ? '' : 's'} queued'
          : 'Offline mode • Cached command data';
    } else if (failedCount > 0) {
      bg = AppColors.emergencyRedSoft;
      accent = AppColors.emergencyRed;
      icon = Icons.sync_problem_rounded;
      headline =
          '$failedCount command${failedCount == 1 ? '' : 's'} failed to sync';
    } else if (isReconnecting) {
      bg = AppColors.primaryBlueSoft;
      accent = AppColors.primaryBlue;
      icon = Icons.sync_rounded;
      headline = 'Reconnecting to Command Server...';
    } else if (isSyncing) {
      bg = AppColors.primaryBlueSoft;
      accent = AppColors.primaryBlue;
      icon = Icons.cloud_sync_outlined;
      headline = pendingCount > 0
          ? 'Syncing $pendingCount pending command${pendingCount == 1 ? '' : 's'}...'
          : 'Refreshing command telemetry...';
    } else if (pendingCount > 0) {
      bg = AppColors.warningOrangeSoft;
      accent = AppColors.warningOrange;
      icon = Icons.schedule_send_outlined;
      headline =
          '$pendingCount command${pendingCount == 1 ? '' : 's'} waiting to sync';
    } else {
      bg = AppColors.surfaceSubtle;
      accent = AppColors.textSecondary;
      icon = Icons.cached_rounded;
      headline = 'Showing cached command snapshot';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            if (isSyncing)
              SizedBox(
                width: 14,
                height: 14,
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
                  Text(
                    'Last sync: ${_formatSyncAge(lastSyncAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
            if (onRetrySync != null && !isSyncing)
              TextButton(
                onPressed: onRetrySync,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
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
