import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../incidents/screens/report_incident_screen.dart';
import '../../map/screens/disaster_map_screen.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../../safe_zones/screens/nearby_safe_zones_screen.dart';
import 'citizen_dashboard_screen.dart';

/// Primary 5-tab Citizen App shell with fixed bottom navigation on mobile
/// and side navigation rail on wide displays.
///
/// Tabs:
/// 0. Home
/// 1. Disaster Map
/// 2. Report
/// 3. Safe Zones
/// 4. Profile
class CitizenShellScreen extends StatelessWidget {
  const CitizenShellScreen({super.key, this.clock});

  final DateTime Function()? clock;

  static const List<_NavItem> _items = [
    _NavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    _NavItem(
      icon: Icons.map_outlined,
      activeIcon: Icons.map_rounded,
      label: 'Disaster Map',
    ),
    _NavItem(
      icon: Icons.add_circle_outline_rounded,
      activeIcon: Icons.add_circle_rounded,
      label: 'Report',
    ),
    _NavItem(
      icon: Icons.shield_outlined,
      activeIcon: Icons.shield_rounded,
      label: 'Safe Zones',
    ),
    _NavItem(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: 'Profile',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final currentIndex = provider.currentTabIndex.clamp(0, _items.length - 1);
    final useRail = !ResponsiveUtils.isCompact(context);

    final pages = [
      CitizenDashboardScreen(clock: clock),
      const DisasterMapScreen(embedded: true),
      const ReportIncidentScreen(embedded: true),
      const NearbySafeZonesScreen(embedded: true),
      const UserProfileScreen(embedded: true),
    ];

    final body = IndexedStack(
      index: currentIndex,
      children: pages,
    );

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
              destinations: _items
                  .map(
                    (item) => NavigationRailDestination(
                      icon: Icon(
                        item.icon,
                        size: 22,
                        color: AppColors.textSecondary,
                      ),
                      selectedIcon: Icon(
                        item.activeIcon,
                        size: 22,
                        color: AppColors.primaryNavy,
                      ),
                      label: Text(item.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1, color: AppColors.border),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: _PolishedBottomBar(
        items: _items,
        currentIndex: currentIndex,
        onTap: provider.setTabIndex,
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

class _PolishedBottomBar extends StatelessWidget {
  const _PolishedBottomBar({
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<_NavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: List.generate(items.length, (index) {
              final item = items[index];
              final isSelected = index == currentIndex;
              return Expanded(
                child: _BottomNavButton(
                  item: item,
                  selected: isSelected,
                  onTap: () => onTap(index),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _BottomNavButton extends StatelessWidget {
  const _BottomNavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primaryBlue : AppColors.textMuted;

    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        splashColor: AppColors.primaryBlueSoft.withValues(alpha: 0.5),
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: AppMotion.fast,
                curve: AppMotion.easeOut,
                padding: EdgeInsets.symmetric(
                  horizontal: selected ? 14 : 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primaryBlueSoft
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AnimatedScale(
                  scale: selected ? 1.04 : 1.0,
                  duration: AppMotion.fast,
                  curve: AppMotion.easeOut,
                  child: Icon(
                    selected ? item.activeIcon : item.icon,
                    size: 22,
                    color: selected ? AppColors.primaryNavy : color,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: AppMotion.fast,
                curve: AppMotion.easeOut,
                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? AppColors.primaryNavy : color,
                    ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
