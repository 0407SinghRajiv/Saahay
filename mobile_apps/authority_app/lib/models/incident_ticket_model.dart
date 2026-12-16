enum IncidentStatus {
  communityReported,
  pendingVerification,
  open,
  verified,
  inProgress,
  resolved,
  rejected,
}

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
    this.title = '',
    this.riskClassification = 'general_infrastructure',
    this.threatToSafety = false,
    this.immediatePublicAwareness = false,
    this.isStale = false,
    this.staleReason,
    this.officialWarning = false,
    this.confirmCount = 0,
    this.inaccurateCount = 0,
    this.worsenedCount = 0,
    this.photoUrl = '',
    this.latitude,
    this.longitude,
    this.verifiedBy,
    this.authorityNotes,
    this.verificationHistory = const [],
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
  final String title;
  final String riskClassification;
  final bool threatToSafety;
  final bool immediatePublicAwareness;
  final bool isStale;
  final String? staleReason;
  final bool officialWarning;
  final int confirmCount;
  final int inaccurateCount;
  final int worsenedCount;
  final String photoUrl;
  final double? latitude;
  final double? longitude;
  final String? verifiedBy;
  final String? authorityNotes;
  final List<Map<String, dynamic>> verificationHistory;

  bool get isCriticalUnverified => status == IncidentStatus.communityReported;
  bool get isPendingReview =>
      status == IncidentStatus.pendingVerification || status == IncidentStatus.open;

  IncidentTicket copyWith({
    IncidentStatus? status,
    String? severity,
    bool? isStale,
    String? staleReason,
    bool? officialWarning,
    String? verifiedBy,
    String? authorityNotes,
    List<Map<String, dynamic>>? verificationHistory,
  }) {
    return IncidentTicket(
      id: id,
      category: category,
      severity: severity ?? this.severity,
      taluka: taluka,
      location: location,
      summary: summary,
      reportedBy: reportedBy,
      reportedAtLabel: reportedAtLabel,
      status: status ?? this.status,
      title: title,
      riskClassification: riskClassification,
      threatToSafety: threatToSafety,
      immediatePublicAwareness: immediatePublicAwareness,
      isStale: isStale ?? this.isStale,
      staleReason: staleReason ?? this.staleReason,
      officialWarning: officialWarning ?? this.officialWarning,
      confirmCount: confirmCount,
      inaccurateCount: inaccurateCount,
      worsenedCount: worsenedCount,
      photoUrl: photoUrl,
      latitude: latitude,
      longitude: longitude,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      authorityNotes: authorityNotes ?? this.authorityNotes,
      verificationHistory: verificationHistory ?? this.verificationHistory,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'severity': severity,
        'taluka': taluka,
        'location': location,
        'summary': summary,
        'reportedBy': reportedBy,
        'reportedAtLabel': reportedAtLabel,
        'status': status.name,
        'risk_classification': riskClassification,
        'threat_to_safety': threatToSafety,
        'immediate_public_awareness': immediatePublicAwareness,
        'is_stale': isStale,
        'stale_reason': staleReason,
        'official_warning': officialWarning,
        'confirm_count': confirmCount,
        'inaccurate_count': inaccurateCount,
        'worsened_count': worsenedCount,
        'photo_url': photoUrl,
        'latitude': latitude,
        'longitude': longitude,
        'verified_by': verifiedBy,
        'authority_notes': authorityNotes,
        'verification_history': verificationHistory,
      };

  factory IncidentTicket.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? 'open').toString().toLowerCase();
    final status = switch (rawStatus) {
      'community_reported' || 'communityreported' || 'unverified' =>
        IncidentStatus.communityReported,
      'pending_verification' || 'pendingverification' || 'pending_review' =>
        IncidentStatus.pendingVerification,
      'verified' => IncidentStatus.verified,
      'in_progress' || 'inprogress' || 'dispatched' => IncidentStatus.inProgress,
      'resolved' || 'closed' => IncidentStatus.resolved,
      'rejected' => IncidentStatus.rejected,
      _ => IncidentStatus.open,
    };
    final historyRaw = json['verification_history'];
    final historyList = historyRaw is List
        ? historyRaw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    return IncidentTicket(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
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
      riskClassification:
          (json['risk_classification'] ?? 'general_infrastructure').toString(),
      threatToSafety: json['threat_to_safety'] == true,
      immediatePublicAwareness: json['immediate_public_awareness'] == true,
      isStale: json['is_stale'] == true || json['stale_flagged_at'] != null,
      staleReason: json['stale_reason']?.toString(),
      officialWarning: json['official_warning'] == true,
      confirmCount: (json['confirm_count'] as num?)?.toInt() ?? 0,
      inaccurateCount: (json['inaccurate_count'] as num?)?.toInt() ?? 0,
      worsenedCount: (json['worsened_count'] as num?)?.toInt() ?? 0,
      photoUrl: (json['photo_url'] ?? json['photo_signed_url'] ?? '').toString(),
      latitude: (json['latitude'] ?? json['lat'] as num?)?.toDouble(),
      longitude: (json['longitude'] ?? json['long'] as num?)?.toDouble(),
      verifiedBy: json['verified_by']?.toString(),
      authorityNotes:
          (json['authority_notes'] ?? json['auditRemarks'])?.toString(),
      verificationHistory: historyList,
    );
  }
}
