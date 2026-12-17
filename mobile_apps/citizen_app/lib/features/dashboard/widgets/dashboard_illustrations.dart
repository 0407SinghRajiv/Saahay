import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/flood_risk_model.dart';

/// Condition-aware 3D-styled vector weather illustration rendered with full
/// alpha transparency on the blue weather hero card.
class Weather3DIllustration extends StatelessWidget {
  const Weather3DIllustration({
    super.key,
    required this.rainfall24hMm,
    required this.humidityPercent,
    this.size = 64,
  });

  final double rainfall24hMm;
  final double humidityPercent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isStorm = rainfall24hMm >= 64.5;
    final isRain = rainfall24hMm >= 0.5;
    final isCloudy = humidityPercent >= 85.0;

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _Weather3DPainter(
          isStorm: isStorm,
          isRain: isRain,
          isCloudy: isCloudy,
        ),
      ),
    );
  }
}

class _Weather3DPainter extends CustomPainter {
  const _Weather3DPainter({
    required this.isStorm,
    required this.isRain,
    required this.isCloudy,
  });

  final bool isStorm;
  final bool isRain;
  final bool isCloudy;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (!isRain && !isCloudy) {
      // Glowing 3D sun + soft puff cloud
      final sunCenter = Offset(w * 0.42, h * 0.36);
      final sunGlow = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFE066).withValues(alpha: 0.55),
            const Color(0xFFFFB703).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: sunCenter, radius: w * 0.36));
      canvas.drawCircle(sunCenter, w * 0.36, sunGlow);

      final sunPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF099), Color(0xFFF59E0B)],
        ).createShader(Rect.fromCircle(center: sunCenter, radius: w * 0.21));
      canvas.drawCircle(sunCenter, w * 0.21, sunPaint);
    }

    // Main 3D cloud shadow
    final shadowPaint = Paint()
      ..color = const Color(0xFF0A2E66).withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final cloudPath = _buildCloudPath(w, h, dy: isRain ? -h * 0.06 : h * 0.04);
    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(cloudPath, shadowPaint);
    canvas.restore();

    // 3D Cloud gradient body
    final cloudPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isStorm
            ? [const Color(0xFFE2E8F0), const Color(0xFF94A3B8)]
            : [const Color(0xFFFFFFFF), const Color(0xFFD6E6FA)],
      ).createShader(Rect.fromLTWH(0, 0, w, h * 0.72));
    canvas.drawPath(cloudPath, cloudPaint);

    // Subtle specular highlight on top puff
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(w * 0.48, h * (isRain ? 0.28 : 0.38)),
        radius: w * 0.16,
      ),
      math.pi * 1.1,
      math.pi * 0.75,
      false,
      highlightPaint,
    );

    if (isRain) {
      final dropPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF93C5FD), Color(0xFF38BDF8)],
        ).createShader(Rect.fromLTWH(0, h * 0.58, w, h * 0.35));

      final drops = [
        Offset(w * 0.28, h * 0.70),
        Offset(w * 0.44, h * 0.78),
        Offset(w * 0.60, h * 0.70),
        Offset(w * 0.74, h * 0.76),
        Offset(w * 0.36, h * 0.88),
        Offset(w * 0.54, h * 0.89),
      ];
      for (final d in drops) {
        _drawRaindrop(canvas, d, w * 0.055, dropPaint);
      }
    }

    if (isStorm) {
      final boltPath = Path()
        ..moveTo(w * 0.52, h * 0.56)
        ..lineTo(w * 0.42, h * 0.73)
        ..lineTo(w * 0.50, h * 0.73)
        ..lineTo(w * 0.44, h * 0.90)
        ..lineTo(w * 0.61, h * 0.68)
        ..lineTo(w * 0.52, h * 0.68)
        ..close();
      canvas.drawPath(
        boltPath,
        Paint()..color = const Color(0xFFFACC15),
      );
    }
  }

  Path _buildCloudPath(double w, double h, {double dy = 0}) {
    final path = Path();
    final baseY = h * 0.62 + dy;
    path.moveTo(w * 0.22, baseY);
    path.arcToPoint(
      Offset(w * 0.26, h * 0.34 + dy),
      radius: Radius.circular(w * 0.16),
      clockwise: true,
    );
    path.arcToPoint(
      Offset(w * 0.64, h * 0.28 + dy),
      radius: Radius.circular(w * 0.21),
      clockwise: true,
    );
    path.arcToPoint(
      Offset(w * 0.82, baseY),
      radius: Radius.circular(w * 0.17),
      clockwise: true,
    );
    path.close();
    return path;
  }

  void _drawRaindrop(Canvas canvas, Offset center, double r, Paint paint) {
    final path = Path()
      ..moveTo(center.dx + r * 0.35, center.dy - r * 1.4)
      ..quadraticBezierTo(
        center.dx - r * 1.1,
        center.dy + r * 0.2,
        center.dx,
        center.dy + r * 1.1,
      )
      ..quadraticBezierTo(
        center.dx + r * 1.2,
        center.dy + r * 0.3,
        center.dx + r * 0.35,
        center.dy - r * 1.4,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _Weather3DPainter oldDelegate) {
    return oldDelegate.isStorm != isStorm ||
        oldDelegate.isRain != isRain ||
        oldDelegate.isCloudy != isCloudy;
  }
}

/// Prominent shield illustration for Flood Risk Status.
/// Uses green checkmark ONLY for verified [FloodRiskLevel.low].
class FloodRiskShieldBadge extends StatelessWidget {
  const FloodRiskShieldBadge({
    super.key,
    required this.level,
    this.size = 44,
  });

  final FloodRiskLevel level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (topColor, bottomColor, icon) = switch (level) {
      FloodRiskLevel.low => (
          const Color(0xFF22C55E),
          const Color(0xFF15803D),
          Icons.check_rounded,
        ),
      FloodRiskLevel.moderate => (
          const Color(0xFFF59E0B),
          const Color(0xFFD97706),
          Icons.priority_high_rounded,
        ),
      FloodRiskLevel.high => (
          const Color(0xFFFB923C),
          const Color(0xFFEA580C),
          Icons.warning_amber_rounded,
        ),
      FloodRiskLevel.critical => (
          const Color(0xFFEF4444),
          const Color(0xFFB91C1C),
          Icons.gpp_maybe_rounded,
        ),
      FloodRiskLevel.insufficientData => (
          const Color(0xFF94A3B8),
          const Color(0xFF64748B),
          Icons.help_outline_rounded,
        ),
    };

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _ShieldPainter(
              topColor: topColor,
              bottomColor: bottomColor,
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: size * 0.04),
            child: Icon(
              icon,
              color: Colors.white,
              size: size * 0.50,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShieldPainter extends CustomPainter {
  const _ShieldPainter({
    required this.topColor,
    required this.bottomColor,
  });

  final Color topColor;
  final Color bottomColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(w * 0.5, h * 0.05)
      ..lineTo(w * 0.88, h * 0.20)
      ..cubicTo(
        w * 0.88,
        h * 0.56,
        w * 0.72,
        h * 0.82,
        w * 0.5,
        h * 0.95,
      )
      ..cubicTo(
        w * 0.28,
        h * 0.82,
        w * 0.12,
        h * 0.56,
        w * 0.12,
        h * 0.20,
      )
      ..close();

    canvas.drawShadow(path, bottomColor.withValues(alpha: 0.35), 4, false);

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [topColor, bottomColor],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(path, paint);

    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _ShieldPainter oldDelegate) {
    return oldDelegate.topColor != topColor ||
        oldDelegate.bottomColor != bottomColor;
  }
}

/// Interactive smooth river discharge trend chart rendered with zero external
/// charting packages. Plots only actual backend observations/forecasts and
/// verified threshold lines.
class RiverTrendChartCanvas extends StatefulWidget {
  const RiverTrendChartCanvas({
    super.key,
    required this.points,
    required this.warningThresholdM3s,
    required this.dangerThresholdM3s,
    required this.showThresholds,
    this.customLabels,
  });

  final List<RiverForecastDay> points;
  final double warningThresholdM3s;
  final double dangerThresholdM3s;
  final bool showThresholds;
  final List<String>? customLabels;

  @override
  State<RiverTrendChartCanvas> createState() => _RiverTrendChartCanvasState();
}

class _RiverTrendChartCanvasState extends State<RiverTrendChartCanvas> {
  int _selectedIndex = 0;

  @override
  void didUpdateWidget(covariant RiverTrendChartCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex >= widget.points.length) {
      _selectedIndex = 0;
    }
  }

  String _shortLabel(String isoDate) {
    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return isoDate;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dt.day} ${months[dt.month - 1]}';
  }

  void _selectFromOffset(double dx, double width) {
    if (widget.points.length <= 1) return;
    const leftPad = 10.0;
    const rightPad = 56.0;
    final plotW = (width - leftPad - rightPad).clamp(1.0, width);
    final rel = ((dx - leftPad) / plotW).clamp(0.0, 1.0);
    final idx = (rel * (widget.points.length - 1)).round();
    if (idx != _selectedIndex) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return const SizedBox.shrink();
    }

    final safeIdx = _selectedIndex.clamp(0, widget.points.length - 1);
    final selectedPoint = widget.points[safeIdx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 158,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) =>
                    _selectFromOffset(d.localPosition.dx, constraints.maxWidth),
                onHorizontalDragUpdate: (d) =>
                    _selectFromOffset(d.localPosition.dx, constraints.maxWidth),
                child: CustomPaint(
                  size: Size(constraints.maxWidth, 158),
                  painter: _RiverTrendPainter(
                    points: widget.points,
                    selectedIndex: safeIdx,
                    warningThresholdM3s: widget.warningThresholdM3s,
                    dangerThresholdM3s: widget.dangerThresholdM3s,
                    showThresholds: widget.showThresholds,
                    tooltipLabel:
                        '${selectedPoint.dischargeMaxM3s.toStringAsFixed(1)} m³/s',
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 6, right: 48),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(widget.points.length, (i) {
              // Show every label when <= 5 points, otherwise alternate to avoid crowding
              final show = widget.points.length <= 5 ||
                  i == 0 ||
                  i == widget.points.length - 1 ||
                  i.isEven;
              final isSelected = i == safeIdx;
              final labelText = (widget.customLabels != null && i < widget.customLabels!.length)
                  ? widget.customLabels![i]
                  : _shortLabel(widget.points[i].date);
              return Text(
                show ? labelText : '',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? AppColors.primaryBlue
                          : AppColors.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _RiverTrendPainter extends CustomPainter {
  const _RiverTrendPainter({
    required this.points,
    required this.selectedIndex,
    required this.warningThresholdM3s,
    required this.dangerThresholdM3s,
    required this.showThresholds,
    required this.tooltipLabel,
  });

  final List<RiverForecastDay> points;
  final int selectedIndex;
  final double warningThresholdM3s;
  final double dangerThresholdM3s;
  final bool showThresholds;
  final String tooltipLabel;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 10.0;
    const rightPad = 56.0;
    const topPad = 32.0;
    const bottomPad = 12.0;

    final plotRect = Rect.fromLTWH(
      leftPad,
      topPad,
      (size.width - leftPad - rightPad).clamp(20.0, size.width),
      (size.height - topPad - bottomPad).clamp(20.0, size.height),
    );

    var maxDataVal = 0.0;
    for (final p in points) {
      if (p.dischargeMaxM3s > maxDataVal) {
        maxDataVal = p.dischargeMaxM3s;
      }
    }
    var yMax = maxDataVal * 1.25;
    if (showThresholds) {
      yMax = math.max(yMax, dangerThresholdM3s * 1.12);
    }
    if (yMax <= 0) yMax = 10.0;

    double yFor(double val) {
      final norm = (val / yMax).clamp(0.0, 1.0);
      return plotRect.bottom - norm * plotRect.height;
    }

    // Subtle vertical & horizontal grid lines
    final gridPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 0.8;

    for (var i = 0; i <= 3; i++) {
      final y = plotRect.top + (plotRect.height / 3) * i;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
    }

    final count = points.length;
    final stepX = count > 1 ? plotRect.width / (count - 1) : 0.0;
    for (var i = 0; i < count; i++) {
      final x = count > 1 ? plotRect.left + stepX * i : plotRect.center.dx;
      canvas.drawLine(
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        gridPaint,
      );
    }

    // Verified threshold dashed lines
    if (showThresholds && warningThresholdM3s > 0) {
      final wy = yFor(warningThresholdM3s);
      _drawDashedLine(
        canvas,
        Offset(plotRect.left, wy),
        Offset(plotRect.right, wy),
        AppColors.warningOrange.withValues(alpha: 0.75),
      );
      _drawRightLabel(
        canvas,
        '${warningThresholdM3s.round()} m³/s',
        Offset(plotRect.right + 4, wy),
        AppColors.warningOrange,
      );
    }
    if (showThresholds && dangerThresholdM3s > 0) {
      final dy = yFor(dangerThresholdM3s);
      _drawDashedLine(
        canvas,
        Offset(plotRect.left, dy),
        Offset(plotRect.right, dy),
        AppColors.emergencyRed.withValues(alpha: 0.8),
      );
      _drawRightLabel(
        canvas,
        '${dangerThresholdM3s.round()} m³/s',
        Offset(plotRect.right + 4, dy),
        AppColors.emergencyRed,
      );
    }

    // Compute curve coordinates
    final coords = <Offset>[];
    for (var i = 0; i < count; i++) {
      final x = count > 1 ? plotRect.left + stepX * i : plotRect.center.dx;
      final y = yFor(points[i].dischargeMaxM3s);
      coords.add(Offset(x, y));
    }

    if (coords.isEmpty) return;

    if (coords.length > 1) {
      final linePath = Path();
      linePath.moveTo(coords.first.dx, coords.first.dy);
      for (var i = 0; i < coords.length - 1; i++) {
        final p0 = coords[i];
        final p1 = coords[i + 1];
        final cx = (p0.dx + p1.dx) / 2;
        linePath.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
      }

      final fillPath = Path.from(linePath)
        ..lineTo(coords.last.dx, plotRect.bottom)
        ..lineTo(coords.first.dx, plotRect.bottom)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.primaryBlue.withValues(alpha: 0.22),
            AppColors.primaryBlue.withValues(alpha: 0.02),
          ],
        ).createShader(plotRect);
      canvas.drawPath(fillPath, fillPaint);

      final strokePaint = Paint()
        ..color = AppColors.primaryBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(linePath, strokePaint);
    }

    // Plot all observed data points cleanly
    for (final pt in coords) {
      canvas.drawCircle(pt, 3.0, Paint()..color = AppColors.primaryBlue);
    }

    // Highlight selected/current observation point + tooltip pill
    final activePt = coords[selectedIndex.clamp(0, coords.length - 1)];
    canvas.drawCircle(
      activePt,
      6.5,
      Paint()..color = AppColors.primaryBlue.withValues(alpha: 0.2),
    );
    canvas.drawCircle(activePt, 4.5, Paint()..color = Colors.white);
    canvas.drawCircle(activePt, 3.0, Paint()..color = AppColors.primaryBlue);

    _drawTooltipPill(canvas, activePt, tooltipLabel, size.width);
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    const dash = 4.0;
    const gap = 4.0;
    var x = start.dx;
    while (x < end.dx) {
      final nextX = math.min(x + dash, end.dx);
      canvas.drawLine(Offset(x, start.dy), Offset(nextX, end.dy), paint);
      x += dash + gap;
    }
  }

  void _drawRightLabel(
    Canvas canvas,
    String text,
    Offset centerLeft,
    Color color,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(centerLeft.dx, centerLeft.dy - tp.height / 2),
    );
  }

  void _drawTooltipPill(
    Canvas canvas,
    Offset anchor,
    String label,
    double maxWidth,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final pillW = tp.width + 16;
    final pillH = tp.height + 8;
    final pillLeft = (anchor.dx - pillW / 2).clamp(4.0, maxWidth - pillW - 4.0);
    final pillTop = (anchor.dy - pillH - 10).clamp(2.0, anchor.dy);
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pillLeft, pillTop, pillW, pillH),
      const Radius.circular(8),
    );

    canvas.drawRRect(
      rect,
      Paint()..color = AppColors.primaryBlue,
    );
    tp.paint(canvas, Offset(pillLeft + 8, pillTop + 4));
  }

  @override
  bool shouldRepaint(covariant _RiverTrendPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.warningThresholdM3s != warningThresholdM3s ||
        oldDelegate.dangerThresholdM3s != dangerThresholdM3s ||
        oldDelegate.showThresholds != showThresholds ||
        oldDelegate.tooltipLabel != tooltipLabel;
  }
}
