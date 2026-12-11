import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// SAHAAY Command shield emblem.
class SahaayCommandLogo extends StatelessWidget {
  const SahaayCommandLogo({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryNavy, AppColors.primaryBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.26),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.28),
          width: 1.5,
        ),
      ),
      child: Icon(
        Icons.admin_panel_settings_rounded,
        color: Colors.white,
        size: size * 0.56,
      ),
    );
  }
}
