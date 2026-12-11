import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/safety_tip_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Full safety guidelines explorer ("Stay Safe, Stay Prepared")
/// displaying What to Do and What Not to Do across all disaster categories.
class SafetyTipsScreen extends StatefulWidget {
  const SafetyTipsScreen({super.key, this.initialCategory});

  final SafetyDisasterCategory? initialCategory;

  @override
  State<SafetyTipsScreen> createState() => _SafetyTipsScreenState();
}

class _SafetyTipsScreenState extends State<SafetyTipsScreen> {
  late SafetyDisasterCategory _selectedCategory;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory ?? SafetyDisasterCategory.flood;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final doTips = provider.tipsForCategory(_selectedCategory, isDo: true);
    final dontTips = provider.tipsForCategory(_selectedCategory, isDo: false);

    return Scaffold(
      appBar: AppBar(title: const Text('Stay Safe, Stay Prepared')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: SafetyDisasterCategory.values.map((category) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(category.label),
                          selected: _selectedCategory == category,
                          onSelected: (_) =>
                              setState(() => _selectedCategory = category),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
                _GuidanceCard(
                  title: 'What to Do',
                  badgeLabel: 'Recommended',
                  accentColor: AppColors.safeGreen,
                  softColor: AppColors.safeGreenSoft,
                  isDo: true,
                  items: doTips,
                ),
                const SizedBox(height: 16),
                _GuidanceCard(
                  title: 'What Not to Do',
                  badgeLabel: 'Avoid',
                  accentColor: AppColors.emergencyRed,
                  softColor: AppColors.emergencyRedSoft,
                  isDo: false,
                  items: dontTips,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuidanceCard extends StatelessWidget {
  const _GuidanceCard({
    required this.title,
    required this.badgeLabel,
    required this.accentColor,
    required this.softColor,
    required this.isDo,
    required this.items,
  });

  final String title;
  final String badgeLabel;
  final Color accentColor;
  final Color softColor;
  final bool isDo;
  final List<SafetyTipItem> items;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(
                  label: badgeLabel,
                  color: accentColor,
                  backgroundColor: softColor,
                  showDot: true,
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: softColor,
                        borderRadius: BorderRadius.circular(AppTheme.radiusTag),
                      ),
                      child: Icon(
                        isDo ? Icons.check_rounded : Icons.close_rounded,
                        size: 16,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.text,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.primaryNavy,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
