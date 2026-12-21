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
    this.riskClassification = 'general_infrastructure',
    this.threatToSafety = false,
    this.immediatePublicAwareness = false,
    this.classificationRuleKey = '',
    this.authorityNotified = false,
    this.officialWarning = false,
    this.escalatedAlertId,
    this.confirmCount = 0,
    this.cannotConfirmCount = 0,
    this.inaccurateCount = 0,
    this.worsenedCount = 0,
    this.communityVerificationStatus = 'community_unverified',
    this.duplicateOfId,
    this.staleFlaggedAt,
    this.lastRevalidatedAt,
    this.staleReason,
    this.verificationHistory = const [],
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
  final String riskClassification;
  final bool threatToSafety;
  final bool immediatePublicAwareness;
  final String classificationRuleKey;
  final bool authorityNotified;
  final bool officialWarning;
  final String? escalatedAlertId;
  static const int defaultCommunityConfirmThreshold = 3;

  final int confirmCount;
  final int cannotConfirmCount;
  final int inaccurateCount;
  final int worsenedCount;
  final String communityVerificationStatus;
  final String? duplicateOfId;
  final DateTime? staleFlaggedAt;
  final DateTime? lastRevalidatedAt;
  final String? staleReason;
  final List<Map<String, dynamic>> verificationHistory;
  final String? authorityNotes;
  final String? verifiedBy;
  final DateTime? verifiedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get displayReference =>
      referenceId.isNotEmpty ? referenceId : id.substring(0, id.length.clamp(0, 8)).toUpperCase();

  bool get isCommunityUnverified => status.toLowerCase() == 'community_reported';

  bool get isPublicMapVisible => const {
        'community_reported',
        'verified',
        'in_progress',
        'resolved',
      }.contains(status.toLowerCase());

  bool get isStale {
    final lower = status.toLowerCase();
    if (lower == 'resolved' || lower == 'rejected') return false;
    if (staleFlaggedAt != null) return true;
    final anchor = lastRevalidatedAt ?? verifiedAt ?? createdAt;
    if (anchor == null) return false;
    final ageHours = DateTime.now().toUtc().difference(anchor.toUtc()).inMinutes / 60.0;
    if (lower == 'community_reported') return ageHours >= 12.0;
    if (lower == 'verified' || lower == 'in_progress') return ageHours >= 24.0;
    return false;
  }

  String get statusDisplayLabel => switch (status.toLowerCase()) {
        'community_reported' || 'unverified' => 'Community Report • Unverified',
        'pending_verification' || 'pending_review' => 'Pending Authority Review',
        'verified' => 'Verified by Authority',
        'in_progress' => 'Response In Progress',
        'resolved' => 'Resolved',
        'rejected' => 'Rejected',
        'pending_sync' => 'Saved Offline • Pending Sync',
        'syncing' => 'Syncing to Server...',
        'sync_failed' => 'Sync Failed',
        _ => 'Pending Review',
      };

  /// Canonical 3-tier verification state that preserves existing `status`.
  String get resolvedCommunityStatus {
    if (status.toLowerCase() == 'verified' ||
        communityVerificationStatus.toLowerCase() == 'officially_verified') {
      return 'officially_verified';
    }
    if (communityVerificationStatus.toLowerCase() == 'community_confirmed') {
      return 'community_confirmed';
    }
    return 'community_unverified';
  }

  /// Clear citizen-facing verification label for the 3-tier model.
  String get communityVerificationLabel => switch (resolvedCommunityStatus) {
        'officially_verified' => 'Officially Verified',
        'community_confirmed' => 'Community Confirmed',
        _ => 'Community Unverified',
      };

  IncidentReport copyWith({
    String? status,
    int? confirmCount,
    int? cannotConfirmCount,
    int? inaccurateCount,
    int? worsenedCount,
    String? communityVerificationStatus,
    DateTime? staleFlaggedAt,
    String? staleReason,
    bool? officialWarning,
  }) =>
      IncidentReport(
        id: id,
        referenceId: referenceId,
        userId: userId,
        category: category,
        title: title,
        severity: severity,
        taluka: taluka,
        locationNote: locationNote,
        description: description,
        supportingInfo: supportingInfo,
        latitude: latitude,
        longitude: longitude,
        locationAccuracyMeters: locationAccuracyMeters,
        isGeoVerified: isGeoVerified,
        photoPath: photoPath,
        photoSignedUrl: photoSignedUrl,
        photoCapturedAt: photoCapturedAt,
        submittedBy: submittedBy,
        reportedAtLabel: reportedAtLabel,
        status: status ?? this.status,
        riskClassification: riskClassification,
        threatToSafety: threatToSafety,
        immediatePublicAwareness: immediatePublicAwareness,
        classificationRuleKey: classificationRuleKey,
        authorityNotified: authorityNotified,
        officialWarning: officialWarning ?? this.officialWarning,
        escalatedAlertId: escalatedAlertId,
        confirmCount: confirmCount ?? this.confirmCount,
        cannotConfirmCount: cannotConfirmCount ?? this.cannotConfirmCount,
        inaccurateCount: inaccurateCount ?? this.inaccurateCount,
        worsenedCount: worsenedCount ?? this.worsenedCount,
        communityVerificationStatus:
            communityVerificationStatus ?? this.communityVerificationStatus,
        duplicateOfId: duplicateOfId,
        staleFlaggedAt: staleFlaggedAt ?? this.staleFlaggedAt,
        lastRevalidatedAt: lastRevalidatedAt,
        staleReason: staleReason ?? this.staleReason,
        verificationHistory: verificationHistory,
        authorityNotes: authorityNotes,
        verifiedBy: verifiedBy,
        verifiedAt: verifiedAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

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
        'risk_classification': riskClassification,
        'threat_to_safety': threatToSafety,
        'immediate_public_awareness': immediatePublicAwareness,
        'classification_rule_key': classificationRuleKey,
        'authority_notified': authorityNotified,
        'official_warning': officialWarning,
        'escalated_alert_id': escalatedAlertId,
        'confirm_count': confirmCount,
        'cannot_confirm_count': cannotConfirmCount,
        'inaccurate_count': inaccurateCount,
        'worsened_count': worsenedCount,
        'community_verification_status': resolvedCommunityStatus,
        'duplicate_of_id': duplicateOfId,
        if (staleFlaggedAt != null)
          'stale_flagged_at': staleFlaggedAt!.toIso8601String(),
        if (lastRevalidatedAt != null)
          'last_revalidated_at': lastRevalidatedAt!.toIso8601String(),
        'stale_reason': staleReason,
        'verification_history': verificationHistory,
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
    final staleFlaggedAt = _parseDateTime(raw['stale_flagged_at']);
    final lastRevalidatedAt = _parseDateTime(raw['last_revalidated_at']);
    final historyRaw = raw['verification_history'];
    final historyList = historyRaw is List
        ? historyRaw.whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];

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
      latitude: _toDoubleOrNull(raw['latitude'] ?? raw['lat']),
      longitude: _toDoubleOrNull(raw['longitude'] ?? raw['long']),
      locationAccuracyMeters: _toDoubleOrNull(raw['location_accuracy_meters']),
      isGeoVerified: raw['is_geo_verified'] == true,
      photoPath: (raw['photo_path'] ?? '').toString(),
      photoSignedUrl: photoSignedUrl.isNotEmpty
          ? photoSignedUrl
          : (raw['photo_signed_url'] ?? raw['photo_url'] ?? '').toString(),
      photoCapturedAt: photoCapturedAt,
      submittedBy: (raw['submitted_by'] ?? '').toString(),
      reportedAtLabel: _formatTimestamp(createdAt),
      status: (raw['status'] ?? 'pending_verification').toString(),
      riskClassification:
          (raw['risk_classification'] ?? 'general_infrastructure').toString(),
      threatToSafety: raw['threat_to_safety'] == true,
      immediatePublicAwareness: raw['immediate_public_awareness'] == true,
      classificationRuleKey: (raw['classification_rule_key'] ?? '').toString(),
      authorityNotified: raw['authority_notified'] == true,
      officialWarning: raw['official_warning'] == true,
      escalatedAlertId: raw['escalated_alert_id']?.toString(),
      confirmCount: _toIntOrZero(raw['confirm_count']),
      cannotConfirmCount: _toIntOrZero(raw['cannot_confirm_count']),
      inaccurateCount: _toIntOrZero(raw['inaccurate_count']),
      worsenedCount: _toIntOrZero(raw['worsened_count']),
      communityVerificationStatus: _resolveInitialCommunityStatus(
        raw['community_verification_status'],
        (raw['status'] ?? '').toString(),
      ),
      duplicateOfId: raw['duplicate_of_id']?.toString(),
      staleFlaggedAt: staleFlaggedAt,
      lastRevalidatedAt: lastRevalidatedAt,
      staleReason: raw['stale_reason']?.toString(),
      verificationHistory: historyList,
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

int _toIntOrZero(dynamic raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw?.toString() ?? '') ?? 0;
}

String _resolveInitialCommunityStatus(dynamic rawComm, String rawStatus) {
  final lowerStatus = rawStatus.trim().toLowerCase();
  if (lowerStatus == 'verified') return 'officially_verified';
  final lowerComm = (rawComm ?? '').toString().trim().toLowerCase();
  if (lowerComm == 'officially_verified' ||
      lowerComm == 'community_confirmed' ||
      lowerComm == 'community_unverified') {
    return lowerComm;
  }
  return 'community_unverified';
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
