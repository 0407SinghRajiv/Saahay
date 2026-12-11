enum IncidentStatus { open, inProgress, resolved }

/// Model representing a reported field incident managed by authorities.
class IncidentTicket {
  const IncidentTicket({
    required this.id,
    required this.category,
    required this.severity,
    required this.taluka,
    required this.location,
    required this.summary,
    required this.reportedBy,
    required this.reportedAtLabel,
    required this.status,
  });

  final String id;
  final String category;
  final String severity;
  final String taluka;
  final String location;
  final String summary;
  final String reportedBy;
  final String reportedAtLabel;
  final IncidentStatus status;

  IncidentTicket copyWith({IncidentStatus? status}) {
    return IncidentTicket(
      id: id,
      category: category,
      severity: severity,
      taluka: taluka,
      location: location,
      summary: summary,
      reportedBy: reportedBy,
      reportedAtLabel: reportedAtLabel,
      status: status ?? this.status,
    );
  }
}
