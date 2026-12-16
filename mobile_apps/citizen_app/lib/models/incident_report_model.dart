/// Model representing a citizen incident report stored in `public.incidents`.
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
    this.referenceId = '',
    this.userId = '',
    this.title = '',
    this.supportingInfo = '',
    this.latitude,
    this.longitude,
    this.locationAccuracyMeters,
    this.isGeoVerified = false,
    this.photoPath = '',
    this.photoSignedUrl = '',
    this.photoCapturedAt,
    this.submittedBy = '',
    this.authorityNotes,
    this.verifiedBy,
    this.verifiedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String referenceId;
  final String userId;
  final String category;
  final String title;
  final String severity;
  final String taluka;
  final String locationNote;
  final String description;
  final String supportingInfo;
  final double? latitude;
  final double? longitude;
  final double? locationAccuracyMeters;
  final bool isGeoVerified;
  final String photoPath;
  final String photoSignedUrl;
  final DateTime? photoCapturedAt;
  final String submittedBy;
  final String reportedAtLabel;
  final String status;
  final String? authorityNotes;
  final String? verifiedBy;
  final DateTime? verifiedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get displayReference =>
      referenceId.isNotEmpty ? referenceId : id.substring(0, id.length.clamp(0, 8)).toUpperCase();

  String get statusDisplayLabel => switch (status.toLowerCase()) {
        'verified' => 'Verified by Authority',
        'in_progress' => 'Response In Progress',
        'resolved' => 'Resolved',
        'rejected' => 'Rejected',
        'pending_sync' => 'Saved Offline • Pending Sync',
        'syncing' => 'Syncing to Server...',
        'sync_failed' => 'Sync Failed',
        _ => 'Pending Review',
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'reference_id': referenceId,
        'user_id': userId,
        'category': category,
        'title': title,
        'severity': severity,
        'taluka': taluka,
        'location': locationNote,
        'description': description,
        'supporting_info': supportingInfo,
        'latitude': latitude,
        'longitude': longitude,
        'location_accuracy_meters': locationAccuracyMeters,
        'is_geo_verified': isGeoVerified,
        'photo_path': photoPath,
        'photo_signed_url': photoSignedUrl,
        if (photoCapturedAt != null)
          'photo_captured_at': photoCapturedAt!.toIso8601String(),
        'submitted_by': submittedBy,
        'status': status,
        'authority_notes': authorityNotes,
        'verified_by': verifiedBy,
        if (verifiedAt != null) 'verified_at': verifiedAt!.toIso8601String(),
        if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
        if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
      };

  factory IncidentReport.fromSupabase(
    Map<String, dynamic> raw, {
    String photoSignedUrl = '',
  }) {
    final createdAt = _parseDateTime(raw['created_at']);
    final updatedAt = _parseDateTime(raw['updated_at']);
    final verifiedAt = _parseDateTime(raw['verified_at']);
    final photoCapturedAt = _parseDateTime(raw['photo_captured_at']);

    return IncidentReport(
      id: (raw['id'] ?? '').toString(),
      referenceId: (raw['reference_id'] ?? '').toString(),
      userId: (raw['user_id'] ?? '').toString(),
      category: (raw['category'] ?? 'Waterlogging').toString(),
      title: (raw['title'] ?? '').toString(),
      severity: (raw['severity'] ?? 'Moderate').toString(),
      taluka: (raw['taluka'] ?? 'Chiplun').toString(),
      locationNote: (raw['location'] ?? raw['location_note'] ?? '').toString(),
      description: (raw['description'] ?? '').toString(),
      supportingInfo: (raw['supporting_info'] ?? '').toString(),
      latitude: _toDoubleOrNull(raw['latitude']),
      longitude: _toDoubleOrNull(raw['longitude']),
      locationAccuracyMeters: _toDoubleOrNull(raw['location_accuracy_meters']),
      isGeoVerified: raw['is_geo_verified'] == true,
      photoPath: (raw['photo_path'] ?? '').toString(),
      photoSignedUrl: photoSignedUrl.isNotEmpty
          ? photoSignedUrl
          : (raw['photo_signed_url'] ?? '').toString(),
      photoCapturedAt: photoCapturedAt,
      submittedBy: (raw['submitted_by'] ?? '').toString(),
      reportedAtLabel: _formatTimestamp(createdAt),
      status: (raw['status'] ?? 'pending_review').toString(),
      authorityNotes: raw['authority_notes']?.toString(),
      verifiedBy: raw['verified_by']?.toString(),
      verifiedAt: verifiedAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

DateTime? _parseDateTime(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  return DateTime.tryParse(raw.toString());
}

double? _toDoubleOrNull(dynamic raw) {
  if (raw == null) return null;
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  return double.tryParse(raw.toString());
}

String _formatTimestamp(DateTime? dt) {
  if (dt == null) return 'Recently';
  final local = dt.toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final hour12 = local.hour == 0
      ? 12
      : (local.hour > 12 ? local.hour - 12 : local.hour);
  final amPm = local.hour >= 12 ? 'PM' : 'AM';
  final min = local.minute.toString().padLeft(2, '0');
  return '${local.day} ${months[local.month - 1]} ${local.year}, $hour12:$min $amPm';
}
