import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/safety_tip_model.dart';
import '../../../widgets/section_header.dart';

/// "Stay Safe, Stay Prepared" section with horizontally scrollable disaster
/// categories and a sequential fade transition between What to Do and
/// What Not to Do so old and new tip text never overlap.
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

  @override
  Widget build(BuildContext context) {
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
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => widget.onSelectCategory(category),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusInner),
            border: Border.all(color: AppColors.border),
          ),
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
              const SizedBox(height: 16),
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
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Divider(height: 1),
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AppColors.border : Colors.transparent,
          ),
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
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            tip.text,
            softWrap: true,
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
