/// Application-wide constants for SAHAAY Citizen App.
abstract final class AppConstants {
  static const String appName = 'SAHAAY';
  static const String appSubtitle = 'Citizen Safety & Disaster Response';
  static const String appFullTitle =
      'AI-Powered Disaster Prediction & Emergency Response System';
  static const String appTagline =
      'Together for Safety. Together for Humanity.';
  static const String logoAssetPath = 'assets/images/sahaay_logo.png';
  static const String headerLandscapeAssetPath =
      'assets/images/konkan_header_bg.jpg';
  static const String emergencyBackdropAssetPath =
      'assets/images/emergency_navy_bg.jpg';
  static const String alertFloodThumbAssetPath =
      'assets/images/alert_flood_river.jpg';
  static const String appVersion = '1.0.0';

  /// Placeholder endpoint constants for FastAPI telemetry integration.
  static const String futureApiBaseUrl = 'https://api.sahaay.example.org';

  /// Allowed citizen roles matching the website's `public.profiles` check constraint.
  static const List<String> citizenRoles = [
    'resident',
    'shopkeeper',
    'volunteer',
  ];

  /// Domain used by the website `normalizeAuthEmail` when logging in with a phone number.
  static const String citizenPhoneEmailDomain = 'sahaay.citizen.in';

  static const List<String> talukas = [
    'Chiplun',
    'Khed',
    'Sangameshwar',
    'Ratnagiri',
    'Lanja',
    'Rajapur',
    'Guhagar',
    'Dapoli',
    'Mandangad',
  ];

  /// Verified general national & state emergency contacts (fallback when outside
  /// a mapped district or when location-specific helplines are unavailable).
  static const Map<String, String> generalEmergencyHelplines = {
    'National Emergency (Police)': '112',
    'NDRF Flood Helpline': '1078',
    'District Disaster Control': '1077',
    'State Disaster EOC': '1070',
    'Ambulance / Medical': '108',
  };

  /// Backward-compatible district emergency helplines map.
  static const Map<String, String> emergencyHelplines = {
    ...generalEmergencyHelplines,
    'Ratnagiri District EOC': '02352-222233',
    'Chiplun Flood Cell': '02355-252028',
  };

  /// Returns verified emergency contacts matching the user's current jurisdiction
  /// without hardcoding a single district when outside Ratnagiri District.
  static Map<String, String> helplinesForJurisdiction({
    String? taluka,
    bool isRatnagiriDistrict = true,
  }) {
    if (!isRatnagiriDistrict || taluka == null || taluka.trim().isEmpty) {
      return generalEmergencyHelplines;
    }

    final normalized = taluka.trim().toLowerCase();
    final isMonitoredTaluka =
        talukas.any((t) => t.toLowerCase() == normalized);
    if (!isMonitoredTaluka) {
      return generalEmergencyHelplines;
    }

    final contacts = <String, String>{};
    if (normalized == 'chiplun') {
      contacts['Chiplun Flood Cell'] = '02355-252028';
    }
    contacts['Ratnagiri District EOC'] = '02352-222233';
    contacts.addAll(generalEmergencyHelplines);
    return contacts;
  }

  /// Jurisdiction-aware SOS helper subtitle avoiding hardcoded district mismatch.
  static String sosSubtitleForLocation({
    required String? locationLabel,
    required String taluka,
    bool isRatnagiriDistrict = true,
  }) {
    if (!isRatnagiriDistrict) {
      final place = (locationLabel != null && locationLabel.trim().isNotEmpty)
          ? locationLabel.trim()
          : 'your area';
      return 'Send an emergency distress alert and access 24x7 helplines for $place';
    }
    final normalized = taluka.trim().toLowerCase();
    if (normalized == 'chiplun') {
      return 'Send an emergency distress alert to Chiplun Flood Cell & District EOC';
    }
    return 'Send an emergency distress alert to $taluka & District EOC helplines';
  }
}
