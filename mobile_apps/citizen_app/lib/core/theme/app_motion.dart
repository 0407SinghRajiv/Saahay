import 'package:flutter/material.dart';

/// Unified motion tokens for SAHAAY Citizen App.
///
/// Uses a single calm ease-out curve across transitions and micro-interactions.
abstract final class AppMotion {
  static const Curve easeOut = Cubic(0.22, 1.0, 0.36, 1.0);

  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 240);
  static const Duration entrance = Duration(milliseconds: 320);

  static const double pressScale = 0.98;
}
