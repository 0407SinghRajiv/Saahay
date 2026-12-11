import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Branded loading indicator with optional status label.
class LoadingIndicator extends StatelessWidget {
  const LoadingIndicator({
    super.key,
    this.label,
    this.color = AppColors.primaryBlue,
    this.size = 22,
  });

  final String? label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: color,
          ),
        ),
        if (label != null) ...[
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              label!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ],
    );
  }
}
