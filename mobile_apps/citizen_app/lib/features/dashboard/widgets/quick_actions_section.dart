import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../widgets/section_header.dart';

/// Emergency quick actions section preserving the dark navy SOS hero card
/// above a compact 2x2 grid for Report Incident, Safe Zone, Disaster Map, and Contacts.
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
  });

  final String sosDescription;
  final Map<String, String> emergencyHelplines;
  final String helplineSubtitle;
  final VoidCallback onOpenSos;
  final VoidCallback onOpenReportIncident;
  final VoidCallback onOpenSafeZones;
  final VoidCallback onOpenDisasterMap;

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

  @override
  Widget build(BuildContext context) {
    final columns = ResponsiveUtils.gridColumns(context, compact: 2, wide: 4);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Emergency Quick Actions'),
        const SizedBox(height: 12),
        _SosPrimaryActionCard(
          description: sosDescription,
          onOpenSos: onOpenSos,
        ),
        const SizedBox(height: 12),
        GridView(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 100,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _QuickActionTile(
              title: 'Report Incident',
              subtitle: 'Log local hazards',
              icon: Icons.add_alert_outlined,
              onTap: onOpenReportIncident,
            ),
            _QuickActionTile(
              title: 'Find Safe Zone',
              subtitle: 'Elevated shelters',
              icon: Icons.shield_outlined,
              onTap: onOpenSafeZones,
            ),
            _QuickActionTile(
              title: 'Disaster Map',
              subtitle: 'District risk map',
              icon: Icons.map_outlined,
              onTap: onOpenDisasterMap,
            ),
            _QuickActionTile(
              title: 'Emergency Contacts',
              subtitle: 'Emergency helplines',
              icon: Icons.phone_in_talk_outlined,
              onTap: () => _showEmergencyContacts(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _SosPrimaryActionCard extends StatelessWidget {
  const _SosPrimaryActionCard({
    required this.description,
    required this.onOpenSos,
  });

  final String description;
  final VoidCallback onOpenSos;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primaryNavy,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Need Immediate Rescue?',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.84),
                      ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onOpenSos,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emergencyRed,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  icon: const Icon(Icons.sos_rounded, size: 18),
                  label: const Text('SOS Emergency'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppTheme.radiusInner),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: const Icon(
              Icons.emergency_share_outlined,
              color: Colors.white,
              size: 24,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusInner),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusInner),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: AppColors.primaryBlue, size: 20),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                          fontSize: 13.5,
                          height: 1.2,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: AppColors.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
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
