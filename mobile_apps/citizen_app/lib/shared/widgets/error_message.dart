import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Semantic alert banner for authentication errors, role blocks, and confirmations.
class ErrorMessage extends StatelessWidget {
  const ErrorMessage({
    super.key,
    required this.message,
    this.isSuccess = false,
    this.onDismiss,
  });

  final String message;
  final bool isSuccess;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final bgColor =
        isSuccess ? AppColors.safeGreenSoft : AppColors.emergencyRedSoft;
    final accent = isSuccess ? AppColors.safeGreen : AppColors.emergencyRed;
    final icon = isSuccess
        ? Icons.check_circle_outline_rounded
        : Icons.error_outline_rounded;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(color: accent.withValues(alpha: 0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryNavy,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
              ),
            ),
            if (onDismiss != null)
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: onDismiss,
                icon: Icon(Icons.close_rounded, size: 18, color: accent),
                tooltip: 'Dismiss message',
              ),
          ],
        ),
      ),
    );
  }
}
