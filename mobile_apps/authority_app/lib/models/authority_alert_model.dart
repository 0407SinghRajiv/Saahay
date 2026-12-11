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
  final String status; // Draft, Broadcasted
  final String timestampLabel;
}
