import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../sos/widgets/sos_widgets.dart';

/// Home Screen Emergency SOS & Quick Actions section matching the visual design
/// language of the dedicated [SosEmergencyScreen].
///
/// Reuses [SosRippleButton], [buildSosBeaconBadge], [SosStatusBanner], and
/// [showSosConfirmationDialog] inside the same clean white [Card] surface,
/// followed by compact quick-action shortcuts for Safe Zones, Emergency
/// Contacts, and Disaster Map.
class QuickActionsSection extends StatelessWidget {
  const QuickActionsSection({
    super.key,
    required this.sosDescription,
    required this.emergencyHelplines,
    required this.helplineSubtitle,
    required this.onOpenSos,
    required this.onOpenReportIncident,
    required this.onOpenSafeZones,
    required this.onOpenDisasterMap,
    this.taluka,
    this.currentLat,
    this.currentLong,
    this.sosDeliveryStatus = SosDeliveryStatus.idle,
    this.lastSosId,
    this.lastSosLocationSummary,
    this.lastSosError,
    this.enableRipple = true,
    this.onTriggerSos,
    this.onRetrySos,
  });

  final String sosDescription;
  final Map<String, String> emergencyHelplines;
  final String helplineSubtitle;
  final VoidCallback onOpenSos;
  final VoidCallback onOpenReportIncident;
  final VoidCallback onOpenSafeZones;
  final VoidCallback onOpenDisasterMap;

  /// Optional live SOS context so the Home Screen mirrors the dedicated SOS
  /// screen directly (confirmation -> sending -> confirmed / error + retry).
  final String? taluka;
  final double? currentLat;
  final double? currentLong;
  final SosDeliveryStatus sosDeliveryStatus;
  final String? lastSosId;
  final String? lastSosLocationSummary;
  final String? lastSosError;
  final bool enableRipple;
  final VoidCallback? onTriggerSos;
  final VoidCallback? onRetrySos;

  void _showEmergencyContacts(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _EmergencyContactsSheet(
        helplines: emergencyHelplines,
        subtitle: helplineSubtitle,
      ),
    );
  }

  Future<void> _dialEmergency(BuildContext context, String number) async {
    final cleaned = number.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final launched = await launchUrl(Uri(scheme: 'tel', path: cleaned));
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dial $number from your phone app')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSending = sosDeliveryStatus == SosDeliveryStatus.sending;
    final hasCoords = currentLat != null && currentLong != null;
    final effectiveTaluka =
        (taluka != null && taluka!.trim().isNotEmpty) ? taluka!.trim() : null;
    final sosAction = onTriggerSos ?? onOpenSos;
    final retryAction = onRetrySos ?? sosAction;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.emergencyRedSoft,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.emergencyRed.withValues(alpha: 0.22),
                        ),
                      ),
                      child: const Icon(
                        Icons.sos_rounded,
                        color: AppColors.emergencyRed,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Emergency Quick Actions',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: AppColors.primaryNavy,
                                ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Get help or find safety quickly',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                buildSosBeaconBadge(sosDeliveryStatus),
                const SizedBox(height: 10),
                SosRippleButton(
                  isSending: isSending,
                  enableRipple: enableRipple,
                  onPressed: isSending ? null : sosAction,
                ),
                const SizedBox(height: 8),
                if (effectiveTaluka != null)
                  Text(
                    'Target jurisdiction: $effectiveTaluka Taluka',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.primaryNavy,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                if (hasCoords) ...[
                  const SizedBox(height: 4),
                  Text(
                    'GPS ready: ${currentLat!.toStringAsFixed(4)}°N, ${currentLong!.toStringAsFixed(4)}°E',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                  ),
                ],
                if (sosDeliveryStatus != SosDeliveryStatus.idle) ...[
                  const SizedBox(height: 14),
                  SosStatusBanner(
                    status: sosDeliveryStatus,
                    sosId: lastSosId,
                    locationSummary: lastSosLocationSummary,
                    errorMessage: lastSosError,
                    onRetry: retryAction,
                    onCallEmergency: () => _dialEmergency(context, '112'),
                    showIdleBanner: false,
                    preferCompactSuccessHeadline: true,
                  ),
                ],
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: onOpenSos,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primaryNavy,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Situation Details & Helplines'),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: _QuickActionItem(
                    icon: Icons.location_on_outlined,
                    label: 'Find\nSafe Zones',
                    onTap: onOpenSafeZones,
                  ),
                ),
                const _QuickActionDivider(),
                Expanded(
                  child: _QuickActionItem(
                    icon: Icons.phone_outlined,
                    label: 'Emergency\nContacts',
                    onTap: () => _showEmergencyContacts(context),
                  ),
                ),
                const _QuickActionDivider(),
                Expanded(
                  child: _QuickActionItem(
                    icon: Icons.near_me_outlined,
                    label: 'Disaster\nMap',
                    onTap: onOpenDisasterMap,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionDivider extends StatelessWidget {
  const _QuickActionDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 38,
      color: AppColors.border,
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  const _QuickActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusControl),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.primaryNavy, size: 20),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.primaryNavy,
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmergencyContactsSheet extends StatelessWidget {
  const _EmergencyContactsSheet({
    required this.helplines,
    required this.subtitle,
  });

  final Map<String, String> helplines;
  final String subtitle;

  Future<void> _dial(BuildContext context, String number) async {
    final cleaned = number.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    final launched = await launchUrl(uri);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dial $number from your phone app')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Emergency Contacts',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: helplines.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, index) {
                  final entry = helplines.entries.elementAt(index);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusControl),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.key,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(color: AppColors.primaryNavy),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                entry.value,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: AppColors.textSecondary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => _dial(context, entry.value),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.emergencyRed,
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(Icons.call_outlined, size: 16),
                          label: const Text('Call'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
