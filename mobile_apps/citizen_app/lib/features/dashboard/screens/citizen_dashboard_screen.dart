import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/greeting_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../features/authentication/presentation/providers/auth_provider.dart';
import '../../../models/alert_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../services/location_service.dart';
import '../../../widgets/offline_sync_banner.dart';
import '../../../widgets/status_badge.dart';
import '../../safety_tips/screens/safety_tips_screen.dart';
import '../../sos/widgets/sos_widgets.dart';
import '../widgets/active_alerts_section.dart';
import '../widgets/quick_actions_section.dart';
import '../widgets/safety_tips_section.dart';
import '../widgets/weather_flood_section.dart';

/// Main Home Dashboard for the SAHAAY Citizen Mobile App.
///
/// Section order matching the reference disaster safety dashboard:
/// 1. Konkan Landscape Header (greeting, user name, notification bell, profile, location selector)
/// 2. Blue Weather Hero Card (with River Discharge, Warning & Danger thresholds)
/// 3. River Monitoring & Flood Risk Card
/// 4. River Level Trend Chart
/// 5. Active Disaster Alerts
/// 6. Emergency Quick Actions (SOS + Safe Zones + Contacts + Disaster Map)
/// 7. Stay Safe, Stay Prepared (Flood, Landslide, Cyclone, Heavy Rain, Heatwave)
/// 8. Community Lost & Found
class CitizenDashboardScreen extends StatefulWidget {
  const CitizenDashboardScreen({super.key, this.clock});

  /// Optional clock override for deterministic time-of-day greeting tests.
  final DateTime Function()? clock;

  @override
  State<CitizenDashboardScreen> createState() => _CitizenDashboardScreenState();
}

class _CitizenDashboardScreenState extends State<CitizenDashboardScreen> {
  bool _dashboardBootstrapped = false;

  void _bootstrapDashboardIfNeeded(AuthProvider auth) {
    if (_dashboardBootstrapped || !auth.isAuthenticated) return;
    _dashboardBootstrapped = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CitizenAppProvider>().initializeDashboard();
    });
  }

  String _resolveUserName(AuthProvider auth, CitizenAppProvider provider) {
    final authName = auth.currentUser?.fullName.trim() ?? '';
    if (authName.isNotEmpty) return authName;
    final profileName = provider.profile.fullName.trim();
    if (profileName.isNotEmpty) return profileName;
    return 'Citizen';
  }

  void _openNotifications(BuildContext context, CitizenAppProvider provider) {
    provider.markAlertsAsRead();
    Navigator.of(context).pushNamed(AppRoutes.alerts);
  }

  void _openProfile(CitizenAppProvider provider) {
    provider.setTabIndex(4);
  }

  void _showTalukaPicker(BuildContext context, CitizenAppProvider provider) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Select Taluka',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Choose your Ratnagiri District taluka for weather, river flow, and alerts',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: AppConstants.talukas.map((taluka) {
                    final isSelected = taluka.toLowerCase() ==
                        provider.selectedTaluka.toLowerCase();
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      leading: Icon(
                        isSelected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 20,
                        color: isSelected
                            ? AppColors.primaryBlue
                            : AppColors.textMuted,
                      ),
                      title: Text(
                        '$taluka, Maharashtra',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: AppColors.primaryNavy,
                            ),
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        provider.setSelectedTaluka(taluka);
                      },
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAlertDetails(BuildContext context, DisasterAlert alert) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _AlertDetailSheet(alert: alert),
    );
  }

  void _openAllSafetyTips(BuildContext context, CitizenAppProvider provider) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SafetyTipsScreen(
          initialCategory: provider.selectedSafetyCategory,
        ),
      ),
    );
  }

  Future<void> _confirmAndSendSosFromHome(
    BuildContext context,
    CitizenAppProvider provider,
  ) async {
    if (provider.sosDeliveryStatus == SosDeliveryStatus.sending) return;

    // Warm up sleeping backend while citizen reviews the confirmation dialog.
    provider.warmUpBackendForSos();

    final taluka = provider.selectedTaluka;
    final eocLabel = provider.isRatnagiriDistrict
        ? '$taluka / District EOC'
        : 'Emergency Operations Center';
    final locationDisplay = provider.locationLabel?.isNotEmpty == true
        ? provider.locationLabel!
        : '$taluka, Maharashtra';

    final confirmed = await showSosConfirmationDialog(
      context: context,
      eocLabel: eocLabel,
      emergencyType: 'Flood / Water Trapped',
      peopleCount: 1,
      locationDisplay: locationDisplay,
    );

    if (!confirmed || !mounted) return;

    await provider.submitSosEmergency(
      emergencyType: 'Flood / Water Trapped',
      peopleCount: 1,
      notes: '',
    );
  }

  Future<void> _showServerConfigDialog(
    BuildContext context,
    CitizenAppProvider provider,
  ) async {
    final controller = TextEditingController(text: provider.apiBaseUrl);
    final result = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SAHAAY Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Default live backend: ${AppConfig.defaultLiveApiBaseUrl}. For local debugging, enter http://10.0.2.2:8000 (emulator) or your PC LAN IP (e.g. http://192.168.1.10:8000).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Backend Base URL',
                hintText: AppConfig.defaultLiveApiBaseUrl,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(''),
            child: const Text('Reset Default'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Save & Retry'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && context.mounted) {
      await provider.updateServerUrl(result.isEmpty ? null : result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final auth = context.watch<AuthProvider>();
    _bootstrapDashboardIfNeeded(auth);
    final now = (widget.clock ?? DateTime.now)();
    final greeting = greetingForTime(now);
    final userName = _resolveUserName(auth, provider);
    final hPad = ResponsiveUtils.isCompact(context) ? 14.0 : 20.0;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primaryBlue,
        onRefresh: provider.refreshAllDashboardData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DashboardLandscapeHeader(
                greeting: greeting,
                userName: userName,
                unreadAlertCount: provider.unreadAlertCount,
                isOfflineSession: auth.isOfflineSession || provider.isOffline,
                selectedTaluka: provider.selectedTaluka,
                locationLabel: provider.locationLabel,
                locationStatus: provider.locationStatus,
                isRefreshingLocation: provider.isRefreshingLocation,
                onOpenNotifications: () =>
                    _openNotifications(context, provider),
                onOpenProfile: () => _openProfile(provider),
                onRefreshLocation: () => provider.refreshLocation(
                  requestPermissionIfNeeded: true,
                ),
                onSelectTaluka: () => _showTalukaPicker(context, provider),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 24),
                child: ResponsiveContentContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _LocationPermissionIssueBanner(
                        locationStatus: provider.locationStatus,
                        errorMessage: provider.locationErrorMessage,
                        onRefreshLocation: () => provider.refreshLocation(
                          requestPermissionIfNeeded: true,
                        ),
                        onOpenAppSettings: provider.openLocationAppSettings,
                        onOpenLocationSettings:
                            provider.openDeviceLocationSettings,
                        onSelectTaluka: () =>
                            _showTalukaPicker(context, provider),
                      ),
                      OfflineSyncBanner(
                        networkStatus: provider.networkStatus,
                        backendAvailability: provider.backendAvailability,
                        isSyncing: provider.isBackgroundSyncing,
                        pendingCount: provider.pendingSyncCount,
                        failedCount: provider.failedSyncCount,
                        lastSyncAt: provider.lastSyncAt,
                        isShowingCachedData: provider.isOffline &&
                            (provider.weather != null ||
                                provider.floodRisk != null),
                        onRetrySync: () {
                          if (provider.pendingSyncCount > 0 ||
                              provider.failedSyncCount > 0) {
                            provider.syncPendingNow();
                          } else {
                            provider.refreshAllDashboardData();
                          }
                        },
                      ),
                      WeatherAndFloodSection(
                        taluka: provider.selectedTaluka,
                        weatherState: provider.weatherState,
                        weather: provider.weather,
                        weatherError: provider.weatherError,
                        floodRiskState: provider.floodRiskState,
                        floodRisk: provider.floodRisk,
                        floodRiskError: provider.floodRiskError,
                        isOfflineSession:
                            auth.isOfflineSession || provider.isOffline,
                        clock: widget.clock,
                        onRetryWeather: () => provider.loadWeather(
                          provider.selectedTaluka,
                          force: true,
                        ),
                        onRetryFlood: () => provider.loadFloodRisk(
                          provider.selectedTaluka,
                          force: true,
                        ),
                        onConfigureServer: () =>
                            _showServerConfigDialog(context, provider),
                      ),
                      const SizedBox(height: 14),
                      ActiveAlertsSection(
                        taluka: provider.selectedTaluka,
                        alertsState: provider.alertsState,
                        alerts: provider.alerts,
                        districtAlerts: provider.districtAlerts,
                        error: provider.alertsError,
                        onRetry: () => provider.loadAlerts(
                          provider.selectedTaluka,
                          force: true,
                        ),
                        onViewAll: () => _openNotifications(context, provider),
                        onViewAlertDetails: (alert) =>
                            _showAlertDetails(context, alert),
                      ),
                      const SizedBox(height: 14),
                      QuickActionsSection(
                        sosDescription: provider.sosDescription,
                        emergencyHelplines: provider.jurisdictionHelplines,
                        helplineSubtitle: provider.isRatnagiriDistrict
                            ? '24x7 ${provider.selectedTaluka}, District EOC & National Helplines'
                            : '24x7 National & State Emergency Helplines',
                        taluka: provider.selectedTaluka,
                        currentLat: provider.currentLat,
                        currentLong: provider.currentLong,
                        sosDeliveryStatus: provider.sosDeliveryStatus,
                        lastSosId: provider.lastSosId,
                        lastSosLocationSummary: provider.lastSosLocationSummary,
                        lastSosError: provider.lastSosError,
                        enableRipple: provider.currentTabIndex == 0,
                        onTriggerSos: () =>
                            _confirmAndSendSosFromHome(context, provider),
                        onRetrySos: () => provider.pendingSosOps.isNotEmpty
                            ? provider.syncPendingNow()
                            : _confirmAndSendSosFromHome(context, provider),
                        onOpenSos: () =>
                            Navigator.of(context).pushNamed(AppRoutes.sos),
                        onOpenReportIncident: () => provider.setTabIndex(2),
                        onOpenSafeZones: () => provider.setTabIndex(3),
                        onOpenDisasterMap: () => provider.setTabIndex(1),
                      ),
                      const SizedBox(height: 18),
                      SafetyTipsSection(
                        selectedCategory: provider.selectedSafetyCategory,
                        doTips: provider.safetyDoTips,
                        dontTips: provider.safetyDontTips,
                        onSelectCategory: provider.setSafetyCategory,
                        onViewAll: () => _openAllSafetyTips(context, provider),
                      ),
                      const SizedBox(height: 14),
                      _LostFoundShortcutCard(
                        taluka: provider.selectedTaluka,
                        onTap: () => Navigator.of(context)
                            .pushNamed(AppRoutes.lostFound),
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

class _DashboardLandscapeHeader extends StatelessWidget {
  const _DashboardLandscapeHeader({
    required this.greeting,
    required this.userName,
    required this.unreadAlertCount,
    required this.isOfflineSession,
    required this.selectedTaluka,
    required this.locationLabel,
    required this.locationStatus,
    required this.isRefreshingLocation,
    required this.onOpenNotifications,
    required this.onOpenProfile,
    required this.onRefreshLocation,
    required this.onSelectTaluka,
  });

  final String greeting;
  final String userName;
  final int unreadAlertCount;
  final bool isOfflineSession;
  final String selectedTaluka;
  final String? locationLabel;
  final LocationStateStatus locationStatus;
  final bool isRefreshingLocation;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenProfile;
  final VoidCallback onRefreshLocation;
  final VoidCallback onSelectTaluka;

  @override
  Widget build(BuildContext context) {
    final isIssue = locationStatus == LocationStateStatus.denied ||
        locationStatus == LocationStateStatus.deniedForever ||
        locationStatus == LocationStateStatus.serviceDisabled ||
        locationStatus == LocationStateStatus.error;

    final hasSavedPlace = locationLabel != null && locationLabel!.isNotEmpty;
    final displayPlace =
        hasSavedPlace ? locationLabel! : '$selectedTaluka, Maharashtra';
    final isBlockingDetect =
        locationStatus == LocationStateStatus.loading && !hasSavedPlace;

    return Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            AppConstants.headerLandscapeAssetPath,
            fit: BoxFit.cover,
            alignment: Alignment.centerRight,
            cacheWidth: 1100,
            errorBuilder: (_, _, _) => Container(
              color: AppColors.primaryBlueSoft,
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  AppColors.background.withValues(alpha: 0.94),
                  AppColors.background.withValues(alpha: 0.72),
                  AppColors.background.withValues(alpha: 0.16),
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 34,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.background.withValues(alpha: 0.0),
                  AppColors.background,
                ],
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: ResponsiveContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Icon(
                          Icons.location_on_rounded,
                          color: AppColors.primaryBlue,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '$greeting,',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w500,
                                        fontSize: 13.5,
                                      ),
                                ),
                                if (isOfflineSession)
                                  const StatusBadge(
                                    label: 'Offline',
                                    color: AppColors.warningOrange,
                                    backgroundColor:
                                        AppColors.warningOrangeSoft,
                                    showDot: true,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            Text(
                              userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(
                                    color: AppColors.primaryNavy,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 20,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      _HeaderIconButton(
                        tooltip: 'Notifications',
                        onTap: onOpenNotifications,
                        badgeCount: unreadAlertCount,
                        child: const Icon(
                          Icons.notifications_none_rounded,
                          size: 21,
                          color: AppColors.primaryNavy,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _HeaderIconButton(
                        tooltip: 'Profile',
                        onTap: onOpenProfile,
                        child: const Icon(
                          Icons.person_outline_rounded,
                          size: 21,
                          color: AppColors.primaryNavy,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final showSystemPill = constraints.maxWidth >= 420;
                      return Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: Row(
                              children: [
                                Flexible(
                                  child: InkWell(
                                    onTap: onSelectTaluka,
                                    borderRadius: BorderRadius.circular(10),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                        horizontal: 2,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isIssue
                                                ? Icons.location_off_outlined
                                                : Icons.location_on_outlined,
                                            size: 16,
                                            color: isIssue
                                                ? AppColors.warningOrange
                                                : AppColors.primaryBlue,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              isBlockingDetect
                                                  ? 'Detecting location...'
                                                  : displayPlace,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall
                                                  ?.copyWith(
                                                    color:
                                                        AppColors.primaryNavy,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 17,
                                            color: AppColors.textSecondary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                if (isBlockingDetect || isRefreshingLocation)
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: AppColors.primaryBlue,
                                    ),
                                  )
                                else
                                  Tooltip(
                                    message: 'Refresh GPS location',
                                    child: InkWell(
                                      onTap: onRefreshLocation,
                                      borderRadius: BorderRadius.circular(12),
                                      child: const Padding(
                                        padding: EdgeInsets.all(4),
                                        child: Icon(
                                          Icons.my_location_rounded,
                                          size: 15,
                                          color: AppColors.primaryNavy,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (showSystemPill) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryNavy
                                      .withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      color: Colors.white,
                                      size: 13,
                                    ),
                                    SizedBox(width: 5),
                                    Flexible(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Konkan Disaster Alert System',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              height: 1.15,
                                            ),
                                          ),
                                          Text(
                                            'Stay Safe • Stay Prepared',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Color(0xFFD6E4F5),
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w500,
                                              height: 1.15,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.badgeCount = 0,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x18102A43),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.white.withValues(alpha: 0.92),
              shape: const CircleBorder(
                side: BorderSide(color: Color(0x33FFFFFF)),
              ),
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(child: child),
                ),
              ),
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: AppColors.emergencyRed,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LocationPermissionIssueBanner extends StatelessWidget {
  const _LocationPermissionIssueBanner({
    required this.locationStatus,
    required this.errorMessage,
    required this.onRefreshLocation,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
    required this.onSelectTaluka,
  });

  final LocationStateStatus locationStatus;
  final String? errorMessage;
  final VoidCallback onRefreshLocation;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onOpenLocationSettings;
  final VoidCallback onSelectTaluka;

  @override
  Widget build(BuildContext context) {
    final isIssue = locationStatus == LocationStateStatus.denied ||
        locationStatus == LocationStateStatus.deniedForever ||
        locationStatus == LocationStateStatus.serviceDisabled ||
        locationStatus == LocationStateStatus.error;

    if (!isIssue || errorMessage == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              errorMessage!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (locationStatus == LocationStateStatus.deniedForever)
                  OutlinedButton(
                    onPressed: onOpenAppSettings,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    child: const Text('Open Settings'),
                  )
                else if (locationStatus == LocationStateStatus.serviceDisabled)
                  OutlinedButton(
                    onPressed: onOpenLocationSettings,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    child: const Text('Enable Location'),
                  )
                else
                  OutlinedButton(
                    onPressed: onRefreshLocation,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    child: const Text('Retry GPS'),
                  ),
                TextButton(
                  onPressed: onSelectTaluka,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text('Select Taluka'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LostFoundShortcutCard extends StatelessWidget {
  const _LostFoundShortcutCard({
    required this.taluka,
    required this.onTap,
  });

  final String taluka;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlueSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.groups_rounded,
                    color: AppColors.primaryBlue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Community Lost & Found',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppColors.primaryNavy,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Report or search lost & found items in $taluka',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AlertDetailSheet extends StatelessWidget {
  const _AlertDetailSheet({required this.alert});

  final DisasterAlert alert;

  Future<void> _callHelpline(BuildContext context, String number) async {
    final cleaned = number.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    final launched = await launchUrl(uri);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Helpline: $number')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final (label, color, softColor) = switch (alert.severity) {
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

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: StatusBadge(
                    label: '$label • ${alert.disasterType}',
                    color: color,
                    backgroundColor: softColor,
                    showDot: true,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              alert.title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              '${alert.taluka} • ${alert.basin} • ${alert.issuedAtLabel} • ${alert.issuingAuthority}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w500,
                  ),
            ),
            const SizedBox(height: 12),
            Text(
              alert.description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.primaryNavy,
                  ),
            ),
            if (alert.shelterDestination.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.safeGreenSoft,
                  borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      size: 18,
                      color: AppColors.safeGreen,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Nearest Safe Shelter: ${alert.shelterDestination}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.primaryNavy,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _callHelpline(context, alert.helpline),
                    icon: const Icon(Icons.call_outlined, size: 18),
                    label: Text('Call ${alert.helpline}'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
