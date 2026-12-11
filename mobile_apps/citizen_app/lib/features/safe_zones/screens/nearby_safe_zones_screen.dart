import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/safe_zone_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Nearby Safe Zones & shelter locator for the SAHAAY Citizen App.
class NearbySafeZonesScreen extends StatefulWidget {
  const NearbySafeZonesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<NearbySafeZonesScreen> createState() => _NearbySafeZonesScreenState();
}

class _NearbySafeZonesScreenState extends State<NearbySafeZonesScreen> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final allZones = provider.safeZones;
    final zones = allZones.where((zone) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return zone.name.toLowerCase().contains(q) ||
          zone.taluka.toLowerCase().contains(q);
    }).toList();

    final totalOpenBeds = allZones.fold<int>(
      0,
      (sum, zone) => sum + zone.availableBeds,
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Nearby Safe Zones'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SafeZoneMapSummaryCard(
                  taluka: provider.selectedTaluka,
                  shelterCount: allZones.length,
                  openBeds: totalOpenBeds,
                ),
                const SizedBox(height: 16),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search shelters or taluka',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                  ),
                  onChanged: (value) => setState(() => _searchQuery = value),
                ),
                const SizedBox(height: 16),
                if (zones.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.location_off_outlined,
                            size: 28,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No safe zones match "$_searchQuery"',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...zones.map((zone) => _SafeZoneCard(zone: zone)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SafeZoneMapSummaryCard extends StatelessWidget {
  const _SafeZoneMapSummaryCard({
    required this.taluka,
    required this.shelterCount,
    required this.openBeds,
  });

  final String taluka;
  final int shelterCount;
  final int openBeds;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.safeGreenSoft,
                borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              ),
              child: const Icon(
                Icons.map_outlined,
                color: AppColors.safeGreen,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$taluka Evacuation Shelters',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$shelterCount active camps • $openBeds open beds district-wide',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafeZoneCard extends StatelessWidget {
  const _SafeZoneCard({required this.zone});

  final SafeZone zone;

  @override
  Widget build(BuildContext context) {
    final isHighOccupancy = zone.occupancyRatio > 0.85;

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
                      label: '${zone.availableBeds} beds open',
                      color: AppColors.safeGreen,
                      backgroundColor: AppColors.safeGreenSoft,
                      showDot: true,
                    ),
                    Text(
                      '${zone.distanceKm.toStringAsFixed(1)} km • +${zone.elevationMeters}m',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                zone.name,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.primaryNavy,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                '${zone.taluka} • ${zone.address}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: zone.occupancyRatio,
                  minHeight: 6,
                  backgroundColor: AppColors.surfaceSubtle,
                  color: isHighOccupancy
                      ? AppColors.warningOrange
                      : AppColors.safeGreen,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Occupancy: ${zone.occupiedBeds}/${zone.totalCapacity} beds',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: zone.facilities
                    .map(
                      (f) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusTag),
                        ),
                        child: Text(
                          f,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Shelter contact: ${zone.contactNumber}',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.phone_outlined, size: 18),
                      label: const Text('Contact'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Route preview ready for ${zone.name}',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.directions_outlined, size: 18),
                      label: const Text('Directions'),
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
