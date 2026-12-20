/// Persistent taluka-scoped community incident notification stored in
/// Supabase `public.citizen_notifications`.
class CitizenNotification {
  const CitizenNotification({
    required this.id,
    required this.incidentId,
    required this.recipientUserId,
    required this.taluka,
    required this.title,
    required this.message,
    required this.incidentCategory,
    required this.createdAt,
    this.severity = 'Moderate',
    this.priority = 'community_alert',
    this.statusSnapshot = 'community_reported',
    this.latitude,
    this.longitude,
    this.isRead = false,
    this.readAt,
    this.isCached = false,
  });

  final String id;
  final String incidentId;
  final String recipientUserId;
  final String taluka;
  final String title;
  final String message;
  final String incidentCategory;
  final String severity;
  final String priority;
  final String statusSnapshot;
  final double? latitude;
  final double? longitude;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;
  final bool isCached;

  bool get isUnverifiedReport =>
      statusSnapshot.toLowerCase() == 'community_reported';

  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      !(latitude == 0.0 && longitude == 0.0);

  String get timeLabel {
    final diff = DateTime.now().difference(createdAt.toLocal());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    final local = createdAt.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }

  CitizenNotification copyWith({
    bool? isRead,
    DateTime? readAt,
    bool? isCached,
  }) {
    return CitizenNotification(
      id: id,
      incidentId: incidentId,
      recipientUserId: recipientUserId,
      taluka: taluka,
      title: title,
      message: message,
      incidentCategory: incidentCategory,
      severity: severity,
      priority: priority,
      statusSnapshot: statusSnapshot,
      latitude: latitude,
      longitude: longitude,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
      isCached: isCached ?? this.isCached,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'incident_id': incidentId,
        'recipient_user_id': recipientUserId,
        'taluka': taluka,
        'title': title,
        'message': message,
        'incident_category': incidentCategory,
        'severity': severity,
        'priority': priority,
        'status_snapshot': statusSnapshot,
        'latitude': latitude,
        'longitude': longitude,
        'is_read': isRead,
        if (readAt != null) 'read_at': readAt!.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
      };

  factory CitizenNotification.fromJson(
    Map<String, dynamic> json, {
    bool isCached = false,
  }) {
    final createdAt = DateTime.tryParse(
          (json['created_at'] ?? '').toString(),
        ) ??
        DateTime.now();
    final readAt = DateTime.tryParse((json['read_at'] ?? '').toString());
    return CitizenNotification(
      id: (json['id'] ?? '').toString(),
      incidentId: (json['incident_id'] ?? '').toString(),
      recipientUserId: (json['recipient_user_id'] ?? '').toString(),
      taluka: (json['taluka'] ?? '').toString(),
      title: (json['title'] ?? 'Community Incident Alert').toString(),
      message: (json['message'] ?? '').toString(),
      incidentCategory:
          (json['incident_category'] ?? json['category'] ?? 'Incident')
              .toString(),
      severity: (json['severity'] ?? 'Moderate').toString(),
      priority: (json['priority'] ?? 'community_alert').toString(),
      statusSnapshot:
          (json['status_snapshot'] ?? 'community_reported').toString(),
      latitude: _toDoubleOrNull(json['latitude']),
      longitude: _toDoubleOrNull(json['longitude']),
      isRead: json['is_read'] == true,
      readAt: readAt,
      createdAt: createdAt,
      isCached: isCached,
    );
  }

  static double? _toDoubleOrNull(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString());
  }
}
