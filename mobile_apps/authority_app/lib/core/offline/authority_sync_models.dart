import 'dart:convert';

enum AuthorityQueuedOpType {
  sosUpdate,
  alertBroadcast,
  shelterOccupancy,
  rescueDispatch,
  incidentVerify,
}

extension AuthorityQueuedOpTypeX on AuthorityQueuedOpType {
  String get dbValue => switch (this) {
        AuthorityQueuedOpType.sosUpdate => 'sos_update',
        AuthorityQueuedOpType.alertBroadcast => 'alert_broadcast',
        AuthorityQueuedOpType.shelterOccupancy => 'shelter_occupancy',
        AuthorityQueuedOpType.rescueDispatch => 'rescue_dispatch',
        AuthorityQueuedOpType.incidentVerify => 'incident_verify',
      };

  /// Priority 0 = SOS dispatch/triage, urgent alert broadcasts, & critical incident verification first.
  int get defaultPriority => switch (this) {
        AuthorityQueuedOpType.sosUpdate => 0,
        AuthorityQueuedOpType.alertBroadcast => 0,
        AuthorityQueuedOpType.incidentVerify => 0,
        AuthorityQueuedOpType.rescueDispatch => 1,
        AuthorityQueuedOpType.shelterOccupancy => 2,
      };

  String get displayLabel => switch (this) {
        AuthorityQueuedOpType.sosUpdate => 'SOS Action',
        AuthorityQueuedOpType.alertBroadcast => 'Alert Broadcast',
        AuthorityQueuedOpType.rescueDispatch => 'Team Dispatch',
        AuthorityQueuedOpType.shelterOccupancy => 'Shelter Update',
        AuthorityQueuedOpType.incidentVerify => 'Incident Verification',
      };

  static AuthorityQueuedOpType fromDb(String raw) {
    return switch (raw) {
      'sos_update' => AuthorityQueuedOpType.sosUpdate,
      'alert_broadcast' => AuthorityQueuedOpType.alertBroadcast,
      'rescue_dispatch' => AuthorityQueuedOpType.rescueDispatch,
      'incident_verify' => AuthorityQueuedOpType.incidentVerify,
      _ => AuthorityQueuedOpType.shelterOccupancy,
    };
  }
}

enum AuthorityOpStatus {
  pending,
  syncing,
  submitted,
  failed,
}

extension AuthorityOpStatusX on AuthorityOpStatus {
  String get dbValue => switch (this) {
        AuthorityOpStatus.pending => 'pending',
        AuthorityOpStatus.syncing => 'syncing',
        AuthorityOpStatus.submitted => 'submitted',
        AuthorityOpStatus.failed => 'failed',
      };

  static AuthorityOpStatus fromDb(String raw) {
    return switch (raw) {
      'syncing' => AuthorityOpStatus.syncing,
      'submitted' => AuthorityOpStatus.submitted,
      'failed' => AuthorityOpStatus.failed,
      _ => AuthorityOpStatus.pending,
    };
  }
}

/// Durable command mutation queued locally when an authority officer operates
/// offline or over unstable 2G/3G links during disaster response.
class AuthorityQueuedOp {
  AuthorityQueuedOp({
    required this.requestId,
    required this.userId,
    required this.type,
    required this.status,
    required this.payload,
    required this.createdAt,
    required this.updatedAt,
    int? priority,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
    this.remoteId,
  }) : priority = priority ?? type.defaultPriority;

  final String requestId;
  final String userId;
  final AuthorityQueuedOpType type;
  final int priority;
  final AuthorityOpStatus status;
  final Map<String, dynamic> payload;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;
  final String? remoteId;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPendingOrSyncing =>
      status == AuthorityOpStatus.pending ||
      status == AuthorityOpStatus.syncing;

  AuthorityQueuedOp copyWith({
    AuthorityOpStatus? status,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
    String? remoteId,
    DateTime? updatedAt,
  }) {
    return AuthorityQueuedOp(
      requestId: requestId,
      userId: userId,
      type: type,
      priority: priority,
      status: status ?? this.status,
      payload: payload,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt:
          clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      remoteId: remoteId ?? this.remoteId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'requestId': requestId,
      'userId': userId,
      'opType': type.dbValue,
      'priority': priority,
      'status': status.dbValue,
      'payloadJson': jsonEncode(payload),
      'retryCount': retryCount,
      'nextRetryAtMs': nextRetryAt?.millisecondsSinceEpoch ?? 0,
      'lastError': lastError,
      'remoteId': remoteId,
      'createdAtMs': createdAt.millisecondsSinceEpoch,
      'updatedAtMs': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory AuthorityQueuedOp.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> decodedPayload = const {};
    final rawPayload = map['payloadJson']?.toString() ?? '{}';
    try {
      final parsed = jsonDecode(rawPayload);
      if (parsed is Map<String, dynamic>) {
        decodedPayload = parsed;
      } else if (parsed is Map) {
        decodedPayload = Map<String, dynamic>.from(parsed);
      }
    } catch (_) {}

    final nextRetryMs = (map['nextRetryAtMs'] as num?)?.toInt() ?? 0;
    return AuthorityQueuedOp(
      requestId: (map['requestId'] ?? '').toString(),
      userId: (map['userId'] ?? '').toString(),
      type: AuthorityQueuedOpTypeX.fromDb((map['opType'] ?? '').toString()),
      priority: (map['priority'] as num?)?.toInt(),
      status: AuthorityOpStatusX.fromDb((map['status'] ?? 'pending').toString()),
      payload: decodedPayload,
      retryCount: (map['retryCount'] as num?)?.toInt() ?? 0,
      nextRetryAt: nextRetryMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(nextRetryMs)
          : null,
      lastError: map['lastError']?.toString(),
      remoteId: map['remoteId']?.toString(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['createdAtMs'] as num?)?.toInt() ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updatedAtMs'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}
