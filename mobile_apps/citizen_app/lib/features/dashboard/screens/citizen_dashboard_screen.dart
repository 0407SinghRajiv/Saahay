import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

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
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';
import '../../safety_tips/screens/safety_tips_screen.dart';
import '../widgets/active_alerts_section.dart';
import '../widgets/quick_actions_section.dart';
import '../widgets/safety_tips_section.dart';
import '../widgets/weather_flood_section.dart';

/// Main Home Dashboard for the SAHAAY Citizen Mobile App.
///
/// Section order:
/// 1. Top Header (time-based greeting, user name, notifications badge, profile)
/// 2. Current location bar + Weather & Flood Risk cohesive dashboard
/// 3. Active Disaster Alerts
/// 4. Emergency Quick Actions (SOS + 4 actions)
/// 5. Safety Tips ("Stay Safe, Stay Prepared" — What to Do / What Not to Do)
class CitizenDashboardScreen extends StatefulWidget {
  const CitizenDashboardScreen({super.key, this.clock});

  /// Optional clock override for deterministic time-of-day greeting tests.
  final DateTime Function()? clock;

  @override
  State<CitizenDashboardScreen> createState() => _CitizenDashboardScreenState();
}

class _CitizenDashboardScreenState extends State<CitizenDashboardScreen> {
  @override
  void initState() {
    super.initState();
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

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final auth = context.watch<AuthProvider>();
    final now = (widget.clock ?? DateTime.now)();
    final greeting = greetingForTime(now);
    final userName = _resolveUserName(auth, provider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primaryBlue,
          onRefresh: provider.refreshAllDashboardData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ResponsiveUtils.pagePadding(context),
            child: ResponsiveContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DashboardTopHeader(
                    greeting: greeting,
                    userName: userName,
                    unreadAlertCount: provider.unreadAlertCount,
                    isOfflineSession: auth.isOfflineSession,
                    onOpenNotifications: () =>
                        _openNotifications(context, provider),
                    onOpenProfile: () => _openProfile(provider),
                  ),
                  const SizedBox(height: 16),
                  _LocationBanner(
                    selectedTaluka: provider.selectedTaluka,
                    locationLabel: provider.locationLabel,
                    locationStatus: provider.locationStatus,
                    errorMessage: provider.locationErrorMessage,
                    onRefreshLocation: () => provider.refreshLocation(
                      requestPermissionIfNeeded: true,
                    ),
                    onOpenAppSettings: provider.openLocationAppSettings,
                    onOpenLocationSettings: provider.openDeviceLocationSettings,
                    onSelectTaluka: () => _showTalukaPicker(context, provider),
                  ),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: 'Weather & Flood Watch',
                    actionLabel: provider.selectedTaluka,
                    onActionTap: () => _showTalukaPicker(context, provider),
                  ),
                  const SizedBox(height: 12),
                  WeatherAndFloodSection(
                    taluka: provider.selectedTaluka,
                    weatherState: provider.weatherState,
                    weather: provider.weather,
                    weatherError: provider.weatherError,
                    floodRiskState: provider.floodRiskState,
                    floodRisk: provider.floodRisk,
                    floodRiskError: provider.floodRiskError,
                    onRetryWeather: () => provider.loadWeather(
                      provider.selectedTaluka,
                      force: true,
                    ),
                    onRetryFlood: () => provider.loadFloodRisk(
                      provider.selectedTaluka,
                      force: true,
                    ),
                  ),
                  const SizedBox(height: 24),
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
                  const SizedBox(height: 24),
                  QuickActionsSection(
                    onOpenSos: () =>
                        Navigator.of(context).pushNamed(AppRoutes.sos),
                    onOpenReportIncident: () => provider.setTabIndex(2),
                    onOpenSafeZones: () => provider.setTabIndex(3),
                    onOpenDisasterMap: () => provider.setTabIndex(1),
                  ),
                  const SizedBox(height: 24),
                  SafetyTipsSection(
                    selectedCategory: provider.selectedSafetyCategory,
                    doTips: provider.safetyDoTips,
                    dontTips: provider.safetyDontTips,
                    onSelectCategory: provider.setSafetyCategory,
                    onViewAll: () => _openAllSafetyTips(context, provider),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardTopHeader extends StatelessWidget {
  const _DashboardTopHeader({
    required this.greeting,
    required this.userName,
    required this.unreadAlertCount,
    required this.isOfflineSession,
    required this.onOpenNotifications,
    required this.onOpenProfile,
  });

  final String greeting;
  final String userName;
  final int unreadAlertCount;
  final bool isOfflineSession;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final initial =
        userName.isNotEmpty ? userName[0].toUpperCase() : 'C';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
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
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  if (isOfflineSession)
                    const StatusBadge(
                      label: 'Offline',
                      color: AppColors.warningOrange,
                      backgroundColor: AppColors.warningOrangeSoft,
                      showDot: true,
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                userName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppColors.primaryNavy,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _HeaderIconButton(
          tooltip: 'Notifications',
          onTap: onOpenNotifications,
          badgeCount: unreadAlertCount,
          child: const Icon(
            Icons.notifications_none_rounded,
            size: 22,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(width: 8),
        _HeaderIconButton(
          tooltip: 'Profile',
          onTap: onOpenProfile,
          child: Text(
            initial,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: AppColors.primaryNavy,
                  fontWeight: FontWeight.w600,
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
          Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              side: const BorderSide(color: AppColors.border),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(child: child),
              ),
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: AppColors.emergencyRed,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.background, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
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

class _LocationBanner extends StatelessWidget {
  const _LocationBanner({
    required this.selectedTaluka,
    required this.locationLabel,
    required this.locationStatus,
    required this.errorMessage,
    required this.onRefreshLocation,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
    required this.onSelectTaluka,
  });

  final String selectedTaluka;
  final String? locationLabel;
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

    final displayPlace = (locationLabel != null && locationLabel!.isNotEmpty)
        ? locationLabel!
        : '$selectedTaluka, Maharashtra';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isIssue
                    ? Icons.location_off_outlined
                    : Icons.location_on_outlined,
                size: 18,
                color: isIssue
                    ? AppColors.warningOrange
                    : AppColors.primaryBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  locationStatus == LocationStateStatus.loading
                      ? 'Detecting current location...'
                      : displayPlace,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.primaryNavy,
                      ),
                ),
              ),
              if (locationStatus == LocationStateStatus.loading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryBlue,
                  ),
                )
              else ...[
                IconButton(
                  tooltip: 'Refresh GPS location',
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onRefreshLocation,
                  icon: const Icon(
                    Icons.my_location_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: onSelectTaluka,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Change'),
                ),
              ],
            ],
          ),
          if (isIssue && errorMessage != null) ...[
            const SizedBox(height: 8),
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
                      minimumSize: const Size(0, 34),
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
                      minimumSize: const Size(0, 34),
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
                      minimumSize: const Size(0, 34),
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
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text('Select Taluka'),
                ),
              ],
            ),
          ],
        ],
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
              '${alert.taluka} • ${alert.basin} • ${alert.issuedAtLabel}',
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
