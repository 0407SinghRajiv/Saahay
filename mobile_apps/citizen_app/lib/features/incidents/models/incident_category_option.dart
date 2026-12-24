import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Canonical UI categories for the 2-column Incident Type Selection grid.
///
/// Maps each card strictly to existing backend/Supabase `public.incidents.category`
/// values so no database constraint, classification rule, or notification trigger
/// needs to change.
enum IncidentCategoryId {
  floodWaterlogging,
  landslide,
  earthquake,
  cycloneStorm,
  fire,
  roadAccident,
  medicalEmergency,
  otherIncident,
}

class IncidentCategoryOption {
  const IncidentCategoryOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.iconBackgroundColor,
    required this.defaultBackendCategory,
    this.subCategories = const [],
    this.subCategoryLabel = 'Specific Type',
    this.preserveLabelInSupportingInfo = false,
    this.isDirectEmergencyWorkflow = false,
  });

  final IncidentCategoryId id;
  final String label;
  final IconData icon;
  final Color iconColor;
  final Color iconBackgroundColor;

  /// Existing value accepted by `public.incidents.category` and FastAPI.
  final String defaultBackendCategory;

  /// Optional existing backend category refinements shown on the details form.
  final List<String> subCategories;
  final String subCategoryLabel;

  /// Preserves the displayed card name inside `supporting_info` when the
  /// underlying database constraint stores the category under `'Other'`.
  final bool preserveLabelInSupportingInfo;

  /// Informational UI flag mirroring existing backend flood emergency rules.
  /// Never overrides or modifies backend classification logic.
  final bool isDirectEmergencyWorkflow;

  /// Formats `supporting_info` cleanly without altering user-entered text when
  /// the selected card already maps 1:1 to a native backend category.
  String formatSupportingInfo(String userInput) {
    final trimmed = userInput.trim();
    if (!preserveLabelInSupportingInfo) return trimmed;
    final prefix = 'Incident Type: $label';
    if (trimmed.isEmpty) return prefix;
    if (trimmed.toLowerCase().contains(prefix.toLowerCase())) return trimmed;
    return '$prefix\n$trimmed';
  }

  /// Existing flood/waterlogging backend categories accepted by Supabase.
  static const List<String> floodBackendCategories = [
    'Flood',
    'Waterlogging',
    'River Overflow',
    'Flash Flood',
    'Rising River Water',
    'Rising Floodwater',
    'Residential Flooding',
    'Water Entering Residential Areas',
    'Flooding Near Bridges',
    'Severe Waterlogging',
    'Submerged Bridges',
    'Flood-Related Road Blockage',
  ];

  /// Existing non-flood backend categories accepted by Supabase.
  static const List<String> otherBackendCategories = [
    'Other',
    'Potholes',
    'Broken Streetlights',
    'Minor Road Damage',
    'Road Blocked',
    'Bridge Damage',
    'Power Outage',
    'Fallen Electric Pole',
    'General Maintenance',
    'Non-Critical Obstruction',
    'Waterlogging',
  ];

  static const List<IncidentCategoryOption> all = [
    IncidentCategoryOption(
      id: IncidentCategoryId.floodWaterlogging,
      label: 'Flood / Waterlogging',
      icon: Icons.flood_rounded,
      iconColor: AppColors.primaryBlue,
      iconBackgroundColor: AppColors.primaryBlueSoft,
      defaultBackendCategory: 'Flood',
      subCategories: floodBackendCategories,
      subCategoryLabel: 'Specific Flood / Waterlogging Type',
      isDirectEmergencyWorkflow: true,
    ),
    IncidentCategoryOption(
      id: IncidentCategoryId.landslide,
      label: 'Landslide',
      icon: Icons.landslide_rounded,
      iconColor: AppColors.warningOrange,
      iconBackgroundColor: AppColors.warningOrangeSoft,
      defaultBackendCategory: 'Landslide',
    ),
    IncidentCategoryOption(
      id: IncidentCategoryId.earthquake,
      label: 'Earthquake',
      icon: Icons.vibration_rounded,
      iconColor: AppColors.emergencyRed,
      iconBackgroundColor: AppColors.emergencyRedSoft,
      defaultBackendCategory: 'Other',
      preserveLabelInSupportingInfo: true,
    ),
    IncidentCategoryOption(
      id: IncidentCategoryId.cycloneStorm,
      label: 'Cyclone / Storm',
      icon: Icons.cyclone_rounded,
      iconColor: AppColors.primaryNavy,
      iconBackgroundColor: AppColors.surfaceSubtle,
      defaultBackendCategory: 'Other',
      preserveLabelInSupportingInfo: true,
    ),
    IncidentCategoryOption(
      id: IncidentCategoryId.fire,
      label: 'Fire',
      icon: Icons.local_fire_department_rounded,
      iconColor: AppColors.emergencyRed,
      iconBackgroundColor: AppColors.emergencyRedSoft,
      defaultBackendCategory: 'Other',
      preserveLabelInSupportingInfo: true,
    ),
    IncidentCategoryOption(
      id: IncidentCategoryId.roadAccident,
      label: 'Road Accident',
      icon: Icons.car_crash_rounded,
      iconColor: AppColors.warningOrange,
      iconBackgroundColor: AppColors.warningOrangeSoft,
      defaultBackendCategory: 'Other',
      preserveLabelInSupportingInfo: true,
    ),
    IncidentCategoryOption(
      id: IncidentCategoryId.medicalEmergency,
      label: 'Medical Emergency',
      icon: Icons.medical_services_rounded,
      iconColor: AppColors.emergencyRed,
      iconBackgroundColor: AppColors.emergencyRedSoft,
      defaultBackendCategory: 'Other',
      preserveLabelInSupportingInfo: true,
    ),
    IncidentCategoryOption(
      id: IncidentCategoryId.otherIncident,
      label: 'Other Incident',
      icon: Icons.report_problem_rounded,
      iconColor: AppColors.textSecondary,
      iconBackgroundColor: AppColors.surfaceSubtle,
      defaultBackendCategory: 'Other',
      subCategories: otherBackendCategories,
      subCategoryLabel: 'Specific Incident Category',
    ),
  ];

  static IncidentCategoryOption byId(IncidentCategoryId id) =>
      all.firstWhere((option) => option.id == id);
}
