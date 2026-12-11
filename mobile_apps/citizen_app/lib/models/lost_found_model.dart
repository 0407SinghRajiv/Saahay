enum LostFoundType { missing, found }

/// Model representing a community Lost & Found report.
class LostFoundEntry {
  const LostFoundEntry({
    required this.id,
    required this.personName,
    required this.ageLabel,
    required this.taluka,
    required this.lastSeenLocation,
    required this.reportedAtLabel,
    required this.description,
    required this.contactPhone,
    required this.type,
  });

  final String id;
  final String personName;
  final String ageLabel;
  final String taluka;
  final String lastSeenLocation;
  final String reportedAtLabel;
  final String description;
  final String contactPhone;
  final LostFoundType type;
}
