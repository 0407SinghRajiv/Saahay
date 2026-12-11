/// Model representing a citizen incident report draft/record.
class IncidentReport {
  const IncidentReport({
    required this.id,
    required this.category,
    required this.severity,
    required this.taluka,
    required this.locationNote,
    required this.description,
    required this.reportedAtLabel,
    required this.status,
  });

  final String id;
  final String category;
  final String severity;
  final String taluka;
  final String locationNote;
  final String description;
  final String reportedAtLabel;
  final String status;
}
