import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/safety_tip_model.dart';
import '../../../widgets/section_header.dart';

/// "Stay Safe, Stay Prepared" section reusing the SAHAAY website's
/// What to Do (green) and What Not to Do (red) guidance across disaster types.
class SafetyTipsSection extends StatefulWidget {
  const SafetyTipsSection({
    super.key,
    required this.selectedCategory,
    required this.doTips,
    required this.dontTips,
    required this.onSelectCategory,
    required this.onViewAll,
  });

  final SafetyDisasterCategory selectedCategory;
  final List<SafetyTipItem> doTips;
  final List<SafetyTipItem> dontTips;
  final ValueChanged<SafetyDisasterCategory> onSelectCategory;
  final VoidCallback onViewAll;

  @override
  State<SafetyTipsSection> createState() => _SafetyTipsSectionState();
}

class _SafetyTipsSectionState extends State<SafetyTipsSection> {
  bool _showWhatToDo = true;

  @override
  Widget build(BuildContext context) {
    final activeTips = _showWhatToDo ? widget.doTips : widget.dontTips;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Stay Safe, Stay Prepared',
          actionLabel: 'View All',
          onActionTap: widget.onViewAll,
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: SafetyDisasterCategory.values.map((category) {
              final selected = category == widget.selectedCategory;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(category.label),
                  selected: selected,
                  onSelected: (_) => widget.onSelectCategory(category),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SegmentTab(
                          label: 'What to Do',
                          dotColor: AppColors.safeGreen,
                          selected: _showWhatToDo,
                          onTap: () => setState(() => _showWhatToDo = true),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _SegmentTab(
                          label: 'What Not to Do',
                          dotColor: AppColors.emergencyRed,
                          selected: !_showWhatToDo,
                          onTap: () => setState(() => _showWhatToDo = false),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: AppMotion.fast,
                  switchInCurve: AppMotion.easeOut,
                  switchOutCurve: AppMotion.easeOut,
                  child: Column(
                    key: ValueKey('${widget.selectedCategory.name}_$_showWhatToDo'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: activeTips.take(4).map((tip) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _SafetyTipRow(
                          tip: tip,
                          isDo: _showWhatToDo,
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.label,
    required this.dotColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color dotColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        curve: AppMotion.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: selected ? Border.all(color: AppColors.border) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? AppColors.primaryNavy
                          : AppColors.textSecondary,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyTipRow extends StatelessWidget {
  const _SafetyTipRow({
    required this.tip,
    required this.isDo,
  });

  final SafetyTipItem tip;
  final bool isDo;

  @override
  Widget build(BuildContext context) {
    final color = isDo ? AppColors.safeGreen : AppColors.emergencyRed;
    final softColor =
        isDo ? AppColors.safeGreenSoft : AppColors.emergencyRedSoft;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: softColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusTag),
          ),
          child: Icon(
            isDo ? Icons.check_rounded : Icons.close_rounded,
            size: 15,
            color: color,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            tip.text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.primaryNavy,
                  fontSize: 13.5,
                  height: 1.4,
                ),
          ),
        ),
      ],
    );
  }
}
