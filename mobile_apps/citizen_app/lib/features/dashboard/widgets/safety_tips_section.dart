import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/safety_tip_model.dart';

/// "Stay Safe, Stay Prepared" section matching the reference dashboard with
/// horizontally scrollable disaster category pills (Flood, Landslide, Cyclone,
/// Heavy Rain, Heatwave) and dynamic What to Do / What Not to Do guidance.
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

class _SafetyTipsSectionState extends State<SafetyTipsSection>
    with SingleTickerProviderStateMixin {
  static const int _maxPreviewTips = 3;

  late final AnimationController _transitionController;
  late final Animation<double> _opacityAnimation;
  late final Animation<Offset> _slideAnimation;

  bool _targetShowWhatToDo = true;
  bool _displayedShowWhatToDo = true;
  late SafetyDisasterCategory _targetCategory;
  late SafetyDisasterCategory _displayedCategory;
  late List<SafetyTipItem> _displayedTips;

  @override
  void initState() {
    super.initState();
    _targetCategory = widget.selectedCategory;
    _displayedCategory = widget.selectedCategory;
    _displayedTips = _resolveTipsFor(_displayedShowWhatToDo);

    _transitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 115),
      reverseDuration: const Duration(milliseconds: 85),
      value: 1.0,
    )..addStatusListener(_handleTransitionStatus);

    final curved = CurvedAnimation(
      parent: _transitionController,
      curve: AppMotion.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _opacityAnimation = curved;
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void didUpdateWidget(covariant SafetyTipsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedCategory != _targetCategory) {
      _targetCategory = widget.selectedCategory;
      _startSequentialTransition();
    } else if (_targetCategory == _displayedCategory &&
        (oldWidget.doTips != widget.doTips ||
            oldWidget.dontTips != widget.dontTips)) {
      _displayedTips = _resolveTipsFor(_displayedShowWhatToDo);
    }
  }

  @override
  void dispose() {
    _transitionController
      ..removeStatusListener(_handleTransitionStatus)
      ..dispose();
    super.dispose();
  }

  List<SafetyTipItem> _resolveTipsFor(bool showWhatToDo) {
    final source = showWhatToDo ? widget.doTips : widget.dontTips;
    return source.take(_maxPreviewTips).toList(growable: false);
  }

  void _selectSegment(bool showWhatToDo) {
    if (_targetShowWhatToDo == showWhatToDo &&
        _displayedShowWhatToDo == showWhatToDo &&
        _transitionController.status == AnimationStatus.completed) {
      return;
    }

    setState(() {
      _targetShowWhatToDo = showWhatToDo;
    });
    _startSequentialTransition();
  }

  void _startSequentialTransition() {
    final matchesDisplayed = _targetShowWhatToDo == _displayedShowWhatToDo &&
        _targetCategory == _displayedCategory;

    if (matchesDisplayed) {
      if (_transitionController.value < 1.0) {
        _transitionController.forward();
      }
      return;
    }

    if (_transitionController.value == 0.0) {
      _swapDisplayedContentAndFadeIn();
    } else {
      _transitionController.reverse();
    }
  }

  void _handleTransitionStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.dismissed) {
      _swapDisplayedContentAndFadeIn();
    }
  }

  void _swapDisplayedContentAndFadeIn() {
    setState(() {
      _displayedShowWhatToDo = _targetShowWhatToDo;
      _displayedCategory = _targetCategory;
      _displayedTips = _resolveTipsFor(_displayedShowWhatToDo);
    });
    _transitionController.forward();
  }

  (IconData icon, Color color) _categoryVisual(SafetyDisasterCategory cat) {
    return switch (cat) {
      SafetyDisasterCategory.flood => (
          Icons.waves_rounded,
          AppColors.primaryBlue,
        ),
      SafetyDisasterCategory.landslide => (
          Icons.landslide_rounded,
          const Color(0xFF7C3AED),
        ),
      SafetyDisasterCategory.cyclone => (
          Icons.cyclone_rounded,
          const Color(0xFF475569),
        ),
      SafetyDisasterCategory.heavyRain => (
          Icons.grain_rounded,
          const Color(0xFF0284C7),
        ),
      SafetyDisasterCategory.heatwave => (
          Icons.wb_sunny_rounded,
          AppColors.warningOrange,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                color: AppColors.safeGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.verified_user_rounded,
                size: 15,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Stay Safe, Stay Prepared',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.primaryNavy,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            TextButton(
              onPressed: widget.onViewAll,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('View All'),
                  SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 16),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: SafetyDisasterCategory.values.map((category) {
              final selected = category == widget.selectedCategory;
              final (catIcon, catColor) = _categoryVisual(category);
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Material(
                  color: selected ? AppColors.primaryBlue : AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                    side: BorderSide(
                      color: selected
                          ? AppColors.primaryBlue
                          : AppColors.borderStrong,
                    ),
                  ),
                  child: InkWell(
                    onTap: () => widget.onSelectCategory(category),
                    borderRadius: BorderRadius.circular(22),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            catIcon,
                            size: 16,
                            color: selected ? Colors.white : catColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            category.label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? Colors.white
                                  : AppColors.primaryNavy,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFEAF2FC),
                Color(0xFFF6FAFF),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.primaryBlue.withValues(alpha: 0.14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.lightbulb_rounded,
                      size: 20,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${widget.selectedCategory.label} Safety Tips',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  InkWell(
                    onTap: widget.onViewAll,
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _SegmentTab(
                        label: 'What to Do',
                        dotColor: AppColors.safeGreen,
                        selected: _targetShowWhatToDo,
                        onTap: () => _selectSegment(true),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _SegmentTab(
                        label: 'What Not to Do',
                        dotColor: AppColors.emergencyRed,
                        selected: !_targetShowWhatToDo,
                        onTap: () => _selectSegment(false),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ClipRect(
                child: AnimatedSize(
                  duration: AppMotion.fast,
                  curve: AppMotion.easeOut,
                  alignment: Alignment.topCenter,
                  child: FadeTransition(
                    opacity: _opacityAnimation,
                    child: SlideTransition(
                      position: _slideAnimation,
                      child: Column(
                        key: ValueKey(
                          '${_displayedCategory.name}_$_displayedShowWhatToDo',
                        ),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: List.generate(_displayedTips.length, (index) {
                          final tip = _displayedTips[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (index > 0)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  child: Divider(
                                    height: 1,
                                    color: AppColors.border,
                                  ),
                                ),
                              _SafetyTipRow(
                                tip: tip,
                                isDo: _displayedShowWhatToDo,
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            ],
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
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        curve: AppMotion.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryBlueSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 8,
              height: 8,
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
            size: 14,
            color: color,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            tip.text,
            softWrap: true,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.primaryNavy,
                  fontSize: 13,
                  height: 1.4,
                ),
          ),
        ),
      ],
    );
  }
}
