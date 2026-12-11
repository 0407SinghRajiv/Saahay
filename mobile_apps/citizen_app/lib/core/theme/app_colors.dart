import 'package:flutter/material.dart';

/// SAHAAY Design System color palette.
///
/// Built around an Ink-tinted neutral ramp anchored to SAHAAY Navy (`#102A43`)
/// and Background (`#F4F7FB`), with semantic accents reserved strictly for
/// primary actions, emergency alerts, warnings, and safe status.
abstract final class AppColors {
  // Brand & Semantic Accents
  static const Color primaryNavy = Color(0xFF102A43);
  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color emergencyRed = Color(0xFFE53935);
  static const Color warningOrange = Color(0xFFFB8C00);
  static const Color warningYellow = Color(0xFFCA8A04);
  static const Color safeGreen = Color(0xFF2E7D32);

  // Neutral Surface Ramp
  static const Color background = Color(0xFFF4F7FB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFEDF2F7);
  static const Color surfaceRaised = Color(0xFFE6EEF6);

  // Quiet Hairline Borders (Navy at ~10% and ~16% opacity)
  static const Color border = Color(0x1A102A43);
  static const Color borderStrong = Color(0x29102A43);

  // Three Text Roles (High-contrast accessible ink)
  static const Color textPrimary = Color(0xFF102A43);
  static const Color textSecondary = Color(0xFF486581);
  static const Color textMuted = Color(0xFF627D98);

  // Toned Semantic Soft Containers
  static const Color emergencyRedSoft = Color(0xFFFDECEC);
  static const Color warningOrangeSoft = Color(0xFFFFF4E5);
  static const Color warningYellowSoft = Color(0xFFFEF9C3);
  static const Color safeGreenSoft = Color(0xFFEAF5EB);
  static const Color primaryBlueSoft = Color(0xFFE8F2FC);
}
