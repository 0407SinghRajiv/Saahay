/// Application-wide constants for SAHAAY Authority App.
abstract final class AppConstants {
  static const String appName = 'SAHAAY';
  static const String appSubtitle = 'Emergency Command & Operations';
  static const String appVersion = '1.0.0-template';

  /// Placeholder endpoint constants for future backend integration.
  static const String futureApiBaseUrl = 'https://api.sahaay.example.org';

  static const List<String> jurisdictions = [
    'All District (Ratnagiri)',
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

  static const List<String> officerRoles = [
    'DISTRICT_AUTHORITY (DDMO)',
    'TALUKA_AUTHORITY (Tehsildar)',
    'RESCUE_COMMANDER',
  ];
}
