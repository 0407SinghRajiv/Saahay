import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// Safe Zone Management UI template for SAHAAY Authority App.
class SafeZoneManagementScreen extends StatelessWidget {
  const SafeZoneManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Safe Zone Management')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...provider.safeZones.map((zone) {
                  final ratio = zone.totalCapacity == 0
                      ? 0.0
                      : (zone.occupiedBeds / zone.totalCapacity).clamp(0.0, 1.0);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                CommandStatusBadge(
                                  label: zone.isOperational
                                      ? 'OPERATIONAL'
                                      : 'STANDBY',
                                  color: zone.isOperational
                                      ? AppColors.safeGreen
                                      : AppColors.textSecondary,
                                  backgroundColor: zone.isOperational
                                      ? AppColors.safeGreenSoft
                                      : AppColors.surfaceSubtle,
                                ),
                                Switch(
                                  value: zone.isOperational,
                                  onChanged: (v) =>
                                      provider.toggleSafeZoneOperational(
                                    zone.id,
                                    v,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              zone.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${zone.taluka} • In-charge: ${zone.inChargeName}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 12),
                            LinearProgressIndicator(
                              value: ratio,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(999),
                              backgroundColor: AppColors.surfaceSubtle,
                              color: ratio > 0.85
                                  ? AppColors.warningOrange
                                  : AppColors.safeGreen,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Occupied: ${zone.occupiedBeds} / ${zone.totalCapacity} (${zone.availableBeds} free)',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton.outlined(
                                      onPressed: () =>
                                          provider.adjustSafeZoneOccupancy(
                                        zone.id,
                                        -10,
                                      ),
                                      icon: const Icon(Icons.remove),
                                      tooltip: 'Decrease occupied by 10',
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton.outlined(
                                      onPressed: () =>
                                          provider.adjustSafeZoneOccupancy(
                                        zone.id,
                                        10,
                                      ),
                                      icon: const Icon(Icons.add),
                                      tooltip: 'Increase occupied by 10',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
