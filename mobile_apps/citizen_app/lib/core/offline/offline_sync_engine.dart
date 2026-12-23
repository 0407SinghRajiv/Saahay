import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'connectivity_service.dart';
import 'offline_database_service.dart';
import 'sync_queue_models.dart';

/// Outcome returned by an individual operation sync handler.
class SyncOpAttemptResult {
  const SyncOpAttemptResult.success({this.remoteId})
      : succeeded = true,
        isTransientError = false,
        errorMessage = null;

  const SyncOpAttemptResult.transientFailure(this.errorMessage)
      : succeeded = false,
        isTransientError = true,
        remoteId = null;

  const SyncOpAttemptResult.permanentFailure(this.errorMessage)
      : succeeded = false,
        isTransientError = false,
        remoteId = null;

  final bool succeeded;
  final bool isTransientError;
  final String? remoteId;
  final String? errorMessage;
}

/// Priority-ordered offline sync engine with exponential backoff and
/// idempotent request deduplication.
///
/// Order of execution when connectivity returns:
/// 1. Pending SOS distress signals (priority 0)
/// 2. Pending geo-tagged Incident Reports (priority 1)
/// 3. Pending Lost & Found reports (priority 2)
class OfflineSyncEngine extends ChangeNotifier {
  OfflineSyncEngine({
    required OfflineDatabaseService database,
    required this._connectivity,
    DateTime Function()? clock,
    this.maxRetries = 6,
  })  : _db = database,
        _clock = clock ?? DateTime.now {
    _connectivity.addOnReconnectListener(_handleReconnect);
  }

  final OfflineDatabaseService _db;
  final ConnectivityService _connectivity;
  final DateTime Function() _clock;
  final int maxRetries;

  Future<SyncOpAttemptResult> Function(QueuedSyncOperation op)? onSyncSos;
  Future<SyncOpAttemptResult> Function(QueuedSyncOperation op)? onSyncIncident;
  Future<SyncOpAttemptResult> Function(QueuedSyncOperation op)? onSyncLostFound;

  String? _activeUserId;
  List<QueuedSyncOperation> _operations = const [];
  bool _isSyncing = false;
  bool _disposed = false;
  DateTime? _lastSuccessfulSyncAt;
  Timer? _retryTimer;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  List<QueuedSyncOperation> get operations => List.unmodifiable(_operations);
  bool get isSyncing => _isSyncing;
  DateTime? get lastSuccessfulSyncAt => _lastSuccessfulSyncAt;

  int get pendingCount => _operations
      .where((op) =>
          op.status == QueuedOperationStatus.pending ||
          op.status == QueuedOperationStatus.syncing)
      .length;

  int get failedCount => _operations
      .where((op) => op.status == QueuedOperationStatus.failed)
      .length;

  int get pendingSosCount => _operations
      .where((op) =>
          op.type == QueuedOperationType.sos && op.isPendingOrSyncing)
      .length;

  QueuedSyncOperation? get latestPendingOrFailedSos {
    for (final op in _operations) {
      if (op.type == QueuedOperationType.sos &&
          op.status != QueuedOperationStatus.submitted) {
        return op;
      }
    }
    return null;
  }

  List<QueuedSyncOperation> pendingForType(QueuedOperationType type) =>
      _operations
          .where(
            (op) =>
                op.type == type &&
                op.status != QueuedOperationStatus.submitted,
          )
          .toList();

  /// Binds the queue to the authenticated user and loads persisted operations.
  Future<void> bindUser(String? userId) async {
    if (_disposed) return;
    if (userId == null || userId.trim().isEmpty) {
      _activeUserId = null;
      _operations = const [];
      _retryTimer?.cancel();
      _retryTimer = null;
      _safeNotify();
      return;
    }

    if (_activeUserId == userId) return;
    _activeUserId = userId;
    await reloadQueue();
  }

  Future<void> reloadQueue() async {
    if (_disposed) return;
    final userId = _activeUserId;
    if (userId == null || userId.isEmpty) {
      _operations = const [];
      _safeNotify();
      return;
    }

    final ops = await _db.listOperations(userId: userId);
    if (_disposed) return;
    // Recover any operations left in `syncing` after a sudden crash/restart.
    final normalized = <QueuedSyncOperation>[];
    for (final op in ops) {
      if (op.status == QueuedOperationStatus.syncing) {
        await _db.updateOperationStatus(
          requestId: op.requestId,
          status: QueuedOperationStatus.pending,
          retryCount: op.retryCount,
          nextRetryAt: op.nextRetryAt,
          lastError: op.lastError,
          remoteId: op.remoteId,
        );
        normalized.add(op.copyWith(status: QueuedOperationStatus.pending));
      } else {
        normalized.add(op);
      }
    }
    _operations = normalized;
    _safeNotify();
  }

  Future<void> enqueue(QueuedSyncOperation op) async {
    await _db.enqueueOperation(op);
    if (_activeUserId == op.userId) {
      await reloadQueue();
    }
    _scheduleRetryIfNeeded();
  }

  Future<void> markSubmitted(String requestId, {String? remoteId}) async {
    await _db.updateOperationStatus(
      requestId: requestId,
      status: QueuedOperationStatus.submitted,
      retryCount: 0,
      nextRetryAt: null,
      lastError: null,
      remoteId: remoteId,
    );
    _lastSuccessfulSyncAt = _clock();
    await reloadQueue();
  }

  Future<void> retryOperation(String requestId) async {
    final idx = _operations.indexWhere((o) => o.requestId == requestId);
    if (idx < 0) return;
    final op = _operations[idx];
    await _db.updateOperationStatus(
      requestId: requestId,
      status: QueuedOperationStatus.pending,
      retryCount: 0,
      nextRetryAt: null,
      lastError: null,
      remoteId: op.remoteId,
    );
    await reloadQueue();
    await syncPendingOperations(ignoreBackoff: true);
  }

  Future<void> removeOperation(String requestId) async {
    final idx = _operations.indexWhere((o) => o.requestId == requestId);
    if (idx >= 0) {
      final mediaPath = _operations[idx].localMediaPath;
      if (mediaPath != null && mediaPath.isNotEmpty) {
        await _db.deleteOfflineMedia(mediaPath);
      }
    }
    await _db.deleteOperation(requestId);
    await reloadQueue();
  }

  void recordSuccessfulSyncTimestamp() {
    _lastSuccessfulSyncAt = _clock();
    _safeNotify();
  }

  void _handleReconnect() {
    if (pendingCount > 0) {
      unawaited(syncPendingOperations(ignoreBackoff: true));
    }
  }

  /// Computes bounded exponential backoff with small jitter.
  Duration computeBackoff(int retryCount, {int? jitterSeed}) {
    final clampedAttempt = retryCount.clamp(0, 6);
    final baseSeconds = min(120, 2 * (1 << clampedAttempt));
    final jitterMs = jitterSeed != null
        ? (jitterSeed % 500)
        : Random().nextInt(500);
    return Duration(seconds: baseSeconds, milliseconds: jitterMs);
  }

  /// Synchronizes pending operations in priority order (SOS -> Incident -> Lost&Found).
  Future<void> syncPendingOperations({bool ignoreBackoff = false}) async {
    final userId = _activeUserId;
    if (_disposed || _isSyncing || userId == null || userId.isEmpty) return;
    if (_connectivity.isOffline) return;

    _isSyncing = true;
    _safeNotify();

    try {
      await reloadQueue();
      final now = _clock();
      final candidates = _operations.where((op) {
        if (op.status != QueuedOperationStatus.pending) return false;
        if (!ignoreBackoff &&
            op.nextRetryAt != null &&
            now.isBefore(op.nextRetryAt!)) {
          return false;
        }
        return true;
      }).toList();

      if (candidates.isEmpty) {
        return;
      }

      // Enforce priority order: SOS (0) -> Incident (1) -> Lost & Found (2)
      candidates.sort((a, b) {
        final pCmp = a.priority.compareTo(b.priority);
        if (pCmp != 0) return pCmp;
        return a.createdAt.compareTo(b.createdAt);
      });

      for (final op in candidates) {
        if (_connectivity.isOffline) break;

        final handler = switch (op.type) {
          QueuedOperationType.sos => onSyncSos,
          QueuedOperationType.incident => onSyncIncident,
          QueuedOperationType.lostFound => onSyncLostFound,
        };
        if (handler == null) continue;

        await _db.updateOperationStatus(
          requestId: op.requestId,
          status: QueuedOperationStatus.syncing,
          retryCount: op.retryCount,
          nextRetryAt: op.nextRetryAt,
          lastError: null,
          remoteId: op.remoteId,
        );
        await reloadQueue();

        SyncOpAttemptResult outcome;
        try {
          outcome = await handler(op);
        } catch (err) {
          outcome = SyncOpAttemptResult.transientFailure(err.toString());
        }

        if (outcome.succeeded) {
          await _db.updateOperationStatus(
            requestId: op.requestId,
            status: QueuedOperationStatus.submitted,
            retryCount: op.retryCount,
            nextRetryAt: null,
            lastError: null,
            remoteId: outcome.remoteId ?? op.remoteId,
          );
          if (op.localMediaPath != null && op.localMediaPath!.isNotEmpty) {
            await _db.deleteOfflineMedia(op.localMediaPath!);
          }
          _lastSuccessfulSyncAt = _clock();
          _connectivity.reportNetworkSuccess();
        } else if (outcome.isTransientError) {
          final nextRetryCount = op.retryCount + 1;
          if (nextRetryCount > maxRetries) {
            await _db.updateOperationStatus(
              requestId: op.requestId,
              status: QueuedOperationStatus.failed,
              retryCount: nextRetryCount,
              nextRetryAt: null,
              lastError: outcome.errorMessage ?? 'Sync timed out after retries.',
              remoteId: op.remoteId,
            );
          } else {
            final delay = computeBackoff(op.retryCount);
            await _db.updateOperationStatus(
              requestId: op.requestId,
              status: QueuedOperationStatus.pending,
              retryCount: nextRetryCount,
              nextRetryAt: _clock().add(delay),
              lastError: outcome.errorMessage,
              remoteId: op.remoteId,
            );
          }
          _connectivity.reportNetworkFailure();
          // Stop further network requests if backend/connection dropped,
          // except continue checking if this was a single timeout? Still safer
          // to avoid hammering a dead 2G connection.
          break;
        } else {
          // Permanent 4xx/validation failure: mark failed and continue syncing remaining items.
          await _db.updateOperationStatus(
            requestId: op.requestId,
            status: QueuedOperationStatus.failed,
            retryCount: op.retryCount,
            nextRetryAt: null,
            lastError: outcome.errorMessage ?? 'Rejected by server.',
            remoteId: op.remoteId,
          );
        }
      }
    } finally {
      _isSyncing = false;
      await reloadQueue();
      _scheduleRetryIfNeeded();
    }
  }

  void _scheduleRetryIfNeeded() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_disposed || _connectivity.isOffline) return;

    DateTime? earliest;
    final now = _clock();
    for (final op in _operations) {
      if (op.status != QueuedOperationStatus.pending) continue;
      final candidate = op.nextRetryAt ?? now;
      if (earliest == null || candidate.isBefore(earliest)) {
        earliest = candidate;
      }
    }
    if (earliest == null) return;

    final wait = earliest.difference(now);
    final safeWait = wait.isNegative ? const Duration(seconds: 2) : wait;
    // Cap timer so unit tests / battery stay clean
    final capped = safeWait > const Duration(minutes: 2)
        ? const Duration(minutes: 2)
        : safeWait;

    _retryTimer = Timer(capped, () {
      if (_disposed) return;
      unawaited(syncPendingOperations());
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _connectivity.removeOnReconnectListener(_handleReconnect);
    super.dispose();
  }
}
