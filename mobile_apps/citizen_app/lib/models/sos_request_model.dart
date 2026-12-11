/// Model representing an SOS distress payload ready for future backend sync.
class SosRequestDraft {
  const SosRequestDraft({
    required this.emergencyType,
    required this.peopleCount,
    required this.taluka,
    required this.locationLabel,
    required this.notes,
  });

  final String emergencyType;
  final int peopleCount;
  final String taluka;
  final String locationLabel;
  final String notes;
}
