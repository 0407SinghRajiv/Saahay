import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Shared centered circular red SOS button with lightweight, GPU-friendly
/// concentric ripple waves.
///
/// Design notes for reliability and low-end Android devices:
/// - Keeps the 144×144 circular SOS button stationary and clearly visible.
/// - Uses a single [AnimationController] and one isolated [RepaintBoundary]
///   wrapping a [CustomPainter] so frames never rebuild surrounding widgets.
/// - Wraps the ripple layer in [IgnorePointer] so expanding waves never
///   intercept taps or accessibility focus.
/// - Respects OS reduced-motion settings ([MediaQuery.disableAnimationsOf]).
class SosRippleButton extends StatefulWidget {
  const SosRippleButton({
    super.key,
    required this.isSending,
    required this.onPressed,
    this.buttonSize = 144,
    this.maxRippleRadius = 104,
    this.ringCount = 3,
    this.enableRipple = true,
  });

  final bool isSending;
  final VoidCallback? onPressed;
  final double buttonSize;
  final double maxRippleRadius;
  final int ringCount;
  final bool enableRipple;

  @override
  State<SosRippleButton> createState() => _SosRippleButtonState();
}

class _SosRippleButtonState extends State<SosRippleButton>
    with SingleTickerProviderStateMixin {
  static const Duration _wavePeriod = Duration(milliseconds: 2400);

  late final AnimationController _controller;
  bool _animationsDisabled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _wavePeriod);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant SosRippleButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enableRipple != widget.enableRipple ||
        oldWidget.isSending != widget.isSending) {
      _syncAnimationState();
    }
  }

  void _syncAnimationState() {
    _animationsDisabled = MediaQuery.disableAnimationsOf(context);
    final shouldAnimate = widget.enableRipple && !_animationsDisabled;

    if (shouldAnimate) {
      final targetDuration = widget.isSending
          ? const Duration(milliseconds: 1600)
          : _wavePeriod;
      if (_controller.duration != targetDuration) {
        _controller.duration = targetDuration;
      }
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outerExtent = widget.maxRippleRadius * 2;
    final innerRadius = widget.buttonSize / 2;

    return Semantics(
      button: true,
      enabled: !widget.isSending && widget.onPressed != null,
      label: widget.isSending
          ? 'Sending Emergency Alert'
          : 'Send Emergency SOS',
      child: SizedBox(
        width: outerExtent,
        height: outerExtent,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Ripple layer is strictly non-interactive and isolated in its own
            // repaint layer so expanding rings cannot block button taps or
            // trigger parent rebuilds.
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size.square(outerExtent),
                  painter: _SosRipplePainter(
                    progress: _controller,
                    color: AppColors.emergencyRed,
                    innerRadius: innerRadius,
                    maxRadius: widget.maxRippleRadius,
                    ringCount: widget.ringCount,
                    isStatic: _animationsDisabled || !widget.enableRipple,
                  ),
                ),
              ),
            ),
            // Soft halo ring matching the original dedicated SOS screen.
            IgnorePointer(
              child: Container(
                width: widget.buttonSize + 24,
                height: widget.buttonSize + 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.emergencyRedSoft,
                  border: Border.all(
                    color: AppColors.emergencyRed.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ),
            // Stationary primary red circular SOS button.
            FilledButton(
              onPressed: widget.isSending ? null : widget.onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.emergencyRed,
                disabledBackgroundColor:
                    AppColors.emergencyRed.withValues(alpha: 0.65),
                foregroundColor: Colors.white,
                fixedSize: Size.square(widget.buttonSize),
                minimumSize: Size.square(widget.buttonSize),
                padding: EdgeInsets.zero,
                shape: const CircleBorder(),
                elevation: 0,
              ),
              child: widget.isSending
                  ? const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 34,
                          height: 34,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Sending...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.sos_rounded,
                          color: Colors.white,
                          size: 48,
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Send SOS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SosRipplePainter extends CustomPainter {
  _SosRipplePainter({
    required this.progress,
    required this.color,
    required this.innerRadius,
    required this.maxRadius,
    required this.ringCount,
    required this.isStatic,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final double innerRadius;
  final double maxRadius;
  final int ringCount;
  final bool isStatic;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final travel = maxRadius - innerRadius;
    if (travel <= 0) return;

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    if (isStatic) {
      // Reduced-motion fallback: calm concentric static rings.
      for (var i = 0; i < 2; i++) {
        final fraction = (i + 1) / 3;
        final radius = innerRadius + travel * fraction;
        final alpha = 0.16 * (1 - fraction * 0.55);
        strokePaint.color = color.withValues(alpha: alpha);
        canvas.drawCircle(center, radius, strokePaint);
      }
      return;
    }

    final base = progress.value;
    for (var i = 0; i < ringCount; i++) {
      final raw = (base + (i / ringCount)) % 1.0;
      final eased = Curves.easeOut.transform(raw);
      final radius = innerRadius + travel * eased;
      final fade = (1.0 - raw).clamp(0.0, 1.0);
      final strokeAlpha = 0.36 * fade;
      final fillAlpha = 0.11 * fade;

      fillPaint.color = color.withValues(alpha: fillAlpha);
      strokePaint.color = color.withValues(alpha: strokeAlpha);
      canvas.drawCircle(center, radius, fillPaint);
      canvas.drawCircle(center, radius, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SosRipplePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.innerRadius != innerRadius ||
        oldDelegate.maxRadius != maxRadius ||
        oldDelegate.ringCount != ringCount ||
        oldDelegate.isStatic != isStatic;
  }
}

/// Shared SOS confirmation dialog reused by both the Home Screen SOS section
/// and the dedicated Emergency SOS screen.
Future<bool> showSosConfirmationDialog({
  required BuildContext context,
  required String eocLabel,
  required String emergencyType,
  required int peopleCount,
  required String locationDisplay,
  String notes = '',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(
            Icons.sos_rounded,
            color: AppColors.emergencyRed,
            size: 22,
          ),
          SizedBox(width: 8),
          Expanded(child: Text('Confirm Emergency SOS')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This will capture your live GPS coordinates and transmit a critical rescue request to the $eocLabel.',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            SosConfirmDetailRow(label: 'Category', value: emergencyType),
            SosConfirmDetailRow(label: 'People', value: '$peopleCount'),
            SosConfirmDetailRow(label: 'Area', value: locationDisplay),
            if (notes.isNotEmpty)
              SosConfirmDetailRow(label: 'Notes', value: notes),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.emergencyRed,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.send_rounded, size: 16),
          label: const Text('Confirm & Send SOS'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

class SosConfirmDetailRow extends StatelessWidget {
  const SosConfirmDetailRow({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              '$label:',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared SOS status feedback banner used on both Home Screen and the
/// dedicated Emergency SOS screen.
class SosStatusBanner extends StatelessWidget {
  const SosStatusBanner({
    super.key,
    required this.status,
    required this.sosId,
    required this.locationSummary,
    required this.errorMessage,
    required this.onRetry,
    required this.onCallEmergency,
    this.showIdleBanner = true,
    this.preferCompactSuccessHeadline = false,
  });

  final SosDeliveryStatus status;
  final String? sosId;
  final String? locationSummary;
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback onCallEmergency;
  final bool showIdleBanner;

  /// When true (used on the Home Screen card), shows
  /// `"SOS Alert Sent Successfully"` as the primary headline with the ref ID
  /// underneath. When false (dedicated SOS screen), keeps the EOC confirmation
  /// headline (`"SOS Confirmed by EOC (Ref: ...)"`).
  final bool preferCompactSuccessHeadline;

  @override
  Widget build(BuildContext context) {
    if (status == SosDeliveryStatus.sending) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.warningOrangeSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.warningOrange.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.warningOrange,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sending Emergency Alert...',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Acquiring GPS coordinates and notifying the Emergency Operations Center.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (status == SosDeliveryStatus.sent) {
      final hasRef = sosId != null && sosId!.isNotEmpty;
      final headline = preferCompactSuccessHeadline
          ? 'SOS Alert Sent Successfully'
          : (hasRef
              ? 'SOS Confirmed by EOC (Ref: $sosId)'
              : 'SOS Confirmed by Emergency Operations Center');

      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.safeGreenSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.safeGreen.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: AppColors.safeGreen,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    headline,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.safeGreen,
                        ),
                  ),
                ),
              ],
            ),
            if (preferCompactSuccessHeadline && hasRef) ...[
              const SizedBox(height: 4),
              Text(
                'EOC Reference: $sosId',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryNavy,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ],
            if (!preferCompactSuccessHeadline) ...[
              const SizedBox(height: 4),
              Text(
                'SOS Alert Sent Successfully',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.safeGreen,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ],
            if (locationSummary != null) ...[
              const SizedBox(height: 4),
              Text(
                'Coordinates transmitted: $locationSummary',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryNavy,
                    ),
              ),
            ],
          ],
        ),
      );
    }

    if (status == SosDeliveryStatus.queuedOffline) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.warningOrangeSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.warningOrange.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.schedule_send_rounded,
                  size: 20,
                  color: AppColors.warningOrange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SOS Saved Offline • Not Yet Delivered',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.warningOrange,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              errorMessage ??
                  'Your SOS and GPS coordinates are stored locally and prioritized to send automatically as soon as connectivity returns. Call 112 now for urgent help.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                  ),
            ),
            if (locationSummary != null) ...[
              const SizedBox(height: 4),
              Text(
                'Saved GPS: $locationSummary',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Retry Now'),
                ),
                FilledButton.icon(
                  onPressed: onCallEmergency,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emergencyRed,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.call, size: 15),
                  label: const Text('Call 112'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (status == SosDeliveryStatus.failed) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.emergencyRedSoft,
          borderRadius: BorderRadius.circular(AppTheme.radiusInner),
          border: Border.all(
            color: AppColors.emergencyRed.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 20,
                  color: AppColors.emergencyRed,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SOS Delivery Failed',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.emergencyRed,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              errorMessage ??
                  'Unable to reach SAHAAY EOC backend. Call 112 immediately or retry.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Retry SOS'),
                ),
                FilledButton.icon(
                  onPressed: onCallEmergency,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emergencyRed,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.call, size: 15),
                  label: const Text('Call 112'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (!showIdleBanner) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusInner),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.gps_fixed_rounded,
            size: 18,
            color: AppColors.primaryBlue,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Press Send SOS to confirm and transmit your live GPS coordinates to the SAHAAY Emergency Operations Center.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared status badge text matching the active SOS delivery lifecycle.
Widget buildSosBeaconBadge(SosDeliveryStatus status) {
  return switch (status) {
    SosDeliveryStatus.sending => const StatusBadge(
        label: 'Sending Emergency Alert...',
        color: AppColors.emergencyRed,
        backgroundColor: AppColors.emergencyRedSoft,
        showDot: true,
      ),
    SosDeliveryStatus.sent => const StatusBadge(
        label: 'SOS Alert Sent Successfully',
        color: AppColors.safeGreen,
        backgroundColor: AppColors.safeGreenSoft,
        showDot: true,
      ),
    _ => const StatusBadge(
        label: 'Emergency distress beacon',
        color: AppColors.emergencyRed,
        backgroundColor: AppColors.emergencyRedSoft,
        showDot: true,
      ),
  };
}
