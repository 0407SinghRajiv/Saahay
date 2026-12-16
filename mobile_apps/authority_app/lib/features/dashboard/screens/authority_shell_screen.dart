import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/authority_app_provider.dart';
import '../../incident_management/screens/incident_management_screen.dart';
import '../../live_monitoring/screens/live_monitoring_screen.dart';
import '../../profile/screens/authority_profile_screen.dart';
import '../../sos_management/screens/sos_requests_screen.dart';
import 'authority_dashboard_screen.dart';

/// Adaptive Command Center shell for phone and tablet Android layouts.
class AuthorityShellScreen extends StatefulWidget {
  const AuthorityShellScreen({super.key});

  @override
  State<AuthorityShellScreen> createState() => _AuthorityShellScreenState();
}

class _AuthorityShellScreenState extends State<AuthorityShellScreen> {
  static const List<Widget> _pages = [
    AuthorityDashboardScreen(),
    LiveMonitoringScreen(embedded: true),
    SosRequestsScreen(embedded: true),
    IncidentManagementScreen(embedded: true),
    AuthorityProfileScreen(embedded: true),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AuthorityAppProvider>().initializeCommandCenter();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();
    final currentIndex = provider.currentTabIndex;
    final useRail = !ResponsiveUtils.isCompact(context);

    final destinations = [
      (
        icon: Icons.dashboard_outlined,
        selected: Icons.dashboard_rounded,
        label: 'Command',
        badge: 0,
      ),
      (
        icon: Icons.radar_outlined,
        selected: Icons.radar_rounded,
        label: 'Monitor',
        badge: 0,
      ),
      (
        icon: Icons.sos_rounded,
        selected: Icons.sos_rounded,
        label: 'SOS',
        badge: provider.pendingSosCount,
      ),
      (
        icon: Icons.assignment_late_outlined,
        selected: Icons.assignment_late_rounded,
        label: 'Incidents',
        badge: provider.openIncidentsCount,
      ),
      (
        icon: Icons.admin_panel_settings_outlined,
        selected: Icons.admin_panel_settings_rounded,
        label: 'Officer',
        badge: 0,
      ),
    ];

    Widget buildIcon(IconData iconData, int badge, {Color? color}) {
      final icon = Icon(iconData, color: color);
      if (badge <= 0) return icon;
      return Badge(
        label: Text('$badge'),
        backgroundColor: AppColors.emergencyRed,
        child: icon,
      );
    }

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: currentIndex,
              onDestinationSelected: provider.setTabIndex,
              labelType: NavigationRailLabelType.all,
              backgroundColor: AppColors.surface,
              indicatorColor: AppColors.primaryBlueSoft,
              destinations: destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: buildIcon(d.icon, d.badge),
                      selectedIcon: buildIcon(
                        d.selected,
                        d.badge,
                        color: AppColors.primaryNavy,
                      ),
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1, color: AppColors.border),
            Expanded(child: _pages[currentIndex]),
          ],
        ),
      );
    }

    return Scaffold(
      body: _pages[currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: provider.setTabIndex,
        destinations: destinations
            .map(
              (d) => NavigationDestination(
                icon: buildIcon(d.icon, d.badge),
                selectedIcon: buildIcon(
                  d.selected,
                  d.badge,
                  color: AppColors.primaryNavy,
                ),
                label: d.label,
              ),
            )
            .toList(),
      ),
    );
  }
}
