import 'dart:convert';

/// Types of user-initiated operations persisted offline for background sync.
enum QueuedOperationType {
  sos,
  incident,
  lostFound;

  int get priority => switch (this) {
        QueuedOperationType.sos => 0,
        QueuedOperationType.incident => 1,
        QueuedOperationType.lostFound => 2,
      };

  String get dbValue => switch (this) {
        QueuedOperationType.sos => 'sos',
        QueuedOperationType.incident => 'incident',
        QueuedOperationType.lostFound => 'lost_found',
      };

  static QueuedOperationType fromDb(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'sos' => QueuedOperationType.sos,
      'incident' => QueuedOperationType.incident,
      _ => QueuedOperationType.lostFound,
    };
  }
}

/// Lifecycle state of an offline-queued operation.
enum QueuedOperationStatus {
  pending,
  syncing,
  submitted,
  failed;

  String get dbValue => name;

  static QueuedOperationStatus fromDb(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'syncing' => QueuedOperationStatus.syncing,
      'submitted' => QueuedOperationStatus.submitted,
      'failed' => QueuedOperationStatus.failed,
      _ => QueuedOperationStatus.pending,
    };
  }
}

/// Persistent offline operation record stored in SQLite `sync_queue`.
class QueuedSyncOperation {
  const QueuedSyncOperation({
    required this.requestId,
    required this.userId,
    required this.type,
    required this.status,
    required this.payload,
    required this.createdAt,
    required this.updatedAt,
    this.localMediaPath,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
    this.remoteId,
  });

  final String requestId;
  final String userId;
  final QueuedOperationType type;
  final QueuedOperationStatus status;
  final Map<String, dynamic> payload;
  final String? localMediaPath;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;
  final String? remoteId;
  final DateTime createdAt;
  final DateTime updatedAt;

  int get priority => type.priority;

  bool get isPendingOrSyncing =>
      status == QueuedOperationStatus.pending ||
      status == QueuedOperationStatus.syncing;

  QueuedSyncOperation copyWith({
    QueuedOperationStatus? status,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
    String? remoteId,
    DateTime? updatedAt,
  }) {
    return QueuedSyncOperation(
      requestId: requestId,
      userId: userId,
      type: type,
      status: status ?? this.status,
      payload: payload,
      localMediaPath: localMediaPath,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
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
      'localMediaPath': localMediaPath,
      'retryCount': retryCount,
      'nextRetryAtMs': nextRetryAt?.millisecondsSinceEpoch ?? 0,
      'lastError': lastError,
      'remoteId': remoteId,
      'createdAtMs': createdAt.millisecondsSinceEpoch,
      'updatedAtMs': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory QueuedSyncOperation.fromMap(Map<dynamic, dynamic> raw) {
    final payloadRaw = (raw['payloadJson'] ?? '{}').toString();
    Map<String, dynamic> decodedPayload = const {};
    try {
      final parsed = jsonDecode(payloadRaw);
      if (parsed is Map<String, dynamic>) {
        decodedPayload = parsed;
      } else if (parsed is Map) {
        decodedPayload = Map<String, dynamic>.from(parsed);
      }
    } catch (_) {}

    final nextRetryMs = (raw['nextRetryAtMs'] as num?)?.toInt() ?? 0;
    final createdMs = (raw['createdAtMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    final updatedMs = (raw['updatedAtMs'] as num?)?.toInt() ?? createdMs;

    return QueuedSyncOperation(
      requestId: (raw['requestId'] ?? '').toString(),
      userId: (raw['userId'] ?? '').toString(),
      type: QueuedOperationType.fromDb((raw['opType'] ?? '').toString()),
      status: QueuedOperationStatus.fromDb((raw['status'] ?? '').toString()),
      payload: decodedPayload,
      localMediaPath: raw['localMediaPath']?.toString(),
      retryCount: (raw['retryCount'] as num?)?.toInt() ?? 0,
      nextRetryAt: nextRetryMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(nextRetryMs)
          : null,
      lastError: raw['lastError']?.toString(),
      remoteId: raw['remoteId']?.toString(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
    );
  }
}
