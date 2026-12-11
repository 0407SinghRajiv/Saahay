import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';

/// Official SAHAAY brand logo widget.
///
/// Renders the official transparent SAHAAY emblem without cropping,
/// distorting, or recoloring the artwork.
class SahaayBrandLogo extends StatelessWidget {
  const SahaayBrandLogo({
    super.key,
    this.size = 48,
    this.showBorder = true,
    this.backgroundColor = AppColors.surface,
    this.padding,
    this.elevation = true,
  });

  /// Reference visual size. For framed badges this sets the container height
  /// and proportional width; for unframed logos this sets the image height.
  final double size;

  /// When true, renders the logo inside a clean white surface badge so the
  /// navy wordmark and shield maintain high contrast on any background.
  final bool showBorder;

  /// Container surface color when [showBorder] is true.
  final Color backgroundColor;

  /// Optional inner padding when [showBorder] is true.
  final EdgeInsetsGeometry? padding;

  /// Whether to render subtle elevation shadow when [showBorder] is true.
  final bool elevation;

  /// Original asset aspect ratio (1024 x 783).
  static const double logoAspectRatio = 1024 / 783;

  /// Normalized center of the location pin head within the logo asset.
  static const Alignment pinCenterAlignment = Alignment(0.0, -0.636);

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final targetDecodeWidth =
        (size * logoAspectRatio * dpr).round().clamp(96, 512);

    final logoImage = Image.asset(
      AppConstants.logoAssetPath,
      cacheWidth: targetDecodeWidth,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: '${AppConstants.appName} Official Logo',
    );

    if (!showBorder) {
      return SizedBox(
        height: size,
        width: size * logoAspectRatio,
        child: logoImage,
      );
    }

    final resolvedPadding = padding ?? EdgeInsets.all(size * 0.14);

    return Container(
      height: size,
      width: size * 1.18,
      padding: resolvedPadding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(size * 0.22),
        border: Border.all(
          color: AppColors.borderStrong,
          width: 1,
        ),
      ),
      child: Center(child: logoImage),
    );
  }
}
