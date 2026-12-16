/// Model representing a disaster alert managed/published by authorities.
class AuthorityAlert {
  const AuthorityAlert({
    required this.id,
    required this.title,
    required this.taluka,
    required this.severity,
    required this.channelSummary,
    required this.message,
    required this.status,
    required this.timestampLabel,
  });

  final String id;
  final String title;
  final String taluka;
  final String severity;
  final String channelSummary;
  final String message;
  final String status; // Draft, Broadcasted, Pending Sync
  final String timestampLabel;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'taluka': taluka,
        'severity': severity,
        'channelSummary': channelSummary,
        'message': message,
        'status': status,
        'timestampLabel': timestampLabel,
      };

  factory AuthorityAlert.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? 'ACTIVE').toString();
    final uiStatus = switch (rawStatus.toUpperCase()) {
      'ACTIVE' || 'BROADCASTED' => 'Broadcasted',
      'PENDING' => 'Pending Approval',
      'PENDING_SYNC' => 'Pending Sync',
      _ => rawStatus,
    };
    return AuthorityAlert(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Disaster Alert').toString(),
      taluka: (json['taluka'] ?? 'All').toString(),
      severity: (json['severity'] ?? 'WARNING').toString(),
      channelSummary:
          (json['channelSummary'] ?? json['source'] ?? 'Push + SMS Broadcast')
              .toString(),
      message: (json['message'] ?? '').toString(),
      status: uiStatus,
      timestampLabel:
          (json['timestampLabel'] ?? json['created_at'] ?? 'Just now')
              .toString(),
    );
  }
}
