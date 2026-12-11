/// Application-wide constants for SAHAAY Citizen App.
abstract final class AppConstants {
  static const String appName = 'SAHAAY';
  static const String appSubtitle = 'Citizen Safety & Disaster Response';
  static const String appFullTitle =
      'AI-Powered Disaster Prediction & Emergency Response System';
  static const String appTagline =
      'Together for Safety. Together for Humanity.';
  static const String logoAssetPath = 'assets/images/sahaay_logo.png';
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

  static const Map<String, String> emergencyHelplines = {
    'National Emergency (Police)': '112',
    'NDRF Flood Helpline': '1078',
    'District Disaster Control': '1077',
    'State Disaster EOC': '1070',
    'Ambulance / Medical': '108',
    'Ratnagiri EOC': '02352-222233',
    'Chiplun Flood Cell': '02355-252028',
  };
}
