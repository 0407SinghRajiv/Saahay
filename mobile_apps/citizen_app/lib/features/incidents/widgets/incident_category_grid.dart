import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../models/incident_category_option.dart';

/// Responsive 2-column grid of selectable incident category cards styled for
/// SAHAAY with smooth, lightweight selection feedback.
class IncidentCategoryGrid extends StatelessWidget {
  const IncidentCategoryGrid({
    super.key,
    required this.selectedId,
    required this.onSelected,
    this.options = IncidentCategoryOption.all,
  });

  final IncidentCategoryId? selectedId;
  final ValueChanged<IncidentCategoryOption> onSelected;
  final List<IncidentCategoryOption> options;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final extraHeight = textScale > 1.0 ? (textScale - 1.0) * 44.0 : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = constraints.maxWidth >= 560 ? 14.0 : 12.0;
        final cardHeight = (constraints.maxWidth >= 560 ? 132.0 : 126.0) +
            extraHeight;

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: options.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: cardHeight,
          ),
          itemBuilder: (context, index) {
            final option = options[index];
            return _IncidentCategoryCard(
              key: ValueKey('incident_card_${option.id.name}'),
              option: option,
              selected: option.id == selectedId,
              onTap: () => onSelected(option),
            );
          },
        );
      },
    );
  }
}

class _IncidentCategoryCard extends StatefulWidget {
  const _IncidentCategoryCard({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final IncidentCategoryOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_IncidentCategoryCard> createState() => _IncidentCategoryCardState();
}

class _IncidentCategoryCardState extends State<_IncidentCategoryCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final option = widget.option;

    return Semantics(
      button: true,
      selected: selected,
      label: option.label,
      child: AnimatedScale(
        scale: _pressed ? AppMotion.pressScale : 1.0,
        duration: AppMotion.fast,
        curve: AppMotion.easeOut,
        child: GestureDetector(
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppMotion.fast,
            curve: AppMotion.easeOut,
            decoration: BoxDecoration(
              color: selected ? AppColors.primaryBlueSoft : AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusCard),
              border: Border.all(
                color: selected ? AppColors.primaryBlue : AppColors.border,
                width: selected ? 1.8 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: selected
                      ? AppColors.primaryBlue.withValues(alpha: 0.14)
                      : const Color(0x0D102A43),
                  blurRadius: selected ? 12 : 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 10,
                  right: 10,
                  child: AnimatedOpacity(
                    opacity: selected ? 1.0 : 0.0,
                    duration: AppMotion.fast,
                    curve: AppMotion.easeOut,
                    child: AnimatedScale(
                      scale: selected ? 1.0 : 0.75,
                      duration: AppMotion.fast,
                      curve: AppMotion.easeOut,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryBlue,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: AppMotion.fast,
                          curve: AppMotion.easeOut,
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryBlue
                                : option.iconBackgroundColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            option.icon,
                            size: 25,
                            color: selected ? Colors.white : option.iconColor,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          option.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    color: selected
                                        ? AppColors.primaryBlue
                                        : AppColors.primaryNavy,
                                    fontWeight: FontWeight.w600,
                                    height: 1.25,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
