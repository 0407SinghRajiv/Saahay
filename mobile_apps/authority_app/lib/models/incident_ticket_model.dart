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

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'severity': severity,
        'taluka': taluka,
        'location': location,
        'summary': summary,
        'reportedBy': reportedBy,
        'reportedAtLabel': reportedAtLabel,
        'status': status.name,
      };

  factory IncidentTicket.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? 'open').toString().toLowerCase();
    final status = switch (rawStatus) {
      'in_progress' || 'inprogress' || 'dispatched' => IncidentStatus.inProgress,
      'resolved' || 'closed' => IncidentStatus.resolved,
      _ => IncidentStatus.open,
    };
    return IncidentTicket(
      id: (json['id'] ?? '').toString(),
      category: (json['category'] ?? 'Incident').toString(),
      severity: (json['severity'] ?? 'Moderate').toString(),
      taluka: (json['taluka'] ?? 'Chiplun').toString(),
      location: (json['location'] ?? json['location_note'] ?? '').toString(),
      summary:
          (json['summary'] ?? json['description'] ?? json['title'] ?? '')
              .toString(),
      reportedBy:
          (json['reportedBy'] ?? json['submitted_by'] ?? 'Citizen').toString(),
      reportedAtLabel:
          (json['reportedAtLabel'] ?? json['created_at'] ?? 'Recent')
              .toString(),
      status: status,
    );
  }
}
