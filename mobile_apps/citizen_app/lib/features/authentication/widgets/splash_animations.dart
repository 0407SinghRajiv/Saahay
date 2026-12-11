import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Lightweight custom painter for Stage 1 disaster-management background motifs:
/// gentle rain streaks, flowing water waves, wind curves, and subtle signal arcs.
class SplashDisasterBackdropPainter extends CustomPainter {
  const SplashDisasterBackdropPainter({required this.progress});

  /// Normalized master animation progress from 0.0 to 1.0.
  final double progress;

  static const List<({double x, double yOffset, double speed, double len, double alpha})>
      _raindrops = [
    (x: 0.08, yOffset: 0.10, speed: 1.6, len: 18, alpha: 0.14),
    (x: 0.16, yOffset: 0.45, speed: 2.0, len: 24, alpha: 0.18),
    (x: 0.24, yOffset: 0.72, speed: 1.4, len: 16, alpha: 0.12),
    (x: 0.31, yOffset: 0.22, speed: 1.8, len: 22, alpha: 0.16),
    (x: 0.42, yOffset: 0.60, speed: 1.5, len: 18, alpha: 0.13),
    (x: 0.53, yOffset: 0.15, speed: 2.1, len: 26, alpha: 0.17),
    (x: 0.64, yOffset: 0.50, speed: 1.7, len: 20, alpha: 0.15),
    (x: 0.74, yOffset: 0.82, speed: 1.9, len: 22, alpha: 0.14),
    (x: 0.83, yOffset: 0.30, speed: 1.6, len: 18, alpha: 0.16),
    (x: 0.92, yOffset: 0.66, speed: 2.0, len: 24, alpha: 0.13),
    (x: 0.12, yOffset: 0.88, speed: 1.7, len: 20, alpha: 0.12),
    (x: 0.47, yOffset: 0.38, speed: 1.9, len: 22, alpha: 0.15),
    (x: 0.69, yOffset: 0.12, speed: 1.5, len: 16, alpha: 0.14),
    (x: 0.88, yOffset: 0.05, speed: 1.8, len: 20, alpha: 0.15),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final introOpacity = (progress / 0.18).clamp(0.0, 1.0);
    if (introOpacity <= 0) return;

    _paintSignalBackdrop(canvas, size, introOpacity);
    _paintWindStreams(canvas, size, introOpacity);
    _paintRaindrops(canvas, size, introOpacity);
    _paintWaterWaves(canvas, size, introOpacity);
  }

  void _paintSignalBackdrop(Canvas canvas, Size size, double introOpacity) {
    final center = Offset(size.width * 0.5, size.height * 0.36);
    final maxRadius = math.min(size.width, size.height) * 0.55;

    for (var i = 0; i < 3; i++) {
      final cycle = (progress * 1.6 + i * 0.33) % 1.0;
      final radius = 36 + cycle * maxRadius;
      final alpha = (1.0 - cycle) * 0.10 * introOpacity;
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      canvas.drawCircle(center, radius, paint);
    }
  }

  void _paintRaindrops(Canvas canvas, Size size, double introOpacity) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.3;

    for (final drop in _raindrops) {
      final yNorm = (drop.yOffset + progress * drop.speed) % 1.08 - 0.04;
      final xNorm = (drop.x - progress * 0.12) % 1.0;
      final start = Offset(xNorm * size.width, yNorm * size.height);
      final end = Offset(start.dx - drop.len * 0.25, start.dy + drop.len);
      paint.color = Colors.white.withValues(alpha: drop.alpha * introOpacity);
      canvas.drawLine(start, end, paint);
    }
  }

  void _paintWindStreams(Canvas canvas, Size size, double introOpacity) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;

    for (var i = 0; i < 3; i++) {
      final baseY = size.height * (0.18 + i * 0.14);
      final shift = ((progress * (0.65 + i * 0.12) + i * 0.28) % 1.4) - 0.2;
      final startX = shift * size.width;
      final span = size.width * 0.32;
      final path = Path()
        ..moveTo(startX, baseY)
        ..cubicTo(
          startX + span * 0.35,
          baseY - 12,
          startX + span * 0.65,
          baseY + 12,
          startX + span,
          baseY - 4,
        );

      paint.color = Colors.white.withValues(alpha: 0.11 * introOpacity);
      canvas.drawPath(path, paint);
    }
  }

  void _paintWaterWaves(Canvas canvas, Size size, double introOpacity) {
    final baseHeight = size.height * 0.85;
    final phase = progress * 4.5 * math.pi;

    _drawWaveLayer(
      canvas: canvas,
      size: size,
      baseY: baseHeight,
      amplitude: 10,
      frequency: 1.7,
      phase: phase,
      color: AppColors.primaryBlue.withValues(alpha: 0.28 * introOpacity),
    );

    _drawWaveLayer(
      canvas: canvas,
      size: size,
      baseY: baseHeight + 18,
      amplitude: 8,
      frequency: 2.2,
      phase: -phase * 0.8 + 1.1,
      color: Colors.white.withValues(alpha: 0.10 * introOpacity),
    );
  }

  void _drawWaveLayer({
    required Canvas canvas,
    required Size size,
    required double baseY,
    required double amplitude,
    required double frequency,
    required double phase,
    required Color color,
  }) {
    final path = Path()..moveTo(0, size.height);
    path.lineTo(0, baseY);

    const steps = 28;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = t * size.width;
      final y = baseY + math.sin(t * frequency * math.pi * 2 + phase) * amplitude;
      path.lineTo(x, y);
    }

    path
      ..lineTo(size.width, size.height)
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant SplashDisasterBackdropPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Minimal custom illustration for Stage 2:
/// One citizen extending a helping hand to bring another to higher safe ground,
/// enclosed within an animated protective shield/safety-circle.
class SplashHelpingIllustrationPainter extends CustomPainter {
  const SplashHelpingIllustrationPainter({
    required this.reachProgress,
    required this.shieldProgress,
  });

  /// 0.0 -> 1.0 controlling the extended helping-hand reach and rescue lift.
  final double reachProgress;

  /// 0.0 -> 1.0 controlling the protective safety-circle & shield sweep.
  final double shieldProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.5);
    final circleRadius = math.min(w, h) * 0.43;

    // Soft safety-circle backdrop
    final backdropPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.09)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, circleRadius, backdropPaint);

    // Animated protective safety ring (Safety Green + luminous white accent)
    final sweepAngle = math.pi * 2 * shieldProgress.clamp(0.0, 1.0);
    final ringPaint = Paint()
      ..color = const Color(0xFF66BB6A).withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: circleRadius),
      -math.pi / 2,
      sweepAngle,
      false,
      ringPaint,
    );

    // Subtle inner shield outline fading in with shieldProgress
    if (shieldProgress > 0.15) {
      final shieldAlpha = ((shieldProgress - 0.15) / 0.85).clamp(0.0, 1.0);
      final shieldPath = Path()
        ..moveTo(w * 0.5, h * 0.14)
        ..lineTo(w * 0.80, h * 0.25)
        ..quadraticBezierTo(w * 0.80, h * 0.66, w * 0.5, h * 0.86)
        ..quadraticBezierTo(w * 0.20, h * 0.66, w * 0.20, h * 0.25)
        ..close();

      canvas.drawPath(
        shieldPath,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.28 * shieldAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // Gentle rising safe terrain on left + calm water ripple on right
    final terrainPath = Path()
      ..moveTo(w * 0.18, h * 0.68)
      ..quadraticBezierTo(w * 0.34, h * 0.54, w * 0.52, h * 0.61)
      ..lineTo(w * 0.56, h * 0.75)
      ..quadraticBezierTo(w * 0.36, h * 0.78, w * 0.18, h * 0.68)
      ..close();
    canvas.drawPath(
      terrainPath,
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );

    final ripplePaint = Paint()
      ..color = const Color(0xFF90CAF9).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.66, h * 0.72),
        width: w * 0.28,
        height: h * 0.08,
      ),
      0.1,
      math.pi - 0.2,
      false,
      ripplePaint,
    );

    // Helper figure (left, on safe ledge)
    final helperColor = Colors.white;
    final helperHead = Offset(w * 0.39, h * 0.34);
    final helperShoulder = Offset(w * 0.37, h * 0.43);
    final helperHip = Offset(w * 0.35, h * 0.54);

    final bodyPaint = Paint()
      ..color = helperColor
      ..strokeWidth = 5.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(helperHead, w * 0.042, Paint()..color = helperColor);
    canvas.drawLine(helperShoulder, helperHip, bodyPaint);
    canvas.drawLine(helperHip, Offset(w * 0.28, h * 0.63), bodyPaint);
    canvas.drawLine(helperHip, Offset(w * 0.41, h * 0.60), bodyPaint);

    // Helper's extended arm reaching toward citizen
    final reach = Curves.easeOutCubic.transform(reachProgress.clamp(0.0, 1.0));
    final claspPoint = Offset(
      w * (0.46 + 0.06 * reach),
      h * (0.45 + 0.02 * reach),
    );
    canvas.drawLine(helperShoulder, claspPoint, bodyPaint);

    // Citizen figure (right, reaching up toward safety)
    final citizenColor = const Color(0xFF90CAF9);
    final lift = reach * h * 0.035;
    final citizenHead = Offset(w * 0.64, h * 0.47 - lift);
    final citizenShoulder = Offset(w * 0.63, h * 0.55 - lift);
    final citizenHip = Offset(w * 0.66, h * 0.65 - lift);

    final citizenPaint = Paint()
      ..color = citizenColor
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(citizenHead, w * 0.039, Paint()..color = citizenColor);
    canvas.drawLine(citizenShoulder, citizenHip, citizenPaint);
    canvas.drawLine(citizenHip, Offset(w * 0.60, h * 0.72 - lift * 0.4), citizenPaint);
    canvas.drawLine(citizenHip, Offset(w * 0.72, h * 0.71 - lift * 0.4), citizenPaint);

    // Citizen's arm reaching up to meet helper's hand
    final citizenHand = Offset.lerp(
      Offset(w * 0.56, h * 0.52),
      claspPoint,
      reach,
    )!;
    canvas.drawLine(citizenShoulder, citizenHand, citizenPaint);

    // Hopeful glow pulse at the hand connection point
    if (reach > 0.6) {
      final glowAlpha = ((reach - 0.6) / 0.4).clamp(0.0, 1.0);
      canvas.drawCircle(
        claspPoint,
        10 * glowAlpha,
        Paint()..color = const Color(0xFFA5D6A7).withValues(alpha: 0.45 * glowAlpha),
      );
      canvas.drawCircle(
        claspPoint,
        4.2,
        Paint()..color = Colors.white.withValues(alpha: glowAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant SplashHelpingIllustrationPainter oldDelegate) =>
      oldDelegate.reachProgress != reachProgress ||
      oldDelegate.shieldProgress != shieldProgress;
}

/// Subtle expanding emergency-signal pulse radiating from the logo's location pin.
class SplashPinPulsePainter extends CustomPainter {
  const SplashPinPulsePainter({required this.pulseProgress});

  final double pulseProgress;

  @override
  void paint(Canvas canvas, Size size) {
    if (pulseProgress <= 0) return;

    // Matches the exact center of the red location pin head in sahaay_logo.png
    final pinCenter = Offset(size.width * 0.50, size.height * 0.182);

    for (var i = 0; i < 2; i++) {
      final cycle = (pulseProgress * 2.0 + i * 0.5) % 1.0;
      final radius = 8 + cycle * (size.width * 0.24);
      final alpha = (1.0 - cycle) * 0.48;
      canvas.drawCircle(
        pinCenter,
        radius,
        Paint()
          ..color = AppColors.emergencyRed.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Soft glowing beacon halo behind/around the pin
    final glowBreath = 0.55 + 0.45 * math.sin(pulseProgress * math.pi * 4);
    canvas.drawCircle(
      pinCenter,
      size.width * 0.11,
      Paint()
        ..color = AppColors.emergencyRed.withValues(alpha: 0.14 * glowBreath)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant SplashPinPulsePainter oldDelegate) =>
      oldDelegate.pulseProgress != pulseProgress;
}
