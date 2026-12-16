import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/offline/sync_queue_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/offline_sync_banner.dart';
import '../../../widgets/status_badge.dart';

/// Emergency SOS interface for the SAHAAY Citizen App.
///
/// Connects to the real backend `POST /sos` workflow via
/// [CitizenAppProvider.submitSosEmergency], requires explicit user confirmation,
/// captures GPS coordinates with permission handling, and strictly reports
/// pending, delivered, or failed status from actual backend responses.
class SosEmergencyScreen extends StatefulWidget {
  const SosEmergencyScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<SosEmergencyScreen> createState() => _SosEmergencyScreenState();
}

class _SosEmergencyScreenState extends State<SosEmergencyScreen> {
  final _notesController = TextEditingController();
  String _selectedType = 'Flood / Water Trapped';
  int _peopleCount = 2;

  static const List<String> _emergencyTypes = [
    'Flood / Water Trapped',
    'Medical Emergency',
    'Evacuation Needed',
    'Building / Road Collapse',
  ];

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _dialHelpline(String number) async {
    final cleaned = number.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final launched = await launchUrl(Uri(scheme: 'tel', path: cleaned));
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dial $number from your phone app')),
      );
    }
  }

  Future<void> _confirmAndSendSos(CitizenAppProvider provider) async {
    if (provider.sosDeliveryStatus == SosDeliveryStatus.sending) return;

    final taluka = provider.selectedTaluka;
    final eocLabel = provider.isRatnagiriDistrict
        ? '$taluka / District EOC'
        : 'Emergency Operations Center';
    final notes = _notesController.text.trim();
    final locationDisplay = provider.locationLabel?.isNotEmpty == true
        ? provider.locationLabel!
        : '$taluka, Maharashtra';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.sos_rounded,
              color: AppColors.emergencyRed,
              size: 22,
            ),
            const SizedBox(width: 8),
            const Expanded(child: Text('Confirm Emergency SOS')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This will capture your live GPS coordinates and transmit a critical rescue request to the $eocLabel.',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              _ConfirmDetailRow(label: 'Category', value: _selectedType),
              _ConfirmDetailRow(label: 'People', value: '$_peopleCount'),
              _ConfirmDetailRow(label: 'Area', value: locationDisplay),
              if (notes.isNotEmpty)
                _ConfirmDetailRow(label: 'Notes', value: notes),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.emergencyRed,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.send_rounded, size: 16),
            label: const Text('Confirm & Send SOS'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    await provider.submitSosEmergency(
      emergencyType: _selectedType,
      peopleCount: _peopleCount,
      notes: notes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final taluka = provider.selectedTaluka;
    final helplines = provider.jurisdictionHelplines;
    final sosStatus = provider.sosDeliveryStatus;
    final isSending = sosStatus == SosDeliveryStatus.sending;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Emergency SOS'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OfflineSyncBanner(
                  networkStatus: provider.networkStatus,
                  isSyncing: provider.isBackgroundSyncing,
                  pendingCount: provider.pendingSyncCount,
                  failedCount: provider.failedSyncCount,
                  lastSyncAt: provider.lastSyncAt,
                  onRetrySync: provider.syncPendingNow,
                ),
                _SosStatusBanner(
                  status: sosStatus,
                  sosId: provider.lastSosId,
                  locationSummary: provider.lastSosLocationSummary,
                  errorMessage: provider.lastSosError,
                  onRetry: () => provider.pendingSosOps.isNotEmpty
                      ? provider.syncPendingNow()
                      : _confirmAndSendSos(provider),
                  onCallEmergency: () => _dialHelpline('112'),
                ),
                if (provider.pendingSosOps.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...provider.pendingSosOps.map(
                    (op) => _QueuedSosCard(
                      op: op,
                      onRetry: () => provider.retryQueuedOperation(op.requestId),
                      onCancel: () =>
                          provider.removeQueuedOperation(op.requestId),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        StatusBadge(
                          label: isSending
                              ? 'Capturing GPS & sending SOS...'
                              : 'Emergency distress beacon',
                          color: AppColors.emergencyRed,
                          backgroundColor: AppColors.emergencyRedSoft,
                          showDot: true,
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.emergencyRedSoft,
                            border: Border.all(
                              color: AppColors.emergencyRed
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: FilledButton(
                            onPressed: isSending
                                ? null
                                : () => _confirmAndSendSos(provider),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.emergencyRed,
                              disabledBackgroundColor:
                                  AppColors.emergencyRed.withValues(alpha: 0.65),
                              foregroundColor: Colors.white,
                              fixedSize: const Size(144, 144),
                              minimumSize: const Size(144, 144),
                              padding: EdgeInsets.zero,
                              shape: const CircleBorder(),
                              elevation: 0,
                            ),
                            child: isSending
                                ? const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 34,
                                        height: 34,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 3,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(height: 10),
                                      Text(
                                        'Sending...',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  )
                                : const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.sos_rounded,
                                        color: Colors.white,
                                        size: 48,
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Send SOS',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Target jurisdiction: $taluka Taluka',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: AppColors.primaryNavy,
                                    fontWeight: FontWeight.w500,
                                  ),
                        ),
                        if (provider.currentLat != null &&
                            provider.currentLong != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'GPS ready: ${provider.currentLat!.toStringAsFixed(4)}°N, ${provider.currentLong!.toStringAsFixed(4)}°E',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Situation details',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _emergencyTypes
                              .map(
                                (type) => ChoiceChip(
                                  label: Text(type),
                                  selected: _selectedType == type,
                                  onSelected: (_) =>
                                      setState(() => _selectedType = type),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Text(
                                'People needing assistance',
                                style: TextStyle(
                                  color: AppColors.primaryNavy,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton.outlined(
                                  constraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                  onPressed: _peopleCount > 1
                                      ? () => setState(() => _peopleCount--)
                                      : null,
                                  icon: const Icon(Icons.remove, size: 18),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    '$_peopleCount',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                ),
                                IconButton.outlined(
                                  constraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                  onPressed: () =>
                                      setState(() => _peopleCount++),
                                  icon: const Icon(Icons.add, size: 18),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _notesController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Landmark or water level notes',
                            hintText: '2nd floor near primary school',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Emergency helplines',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        ...helplines.entries.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                TextButton.icon(
                                  onPressed: () => _dialHelpline(entry.value),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(0, 34),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.call_outlined,
                                    size: 15,
                                  ),
                                  label: Text(
                                    entry.value,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryNavy,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConfirmDetailRow extends StatelessWidget {
  const _ConfirmDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              '$label:',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SosStatusBanner extends StatelessWidget {
  const _SosStatusBanner({
    required this.status,
    required this.sosId,
    required this.locationSummary,
    required this.errorMessage,
    required this.onRetry,
    required this.onCallEmergency,
  });

  final SosDeliveryStatus status;
  final String? sosId;
  final String? locationSummary;
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback onCallEmergency;

  @override
  Widget build(BuildContext context) {
    if (status == SosDeliveryStatus.sending) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.warningOrangeSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.warningOrange.withValues(alpha: 0.35),
          ),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.warningOrange,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Delivery pending: acquiring GPS location and transmitting SOS to Emergency Operations Center...',
                style: TextStyle(
                  color: AppColors.primaryNavy,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (status == SosDeliveryStatus.sent) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.safeGreenSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.safeGreen.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: AppColors.safeGreen,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sosId != null && sosId!.isNotEmpty
                        ? 'SOS Confirmed by EOC (Ref: $sosId)'
                        : 'SOS Confirmed by Emergency Operations Center',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.safeGreen,
                        ),
                  ),
                ),
              ],
            ),
            if (locationSummary != null) ...[
              const SizedBox(height: 6),
              Text(
                'Coordinates transmitted: $locationSummary',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryNavy,
                    ),
              ),
            ],
          ],
        ),
      );
    }

    if (status == SosDeliveryStatus.queuedOffline) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.warningOrangeSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.warningOrange.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.schedule_send_rounded,
                  size: 20,
                  color: AppColors.warningOrange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SOS Saved Offline • Not Yet Delivered',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.warningOrange,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              errorMessage ??
                  'Your SOS and GPS coordinates are stored locally and prioritized to send automatically as soon as connectivity returns. Call 112 now for urgent help.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                  ),
            ),
            if (locationSummary != null) ...[
              const SizedBox(height: 4),
              Text(
                'Saved GPS: $locationSummary',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Retry Now'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: onCallEmergency,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emergencyRed,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.call, size: 15),
                  label: const Text('Call 112'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (status == SosDeliveryStatus.failed) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.emergencyRedSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.emergencyRed.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 20,
                  color: AppColors.emergencyRed,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SOS Delivery Failed',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.emergencyRed,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              errorMessage ??
                  'Unable to reach SAHAAY EOC backend. Call 112 immediately or retry.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                  ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Retry SOS'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: onCallEmergency,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emergencyRed,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.call, size: 15),
                  label: const Text('Call 112'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusInner),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.gps_fixed_rounded,
            size: 18,
            color: AppColors.primaryBlue,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Press Send SOS to confirm and transmit your live GPS coordinates to the SAHAAY Emergency Operations Center.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _QueuedSosCard extends StatelessWidget {
  const _QueuedSosCard({
    required this.op,
    required this.onRetry,
    required this.onCancel,
  });

  final QueuedSyncOperation op;
  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = op.payload;
    final isSyncing = op.status == QueuedOperationStatus.syncing;
    final isFailed = op.status == QueuedOperationStatus.failed;
    final badgeLabel = isSyncing
        ? 'SYNCING SOS...'
        : (isFailed ? 'SYNC FAILED' : 'QUEUED OFFLINE');
    final badgeColor = isFailed
        ? AppColors.emergencyRed
        : (isSyncing ? AppColors.primaryBlue : AppColors.warningOrange);
    final badgeBg = isFailed
        ? AppColors.emergencyRedSoft
        : (isSyncing ? AppColors.primaryBlueSoft : AppColors.warningOrangeSoft);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusBadge(
                  label: badgeLabel,
                  color: badgeColor,
                  backgroundColor: badgeBg,
                  showDot: true,
                ),
                const Spacer(),
                if (!isSyncing)
                  IconButton(
                    tooltip: 'Remove queued SOS',
                    onPressed: onCancel,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${p['waterLevel'] ?? 'Emergency SOS'} • ${p['victimCount'] ?? 1} person(s)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (p['locationSummary'] != null) ...[
              const SizedBox(height: 2),
              Text(
                p['locationSummary'].toString(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (op.lastError != null && op.lastError!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                op.lastError!,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: AppColors.emergencyRed),
              ),
            ],
            if (!isSyncing) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry Send'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
