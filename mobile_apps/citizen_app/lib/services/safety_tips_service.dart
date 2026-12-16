import '../models/safety_tip_model.dart';

/// Provides disaster safety instructions ("What to Do" & "What Not to Do")
/// reused directly from the SAHAAY website citizen safety portal
/// (`frontend/src/apps/citizen/CitizenApp.jsx`, `EmergencySOSModal.jsx`,
/// and `EvacuationGuidanceModal.jsx`).
///
/// Note: The SAHAAY website stores safety guidance in frontend components
/// rather than a backend REST endpoint or database table.
class SafetyTipsService {
  const SafetyTipsService();

  static const List<SafetyTipItem> _allTips = [
    // FLOOD — Matching CitizenApp.jsx & EmergencySOSModal.jsx verbatim guidance
    SafetyTipItem(
      id: 'fld-do-1',
      category: SafetyDisasterCategory.flood,
      isDo: true,
      text: 'Move family & pets to designated elevated relief centers or upper floors',
    ),
    SafetyTipItem(
      id: 'fld-do-2',
      category: SafetyDisasterCategory.flood,
      isDo: true,
      text: 'Keep battery torch, power bank, vital medicine, and IDs in a waterproof pouch',
    ),
    SafetyTipItem(
      id: 'fld-do-3',
      category: SafetyDisasterCategory.flood,
      isDo: true,
      text: 'Switch off main electrical circuit breaker and gas cylinder valve',
    ),
    SafetyTipItem(
      id: 'fld-do-4',
      category: SafetyDisasterCategory.flood,
      isDo: true,
      text: 'Check on elderly neighbors and follow official SAHAAY & SDRF directives',
    ),
    SafetyTipItem(
      id: 'fld-dont-1',
      category: SafetyDisasterCategory.flood,
      isDo: false,
      text: 'Do not walk, swim, or drive through flooded roads or culverts',
    ),
    SafetyTipItem(
      id: 'fld-dont-2',
      category: SafetyDisasterCategory.flood,
      isDo: false,
      text: 'Do not touch fallen electric wires, poles, or wet switches',
    ),
    SafetyTipItem(
      id: 'fld-dont-3',
      category: SafetyDisasterCategory.flood,
      isDo: false,
      text: 'Do not spread unverified rumors or panic on social media',
    ),
    SafetyTipItem(
      id: 'fld-dont-4',
      category: SafetyDisasterCategory.flood,
      isDo: false,
      text: 'Do not stop on bridges or riverbanks to take photos or videos',
    ),

    // HEAVY RAIN
    SafetyTipItem(
      id: 'rain-do-1',
      category: SafetyDisasterCategory.heavyRain,
      isDo: true,
      text: 'Clear roof drains and keep emergency supplies & drinking water stored',
    ),
    SafetyTipItem(
      id: 'rain-do-2',
      category: SafetyDisasterCategory.heavyRain,
      isDo: true,
      text: 'Move vehicles and ground-floor shop inventory to higher levels early',
    ),
    SafetyTipItem(
      id: 'rain-do-3',
      category: SafetyDisasterCategory.heavyRain,
      isDo: true,
      text: 'Monitor official river discharge updates and local taluka advisories',
    ),
    SafetyTipItem(
      id: 'rain-dont-1',
      category: SafetyDisasterCategory.heavyRain,
      isDo: false,
      text: 'Do not shelter under tall isolated trees or unstable hoardings',
    ),
    SafetyTipItem(
      id: 'rain-dont-2',
      category: SafetyDisasterCategory.heavyRain,
      isDo: false,
      text: 'Do not cross overflowing nullahs, causeways, or submerged underpasses',
    ),
    SafetyTipItem(
      id: 'rain-dont-3',
      category: SafetyDisasterCategory.heavyRain,
      isDo: false,
      text: 'Do not ignore red or orange rainfall warnings for ghat catchments',
    ),

    // LANDSLIDE
    SafetyTipItem(
      id: 'land-do-1',
      category: SafetyDisasterCategory.landslide,
      isDo: true,
      text: 'Evacuate hillside homes immediately if ground cracks or mudflows appear',
    ),
    SafetyTipItem(
      id: 'land-do-2',
      category: SafetyDisasterCategory.landslide,
      isDo: true,
      text: 'Listen for unusual rumbling, cracking trees, or sudden muddy stream flow',
    ),
    SafetyTipItem(
      id: 'land-do-3',
      category: SafetyDisasterCategory.landslide,
      isDo: true,
      text: 'Report blocked ghat roads or retaining wall cracks to authorities immediately',
    ),
    SafetyTipItem(
      id: 'land-dont-1',
      category: SafetyDisasterCategory.landslide,
      isDo: false,
      text: 'Do not stay near steep saturated slopes or crumbling retaining walls',
    ),
    SafetyTipItem(
      id: 'land-dont-2',
      category: SafetyDisasterCategory.landslide,
      isDo: false,
      text: 'Do not drive along landslide-prone ghat roads during intense downpours',
    ),
    SafetyTipItem(
      id: 'land-dont-3',
      category: SafetyDisasterCategory.landslide,
      isDo: false,
      text: 'Do not re-enter a slide-affected structure until declared safe',
    ),

    // CYCLONE
    SafetyTipItem(
      id: 'cyc-do-1',
      category: SafetyDisasterCategory.cyclone,
      isDo: true,
      text: 'Secure loose roof sheets, shutters, and outdoor items before high winds arrive',
    ),
    SafetyTipItem(
      id: 'cyc-do-2',
      category: SafetyDisasterCategory.cyclone,
      isDo: true,
      text: 'Relocate from coastal low-lying wards to designated cyclone shelters',
    ),
    SafetyTipItem(
      id: 'cyc-do-3',
      category: SafetyDisasterCategory.cyclone,
      isDo: true,
      text: 'Keep mobile phones charged and emergency helplines (112, 1077) accessible',
    ),
    SafetyTipItem(
      id: 'cyc-dont-1',
      category: SafetyDisasterCategory.cyclone,
      isDo: false,
      text: 'Do not venture into the sea or coastal seawalls during cyclone warnings',
    ),
    SafetyTipItem(
      id: 'cyc-dont-2',
      category: SafetyDisasterCategory.cyclone,
      isDo: false,
      text: 'Do not go outside during the brief calm of a storm eye',
    ),
    SafetyTipItem(
      id: 'cyc-dont-3',
      category: SafetyDisasterCategory.cyclone,
      isDo: false,
      text: 'Do not touch downed power lines or flooded coastal transformers',
    ),

    // HEATWAVE — NDMA / IMD Citizen Preparedness Guidance
    SafetyTipItem(
      id: 'heat-do-1',
      category: SafetyDisasterCategory.heatwave,
      isDo: true,
      text: 'Drink sufficient water regularly even if not thirsty, and carry ORS or buttermilk',
    ),
    SafetyTipItem(
      id: 'heat-do-2',
      category: SafetyDisasterCategory.heatwave,
      isDo: true,
      text: 'Wear lightweight, light-colored, loose cotton clothing and cover your head outdoors',
    ),
    SafetyTipItem(
      id: 'heat-do-3',
      category: SafetyDisasterCategory.heatwave,
      isDo: true,
      text: 'Keep homes cool with curtains or damp cloths and check on elderly neighbors and infants',
    ),
    SafetyTipItem(
      id: 'heat-dont-1',
      category: SafetyDisasterCategory.heatwave,
      isDo: false,
      text: 'Do not step out or perform strenuous labor between 12:00 PM and 3:00 PM peak sun',
    ),
    SafetyTipItem(
      id: 'heat-dont-2',
      category: SafetyDisasterCategory.heatwave,
      isDo: false,
      text: 'Do not leave children or pets inside parked vehicles under any circumstances',
    ),
    SafetyTipItem(
      id: 'heat-dont-3',
      category: SafetyDisasterCategory.heatwave,
      isDo: false,
      text: 'Do not consume alcohol, tea, coffee, or sugary carbonated drinks that dehydrate the body',
    ),
  ];

  List<SafetyTipItem> getTips({
    required SafetyDisasterCategory category,
    bool? isDo,
  }) {
    return _allTips.where((tip) {
      if (tip.category != category) return false;
      if (isDo != null && tip.isDo != isDo) return false;
      return true;
    }).toList();
  }
}
