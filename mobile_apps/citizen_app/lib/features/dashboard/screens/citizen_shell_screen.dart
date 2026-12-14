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
class CitizenShellScreen extends StatefulWidget {
  const CitizenShellScreen({super.key, this.clock});

  final DateTime Function()? clock;

  @override
  State<CitizenShellScreen> createState() => _CitizenShellScreenState();
}

class _CitizenShellScreenState extends State<CitizenShellScreen> {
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

  final List<bool> _visitedTabs = <bool>[true, false, false, false, false];
  late final List<Widget?> _cachedPages;

  @override
  void initState() {
    super.initState();
    _cachedPages = List<Widget?>.filled(_items.length, null);
    _cachedPages[0] = CitizenDashboardScreen(clock: widget.clock);
  }

  Widget _buildTabPage(int index) {
    return _cachedPages[index] ??= switch (index) {
      0 => CitizenDashboardScreen(clock: widget.clock),
      1 => const DisasterMapScreen(embedded: true),
      2 => const ReportIncidentScreen(embedded: true),
      3 => const NearbySafeZonesScreen(embedded: true),
      4 => const UserProfileScreen(embedded: true),
      _ => const SizedBox.shrink(),
    };
  }

  void _onSelectTab(int index) {
    if (index < 0 || index >= _items.length) return;
    if (!_visitedTabs[index]) {
      setState(() {
        _visitedTabs[index] = true;
      });
    }
    context.read<CitizenAppProvider>().setTabIndex(index);
  }

  @override
  Widget build(BuildContext context) {
    // Select only currentTabIndex so weather/alerts/location updates do not
    // rebuild the navigation shell and inactive tabs unnecessarily.
    final currentIndex = context
        .select<CitizenAppProvider, int>((p) => p.currentTabIndex)
        .clamp(0, _items.length - 1);

    if (!_visitedTabs[currentIndex]) {
      _visitedTabs[currentIndex] = true;
    }

    final useRail = !ResponsiveUtils.isCompact(context);

    final body = IndexedStack(
      index: currentIndex,
      children: List<Widget>.generate(_items.length, (index) {
        if (!_visitedTabs[index]) {
          return const SizedBox.shrink();
        }
        final isActive = index == currentIndex;
        return IgnorePointer(
          ignoring: !isActive,
          child: AnimatedOpacity(
            opacity: isActive ? 1.0 : 0.0,
            duration: AppMotion.fast,
            curve: AppMotion.easeOut,
            child: _buildTabPage(index),
          ),
        );
      }),
    );

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: currentIndex,
              onDestinationSelected: _onSelectTab,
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
        onTap: _onSelectTab,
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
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
    final color = selected ? AppColors.primaryNavy : AppColors.textMuted;

    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        splashColor: AppColors.primaryBlueSoft.withValues(alpha: 0.5),
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: AppMotion.fast,
                curve: AppMotion.easeOut,
                width: 48,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primaryBlueSoft
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  size: 20,
                  color: selected ? AppColors.primaryNavy : color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                      fontSize: 11,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: color,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
