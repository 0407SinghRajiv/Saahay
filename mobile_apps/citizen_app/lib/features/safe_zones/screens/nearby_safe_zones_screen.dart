import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/safe_zone_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../services/location_service.dart';
import '../../../widgets/offline_sync_banner.dart';
import '../../../widgets/status_badge.dart';

/// Nearby Safe Zones & shelter locator connected to Supabase `public.safe_zones`.
class NearbySafeZonesScreen extends StatefulWidget {
  const NearbySafeZonesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<NearbySafeZonesScreen> createState() => _NearbySafeZonesScreenState();
}

class _NearbySafeZonesScreenState extends State<NearbySafeZonesScreen> {
  String _searchQuery = '';
  bool _onlySelectedTaluka = false;
  bool _onlyAvailable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CitizenAppProvider>();
      if (provider.sheltersState == DataLoadState.idle &&
          provider.enableAutoInit) {
        provider.loadShelters();
      }
    });
  }

  Future<void> _callShelter(BuildContext context, String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contact number not available for this shelter')),
      );
      return;
    }
    final uri = Uri(scheme: 'tel', path: cleaned);
    final launched = await launchUrl(uri);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Shelter contact: $phone')),
      );
    }
  }

  Future<void> _openDirections(BuildContext context, SafeZone zone) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${zone.latitude},${zone.longitude}',
    );
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Coordinates for ${zone.name}: ${zone.latitude.toStringAsFixed(4)}, ${zone.longitude.toStringAsFixed(4)}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final allZones = provider.safeZones;
    final selectedTaluka = provider.selectedTaluka;

    final zones = allZones.where((zone) {
      if (_onlySelectedTaluka &&
          zone.taluka.toLowerCase() != selectedTaluka.toLowerCase()) {
        return false;
      }
      if (_onlyAvailable && (zone.isFull || zone.isTemporarilyUnavailable)) {
        return false;
      }
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.trim().toLowerCase();
      return zone.name.toLowerCase().contains(q) ||
          zone.taluka.toLowerCase().contains(q) ||
          zone.address.toLowerCase().contains(q) ||
          zone.zoneType.toLowerCase().contains(q);
    }).toList();

    final totalOpenBeds = allZones.fold<int>(
      0,
      (sum, zone) => sum + zone.availableBeds,
    );

    final gpsUnavailable = provider.locationStatus == LocationStateStatus.denied ||
        provider.locationStatus == LocationStateStatus.deniedForever ||
        provider.locationStatus == LocationStateStatus.serviceDisabled ||
        provider.locationStatus == LocationStateStatus.error;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Nearby Safe Zones'),
        actions: [
          IconButton(
            tooltip: 'View on Map',
            onPressed: () => provider.setTabIndex(1),
            icon: const Icon(Icons.map_outlined, size: 20),
          ),
          IconButton(
            tooltip: 'Refresh Shelters',
            onPressed: () => provider.loadShelters(force: true),
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              provider.loadShelters(force: true),
              provider.refreshLocation(requestPermissionIfNeeded: false),
            ]);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ResponsiveUtils.pagePadding(context),
            child: ResponsiveContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OfflineSyncBanner(
                    networkStatus: provider.networkStatus,
                    backendAvailability: provider.backendAvailability,
                    isSyncing: provider.isBackgroundSyncing,
                    pendingCount: provider.pendingSyncCount,
                    failedCount: provider.failedSyncCount,
                    lastSyncAt: provider.sheltersSyncedAt,
                    isShowingCachedData: false,
                    onRetrySync: () => provider.loadShelters(force: true),
                  ),
                  SyncTimestampChip(
                    syncedAt: provider.sheltersSyncedAt,
                    isCached: provider.isSheltersCached,
                    isSyncing: provider.sheltersState == DataLoadState.loading,
                  ),
                  _SafeZoneMapSummaryCard(
                    taluka: selectedTaluka,
                    shelterCount: allZones.length,
                    openBeds: totalOpenBeds,
                    hasGps: provider.currentLat != null &&
                        provider.currentLong != null,
                    onOpenMap: () => provider.setTabIndex(1),
                  ),
                  if (gpsUnavailable) ...[
                    const SizedBox(height: 12),
                    _GpsPermissionNotice(
                      status: provider.locationStatus,
                      message: provider.locationErrorMessage ??
                          'Enable GPS to sort shelters by exact distance.',
                      onRetry: () => provider.refreshLocation(
                        requestPermissionIfNeeded: true,
                      ),
                      onOpenSettings:
                          provider.locationStatus == LocationStateStatus.deniedForever
                              ? provider.openLocationAppSettings
                              : provider.openDeviceLocationSettings,
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search shelters, address, or taluka',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    ),
                    onChanged: (value) => setState(() => _searchQuery = value),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilterChip(
                        label: Text('$selectedTaluka Only'),
                        selected: _onlySelectedTaluka,
                        onSelected: (v) =>
                            setState(() => _onlySelectedTaluka = v),
                      ),
                      FilterChip(
                        label: const Text('Beds Available'),
                        selected: _onlyAvailable,
                        onSelected: (v) => setState(() => _onlyAvailable = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (provider.sheltersState == DataLoadState.loading &&
                      allZones.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (provider.sheltersState == DataLoadState.error &&
                      allZones.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.cloud_off_outlined,
                              size: 32,
                              color: AppColors.emergencyRed,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              provider.sheltersError ??
                                  'Unable to load shelters from Supabase.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () =>
                                  provider.loadShelters(force: true),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (zones.isEmpty)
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
                              _searchQuery.trim().isNotEmpty
                                  ? 'No safe zones match "$_searchQuery"'
                                  : 'No active safe shelters found for the selected filter.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...zones.map(
                      (zone) => _SafeZoneCard(
                        zone: zone,
                        onCall: () => _callShelter(context, zone.contactNumber),
                        onDirections: () => _openDirections(context, zone),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GpsPermissionNotice extends StatelessWidget {
  const _GpsPermissionNotice({
    required this.status,
    required this.message,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final LocationStateStatus status;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final useSettings = status == LocationStateStatus.deniedForever ||
        status == LocationStateStatus.serviceDisabled;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningOrangeSoft,
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        border: Border.all(
          color: AppColors.warningOrange.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.location_off_outlined,
            size: 18,
            color: AppColors.warningOrange,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: useSettings ? onOpenSettings : onRetry,
            child: Text(useSettings ? 'Settings' : 'Retry GPS'),
          ),
        ],
      ),
    );
  }
}

class _SafeZoneMapSummaryCard extends StatelessWidget {
  const _SafeZoneMapSummaryCard({
    required this.taluka,
    required this.shelterCount,
    required this.openBeds,
    required this.hasGps,
    required this.onOpenMap,
  });

  final String taluka;
  final int shelterCount;
  final int openBeds;
  final bool hasGps;
  final VoidCallback onOpenMap;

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
                Icons.shield_outlined,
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
                    '$shelterCount active camps • $openBeds open beds'
                    '${hasGps ? ' • Sorted by proximity' : ''}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onOpenMap,
              icon: const Icon(Icons.map_outlined, size: 16),
              label: const Text('Map'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafeZoneCard extends StatelessWidget {
  const _SafeZoneCard({
    required this.zone,
    required this.onCall,
    required this.onDirections,
  });

  final SafeZone zone;
  final VoidCallback onCall;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final isHighOccupancy = zone.occupancyRatio > 0.85;
    final statusBadge = zone.isFull
        ? ('Full Capacity', AppColors.emergencyRed, AppColors.emergencyRedSoft)
        : zone.isTemporarilyUnavailable
            ? (
                'Temp Unavailable',
                AppColors.warningOrange,
                AppColors.warningOrangeSoft,
              )
            : (
                '${zone.availableBeds} beds open',
                AppColors.safeGreen,
                AppColors.safeGreenSoft,
              );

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
                      label: statusBadge.$1,
                      color: statusBadge.$2,
                      backgroundColor: statusBadge.$3,
                      showDot: true,
                    ),
                    Text(
                      zone.distanceKm != null
                          ? '${zone.distanceKm!.toStringAsFixed(1)} km away • +${zone.elevationMeters}m'
                          : 'GPS unavailable • +${zone.elevationMeters}m',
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
                '${zone.zoneType} • ${zone.taluka}'
                '${zone.address.isNotEmpty ? ' • ${zone.address}' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Coordinates: ${zone.latitude.toStringAsFixed(4)}°N, ${zone.longitude.toStringAsFixed(4)}°E',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: zone.occupancyRatio,
                  minHeight: 6,
                  backgroundColor: AppColors.surfaceSubtle,
                  color: zone.isFull
                      ? AppColors.emergencyRed
                      : (isHighOccupancy
                          ? AppColors.warningOrange
                          : AppColors.safeGreen),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Occupancy: ${zone.occupiedBeds}/${zone.totalCapacity} beds (${zone.availableBeds} available)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              if (zone.facilities.isNotEmpty) ...[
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
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onCall,
                      icon: const Icon(Icons.phone_outlined, size: 18),
                      label: Text(
                        zone.contactNumber.isNotEmpty ? 'Call' : 'Contact',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onDirections,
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
