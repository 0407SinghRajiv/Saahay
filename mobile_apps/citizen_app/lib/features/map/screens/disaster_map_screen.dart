import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/incident_report_model.dart';
import '../../../models/safe_zone_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../services/sahaay_api_service.dart';
import '../../../widgets/offline_sync_banner.dart';
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';

/// District-wide Ratnagiri risk, shelter map, and river basin explorer
/// powered by `flutter_map`, Supabase `public.safe_zones`, and `/all-talukas`.
class DisasterMapScreen extends StatefulWidget {
  const DisasterMapScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DisasterMapScreen> createState() => _DisasterMapScreenState();
}

class _DisasterMapScreenState extends State<DisasterMapScreen> {
  final MapController _mapController = MapController();
  String _incidentFilter = 'all';
  String? _lastHandledFocusId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CitizenAppProvider>();
      if (!provider.enableAutoInit) return;
      if (provider.shouldRefreshMapOverview) {
        provider.loadMapOverview();
      }
      if (provider.sheltersState == DataLoadState.idle) {
        provider.loadShelters();
      }
      provider.loadPublicMapIncidents();
    });
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _checkPendingIncidentFocus(CitizenAppProvider provider) {
    final targetId = provider.focusedIncidentId;
    if (targetId == null || targetId == _lastHandledFocusId) return;
    IncidentReport? match;
    for (final inc in provider.publicMapIncidents) {
      if (inc.id == targetId || inc.referenceId == targetId) {
        match = inc;
        break;
      }
    }
    if (match == null) return;
    final focused = match;
    _lastHandledFocusId = targetId;
    provider.clearFocusedIncident();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final fLat = focused.latitude;
      final fLng = focused.longitude;
      if (fLat != null && fLng != null && fLat.isFinite && fLng.isFinite) {
        try {
          _mapController.move(LatLng(fLat, fLng), 14.5);
        } catch (_) {}
      }
      _showIncidentSheet(context, provider, focused);
      _lastHandledFocusId = null;
    });
  }

  TalukaOverview? _findOverview(
    Map<String, TalukaOverview> overviews,
    String talukaName,
  ) {
    final direct = overviews[talukaName];
    if (direct != null) return direct;
    final target = talukaName.toLowerCase();
    for (final entry in overviews.entries) {
      if (entry.key.toLowerCase() == target) return entry.value;
    }
    return null;
  }

  (Color color, Color soft) _riskColors(String riskLevel) {
    return switch (riskLevel.toLowerCase()) {
      'high' => (AppColors.warningOrange, AppColors.warningOrangeSoft),
      'critical' => (AppColors.emergencyRed, AppColors.emergencyRedSoft),
      'medium' || 'moderate' => (
          AppColors.warningYellow,
          AppColors.warningYellowSoft,
        ),
      _ => (AppColors.safeGreen, AppColors.safeGreenSoft),
    };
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
            'Coordinates: ${zone.latitude.toStringAsFixed(4)}, ${zone.longitude.toStringAsFixed(4)}',
          ),
        ),
      );
    }
  }

  Future<void> _callShelter(BuildContext context, String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    await launchUrl(Uri(scheme: 'tel', path: cleaned));
  }

  void _showShelterSheet(BuildContext context, SafeZone zone) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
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
                      zone.name,
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            color: AppColors.primaryNavy,
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              Text(
                '${zone.zoneType} • ${zone.taluka}'
                '${zone.address.isNotEmpty ? ' • ${zone.address}' : ''}',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusBadge(
                    label: '${zone.availableBeds}/${zone.totalCapacity} beds open',
                    color: zone.isFull
                        ? AppColors.emergencyRed
                        : AppColors.safeGreen,
                    backgroundColor: zone.isFull
                        ? AppColors.emergencyRedSoft
                        : AppColors.safeGreenSoft,
                    showDot: true,
                  ),
                  if (zone.distanceKm != null)
                    StatusBadge(
                      label: '${zone.distanceKm!.toStringAsFixed(1)} km away',
                      color: AppColors.primaryBlue,
                      backgroundColor: AppColors.primaryBlueSoft,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Coordinates: ${zone.latitude.toStringAsFixed(4)}°N, ${zone.longitude.toStringAsFixed(4)}°E',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (zone.contactNumber.isNotEmpty) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _callShelter(context, zone.contactNumber),
                        icon: const Icon(Icons.phone_outlined, size: 18),
                        label: const Text('Call'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openDirections(context, zone),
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

  (Color, Color) _incidentStatusStyle(String status) {
    return switch (status.toLowerCase()) {
      'community_reported' || 'unverified' => (
        AppColors.warningOrange,
        AppColors.warningOrangeSoft,
      ),
      'verified' => (AppColors.emergencyRed, AppColors.emergencyRedSoft),
      'in_progress' => (AppColors.primaryBlue, AppColors.primaryBlueSoft),
      'resolved' => (AppColors.safeGreen, AppColors.safeGreenSoft),
      _ => (AppColors.textMuted, AppColors.surfaceSubtle),
    };
  }

  void _showIncidentSheet(
    BuildContext context,
    CitizenAppProvider provider,
    IncidentReport incident,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final current = provider.publicMapIncidents.firstWhere(
            (i) => i.id == incident.id,
            orElse: () => incident,
          );
          final myVote = provider.myVoteForIncident(current.id);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    StatusBadge(
                      label: current.communityVerificationLabel,
                      color: current.resolvedCommunityStatus == 'officially_verified'
                          ? AppColors.safeGreen
                          : (current.resolvedCommunityStatus == 'community_confirmed'
                              ? AppColors.primaryBlue
                              : AppColors.warningOrange),
                      backgroundColor: current.resolvedCommunityStatus == 'officially_verified'
                          ? AppColors.safeGreenSoft
                          : (current.resolvedCommunityStatus == 'community_confirmed'
                              ? AppColors.primaryBlueSoft
                              : AppColors.warningOrangeSoft),
                      showDot: true,
                    ),
                    StatusBadge(
                      label: '${current.severity} • ${current.category}',
                      color: AppColors.primaryNavy,
                      backgroundColor: AppColors.surfaceSubtle,
                    ),
                    if (current.isStale)
                      const StatusBadge(
                        label: 'Stale • Needs Revalidation',
                        color: AppColors.warningOrange,
                        backgroundColor: AppColors.warningOrangeSoft,
                      ),
                  ],
                ),
                if (current.isCommunityUnverified) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.warningOrangeSoft,
                      borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                    ),
                    child: Text(
                      'Citizen-submitted report — NOT an official disaster warning. Authorities have been alerted for verification.',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: AppColors.warningOrange,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  current.title.isNotEmpty ? current.title : current.category,
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${current.taluka} • ${current.locationNote.isNotEmpty ? current.locationNote : "GPS Verified"} • ${current.reportedAtLabel}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                if (current.latitude != null && current.longitude != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Exact Incident GPS: ${current.latitude!.toStringAsFixed(5)}°N, ${current.longitude!.toStringAsFixed(5)}°E'
                    '${current.locationAccuracyMeters != null ? ' (±${current.locationAccuracyMeters!.round()} m)' : ''}',
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: AppColors.primaryBlue,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
                if (current.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    current.description,
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                ],
                if (current.photoSignedUrl.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                    child: Image.network(
                      current.photoSignedUrl,
                      height: 130,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'Community Verification',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: myVote == 'confirm'
                          ? null
                          : () async {
                              try {
                                await provider.confirmPublicIncident(
                                  incidentId: current.id,
                                  voteType: 'confirm',
                                );
                                setSheetState(() {});
                              } catch (err) {
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(err.toString())),
                                );
                              }
                            },
                      icon: const Icon(Icons.thumb_up_alt_outlined, size: 16),
                      label: Text('Confirm (${current.confirmCount})'),
                    ),
                    OutlinedButton.icon(
                      onPressed: myVote == 'worsened'
                          ? null
                          : () async {
                              try {
                                await provider.confirmPublicIncident(
                                  incidentId: current.id,
                                  voteType: 'worsened',
                                  note: 'Reported worsening hazard on ground',
                                );
                                setSheetState(() {});
                              } catch (err) {
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(err.toString())),
                                );
                              }
                            },
                      icon: const Icon(Icons.trending_up_rounded, size: 16),
                      label: Text('Worsened (${current.worsenedCount})'),
                    ),
                    OutlinedButton.icon(
                      onPressed: myVote == 'inaccurate'
                          ? null
                          : () async {
                              try {
                                await provider.confirmPublicIncident(
                                  incidentId: current.id,
                                  voteType: 'inaccurate',
                                  note: 'Citizen flagged inaccurate report',
                                );
                                setSheetState(() {});
                              } catch (err) {
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(err.toString())),
                                );
                              }
                            },
                      icon: const Icon(Icons.flag_outlined, size: 16),
                      label: Text('Inaccurate (${current.inaccurateCount})'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    _checkPendingIncidentFocus(provider);
    final selected = GeoUtils.findTaluka(provider.selectedTaluka);
    final overviews = provider.talukaOverviews;
    final shelters = provider.safeZones;
    final allPublicIncidents = provider.publicMapIncidents;
    final filteredIncidents = allPublicIncidents.where((inc) {
      if (_incidentFilter == 'community_reported') {
        return inc.status.toLowerCase() == 'community_reported';
      }
      if (_incidentFilter == 'verified') {
        return inc.status.toLowerCase() == 'verified' ||
            inc.status.toLowerCase() == 'in_progress';
      }
      return true;
    }).toList();
    final userLat = provider.currentLat;
    final userLng = provider.currentLong;

    final mapCenter = (userLat != null && userLng != null)
        ? LatLng(userLat, userLng)
        : LatLng(selected.lat, selected.long);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Disaster Map'),
        actions: [
          IconButton(
            tooltip: 'Refresh District Telemetry & Shelters',
            onPressed: () {
              provider.loadMapOverview(force: true);
              provider.loadShelters(force: true);
              provider.loadPublicMapIncidents(force: true);
            },
            icon: const Icon(
              Icons.refresh_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              provider.loadMapOverview(force: true),
              provider.loadShelters(force: true),
              provider.loadPublicMapIncidents(force: true),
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
                    lastSyncAt: provider.mapOverviewSyncedAt,
                    isShowingCachedData: false,
                    onRetrySync: () {
                      provider.loadMapOverview(force: true);
                      provider.loadShelters(force: true);
                    },
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 270,
                          child: Stack(
                            children: [
                              FlutterMap(
                                mapController: _mapController,
                                options: MapOptions(
                                  initialCenter: mapCenter,
                                  initialZoom: 10.0,
                                ),
                                children: [
                                  TileLayer(
                                    urlTemplate:
                                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                    userAgentPackageName:
                                        'com.sahaay.citizen.sahaay_citizen',
                                    tileProvider: _isWidgetTest
                                        ? _BlankTestTileProvider()
                                        : NetworkTileProvider(),
                                    evictErrorTileStrategy:
                                        EvictErrorTileStrategy.none,
                                  ),
                                  MarkerLayer(
                                    markers: [
                                      ...GeoUtils.talukas.map((t) {
                                        final risk = _findOverview(
                                          overviews,
                                          t.name,
                                        )?.risk.riskLevel;
                                        final (pinColor, _) = risk != null
                                            ? _riskColors(risk)
                                            : (
                                                AppColors.textMuted,
                                                AppColors.surfaceSubtle,
                                              );
                                        final tooltip = risk != null
                                            ? '${t.name} ($risk Risk)'
                                            : '${t.name} (Risk unavailable)';
                                        return Marker(
                                          point: LatLng(t.lat, t.long),
                                          width: 36,
                                          height: 36,
                                          child: Tooltip(
                                            message: tooltip,
                                            child: GestureDetector(
                                              onTap: () => provider
                                                  .setSelectedTaluka(t.name),
                                              child: Icon(
                                                Icons.location_on_rounded,
                                                color: pinColor,
                                                size: 30,
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                      ...shelters.map((zone) {
                                        final pinColor = zone.isFull
                                            ? AppColors.emergencyRed
                                            : (zone.isTemporarilyUnavailable
                                                ? AppColors.warningOrange
                                                : AppColors.safeGreen);
                                        return Marker(
                                          point: LatLng(
                                            zone.latitude,
                                            zone.longitude,
                                          ),
                                          width: 38,
                                          height: 38,
                                          child: Tooltip(
                                            message: zone.name,
                                            child: GestureDetector(
                                              onTap: () => _showShelterSheet(
                                                context,
                                                zone,
                                              ),
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: pinColor,
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white,
                                                    width: 2,
                                                  ),
                                                ),
                                                child: const Icon(
                                                  Icons.shield_rounded,
                                                  color: Colors.white,
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                      ...filteredIncidents
                                          .where((inc) =>
                                              inc.latitude != null &&
                                              inc.longitude != null)
                                          .map((inc) {
                                        final (pinColor, _) =
                                            _incidentStatusStyle(inc.status);
                                        final iconData = inc.isCommunityUnverified
                                            ? Icons.campaign_rounded
                                            : (inc.status.toLowerCase() == 'resolved'
                                                ? Icons.check_circle_rounded
                                                : Icons.verified_rounded);
                                        return Marker(
                                          point: LatLng(
                                            inc.latitude!,
                                            inc.longitude!,
                                          ),
                                          width: 36,
                                          height: 36,
                                          child: Tooltip(
                                            message:
                                                '${inc.statusDisplayLabel}: ${inc.title}',
                                            child: GestureDetector(
                                              onTap: () => _showIncidentSheet(
                                                context,
                                                provider,
                                                inc,
                                              ),
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: pinColor,
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white,
                                                    width: 2,
                                                  ),
                                                ),
                                                child: Icon(
                                                  iconData,
                                                  color: Colors.white,
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                      if (userLat != null && userLng != null)
                                        Marker(
                                          point: LatLng(userLat, userLng),
                                          width: 34,
                                          height: 34,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryBlue,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 2.5,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.my_location_rounded,
                                              color: Colors.white,
                                              size: 16,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              Positioned(
                                right: 10,
                                bottom: 10,
                                child: FloatingActionButton.small(
                                  heroTag: 'center_map_btn',
                                  onPressed: () {
                                    _mapController.move(mapCenter, 11.5);
                                  },
                                  backgroundColor: AppColors.surface,
                                  foregroundColor: AppColors.primaryNavy,
                                  child: const Icon(
                                    Icons.my_location_rounded,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ratnagiri District • ${selected.name}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(color: AppColors.primaryNavy),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${selected.riverBasin} • ${shelters.length} active safe zones pinned',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => provider.setTabIndex(3),
                                    icon: const Icon(
                                      Icons.shield_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      'Safe Zones (${provider.safeZones.length})',
                                    ),
                                  ),
                                  FilledButton.icon(
                                    onPressed: () => provider.setTabIndex(0),
                                    icon: const Icon(
                                      Icons.dashboard_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Open Taluka Dashboard'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title:
                        'Community & Verified Incidents (${filteredIncidents.length})',
                    actionLabel: 'Refresh',
                    onActionTap: () =>
                        provider.loadPublicMapIncidents(force: true),
                  ),
                  const SizedBox(height: 6),
                  SyncTimestampChip(
                    syncedAt: provider.publicMapIncidentsSyncedAt,
                    isCached: provider.isPublicMapIncidentsCached,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: Text('All (${allPublicIncidents.length})'),
                        selected: _incidentFilter == 'all',
                        onSelected: (_) =>
                            setState(() => _incidentFilter = 'all'),
                      ),
                      ChoiceChip(
                        label: const Text('Unverified Community'),
                        selected: _incidentFilter == 'community_reported',
                        onSelected: (_) => setState(
                            () => _incidentFilter = 'community_reported'),
                      ),
                      ChoiceChip(
                        label: const Text('Authority Verified'),
                        selected: _incidentFilter == 'verified',
                        onSelected: (_) =>
                            setState(() => _incidentFilter = 'verified'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (filteredIncidents.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'No active community or verified hazards reported on the map right now.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    ...filteredIncidents.take(8).map((inc) {
                      final (badgeColor, badgeSoft) =
                          _incidentStatusStyle(inc.status);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            onTap: () {
                              if (inc.latitude != null && inc.longitude != null) {
                                try {
                                  _mapController.move(
                                    LatLng(inc.latitude!, inc.longitude!),
                                    14.0,
                                  );
                                } catch (_) {}
                              }
                              _showIncidentSheet(context, provider, inc);
                            },
                            title: Text(
                              inc.title.isNotEmpty ? inc.title : inc.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${inc.taluka} • ${inc.category} (${inc.severity}) • Confirm ${inc.confirmCount} • Inaccurate ${inc.inaccurateCount}',
                            ),
                            trailing: StatusBadge(
                              label: inc.isCommunityUnverified
                                  ? 'Community Unverified'
                                  : inc.statusDisplayLabel,
                              color: badgeColor,
                              backgroundColor: badgeSoft,
                              showDot: true,
                            ),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: 'Monitored Talukas & River Basins',
                    actionLabel:
                        provider.mapOverviewState == DataLoadState.loading
                            ? 'Syncing...'
                            : 'Refresh',
                    onActionTap: () => provider.loadMapOverview(force: true),
                  ),
                  const SizedBox(height: 12),
                  if (provider.mapOverviewState == DataLoadState.error ||
                      (overviews.isEmpty &&
                          provider.mapOverviewState != DataLoadState.loading))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_off_outlined,
                                size: 20,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  provider.mapOverviewError ??
                                      'District telemetry unavailable. Tap Retry to refresh risk levels.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    provider.loadMapOverview(force: true),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ...GeoUtils.talukas.map((taluka) {
                    final overview = _findOverview(overviews, taluka.name);
                    final isCurrent = taluka.name.toLowerCase() ==
                        provider.selectedTaluka.toLowerCase();
                    final riskLabel = overview?.risk.riskLevel;
                    final (badgeColor, badgeSoft) =
                        _riskColors(riskLabel ?? 'Low');

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusCard),
                          side: BorderSide(
                            color: isCurrent
                                ? AppColors.primaryBlue
                                : AppColors.border,
                            width: isCurrent ? 1.5 : 1,
                          ),
                        ),
                        child: InkWell(
                          onTap: () {
                            provider.setSelectedTaluka(taluka.name);
                            _mapController.move(
                              LatLng(taluka.lat, taluka.long),
                              11.0,
                            );
                          },
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusCard),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            taluka.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  color: AppColors.primaryNavy,
                                                ),
                                          ),
                                          if (isCurrent)
                                            const StatusBadge(
                                              label: 'Selected',
                                              color: AppColors.primaryBlue,
                                              backgroundColor:
                                                  AppColors.primaryBlueSoft,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        taluka.riverBasin,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      if (overview != null) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          '${overview.weather.temperatureC.toStringAsFixed(1)}°C • '
                                          '${overview.weather.rainfall24hMm.toStringAsFixed(1)} mm rain • '
                                          '${overview.weather.humidityPercent.round()}% humidity',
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
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                if (riskLabel != null)
                                  StatusBadge(
                                    label: '$riskLabel Risk',
                                    color: badgeColor,
                                    backgroundColor: badgeSoft,
                                    showDot: true,
                                  )
                                else if (provider.mapOverviewState ==
                                    DataLoadState.loading)
                                  const StatusBadge(
                                    label: 'Syncing...',
                                    color: AppColors.textMuted,
                                    backgroundColor: AppColors.surfaceSubtle,
                                  )
                                else
                                  const StatusBadge(
                                    label: 'Unavailable',
                                    color: AppColors.textMuted,
                                    backgroundColor: AppColors.surfaceSubtle,
                                  ),
                              ],
                            ),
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
      ),
    );
  }
}

class _BlankTestTileProvider extends TileProvider {
  _BlankTestTileProvider();

  static final Uint8List _transparentPng = Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_transparentPng);
  }
}
