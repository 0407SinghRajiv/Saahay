import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'authority_connectivity_service.dart';
import 'authority_offline_database.dart';
import 'authority_sync_models.dart';

class AuthoritySyncResult {
  const AuthoritySyncResult.success({this.remoteId})
      : succeeded = true,
        isTransientError = false,
        errorMessage = null;

  const AuthoritySyncResult.transientFailure(this.errorMessage)
      : succeeded = false,
        isTransientError = true,
        remoteId = null;

  const AuthoritySyncResult.permanentFailure(this.errorMessage)
      : succeeded = false,
        isTransientError = false,
        remoteId = null;

  final bool succeeded;
  final bool isTransientError;
  final String? remoteId;
  final String? errorMessage;
}

/// Priority-ordered offline command synchronization engine for Authority Portal.
///
/// Priority order:
/// 0. SOS updates & emergency alert broadcasts
/// 1. Rescue team status dispatches
/// 2. Shelter occupancy updates
class AuthoritySyncEngine extends ChangeNotifier {
  AuthoritySyncEngine({
    required AuthorityOfflineDatabase database,
    required AuthorityConnectivityService connectivity,
    DateTime Function()? clock,
    this.maxRetries = 6,
  })  : _db = database,
        _connectivity = connectivity,
        _clock = clock ?? DateTime.now {
    _connectivity.addOnReconnectListener(_handleReconnect);
  }

  final AuthorityOfflineDatabase _db;
  final AuthorityConnectivityService _connectivity;
  final DateTime Function() _clock;
  final int maxRetries;

  Future<AuthoritySyncResult> Function(AuthorityQueuedOp op)? onSyncOperation;

  String? _activeOfficerId;
  List<AuthorityQueuedOp> _operations = const [];
  bool _isSyncing = false;
  DateTime? _lastSuccessfulSyncAt;
  Timer? _retryTimer;

  List<AuthorityQueuedOp> get operations => List.unmodifiable(_operations);
  bool get isSyncing => _isSyncing;
  DateTime? get lastSuccessfulSyncAt => _lastSuccessfulSyncAt;

  int get pendingCount => _operations
      .where((op) =>
          op.status == AuthorityOpStatus.pending ||
          op.status == AuthorityOpStatus.syncing)
      .length;

  int get failedCount => _operations
      .where((op) => op.status == AuthorityOpStatus.failed)
      .length;

  Future<void> bindOfficer(String? officerId) async {
    if (officerId == null || officerId.trim().isEmpty) {
      _activeOfficerId = null;
      _operations = const [];
      _retryTimer?.cancel();
      _retryTimer = null;
      notifyListeners();
      return;
    }
    if (_activeOfficerId == officerId) return;
    _activeOfficerId = officerId;
    await reloadQueue();
  }

  Future<void> reloadQueue() async {
    final officerId = _activeOfficerId;
    if (officerId == null || officerId.isEmpty) {
      _operations = const [];
      notifyListeners();
      return;
    }
    final ops = await _db.listOperations(userId: officerId);
    final normalized = <AuthorityQueuedOp>[];
    for (final op in ops) {
      if (op.status == AuthorityOpStatus.syncing) {
        await _db.updateOperationStatus(
          requestId: op.requestId,
          status: AuthorityOpStatus.pending,
          retryCount: op.retryCount,
          nextRetryAt: op.nextRetryAt,
          lastError: op.lastError,
          remoteId: op.remoteId,
        );
        normalized.add(op.copyWith(status: AuthorityOpStatus.pending));
      } else {
        normalized.add(op);
      }
    }
    _operations = normalized;
    notifyListeners();
  }

  Future<void> enqueue(AuthorityQueuedOp op) async {
    await _db.enqueueOperation(op);
    if (_activeOfficerId == op.userId) {
      await reloadQueue();
    }
    _scheduleRetryIfNeeded();
  }

  Future<void> retryOperation(String requestId) async {
    final idx = _operations.indexWhere((o) => o.requestId == requestId);
    if (idx < 0) return;
    await _db.updateOperationStatus(
      requestId: requestId,
      status: AuthorityOpStatus.pending,
      retryCount: 0,
      nextRetryAt: null,
      lastError: null,
      remoteId: _operations[idx].remoteId,
    );
    await reloadQueue();
    await syncPendingOperations(ignoreBackoff: true);
  }

  Future<void> removeOperation(String requestId) async {
    await _db.deleteOperation(requestId);
    await reloadQueue();
  }

  Duration computeBackoff(int retryCount, {int? jitterSeed}) {
    final clamped = retryCount.clamp(0, 6);
    final baseSec = min(120, 2 * (1 << clamped));
    final jitterMs =
        jitterSeed != null ? (jitterSeed % 500) : Random().nextInt(500);
    return Duration(seconds: baseSec, milliseconds: jitterMs);
  }

  Future<void> syncPendingOperations({bool ignoreBackoff = false}) async {
    final officerId = _activeOfficerId;
    final handler = onSyncOperation;
    if (_isSyncing ||
        officerId == null ||
        officerId.isEmpty ||
        handler == null) {
      return;
    }
    if (_connectivity.isOffline) return;

    _isSyncing = true;
    notifyListeners();

    try {
      await reloadQueue();
      final now = _clock();
      final candidates = _operations.where((op) {
        if (op.status != AuthorityOpStatus.pending) return false;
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

      candidates.sort((a, b) {
        final pCmp = a.priority.compareTo(b.priority);
        if (pCmp != 0) return pCmp;
        return a.createdAt.compareTo(b.createdAt);
      });

      for (final op in candidates) {
        if (_connectivity.isOffline) break;

        await _db.updateOperationStatus(
          requestId: op.requestId,
          status: AuthorityOpStatus.syncing,
          retryCount: op.retryCount,
          nextRetryAt: op.nextRetryAt,
          lastError: null,
          remoteId: op.remoteId,
        );
        await reloadQueue();

        AuthoritySyncResult outcome;
        try {
          outcome = await handler(op);
        } catch (err) {
          outcome = AuthoritySyncResult.transientFailure(err.toString());
        }

        if (outcome.succeeded) {
          await _db.updateOperationStatus(
            requestId: op.requestId,
            status: AuthorityOpStatus.submitted,
            retryCount: op.retryCount,
            nextRetryAt: null,
            lastError: null,
            remoteId: outcome.remoteId ?? op.remoteId,
          );
          _lastSuccessfulSyncAt = _clock();
          _connectivity.reportNetworkSuccess();
        } else if (outcome.isTransientError) {
          final nextRetry = op.retryCount + 1;
          if (nextRetry > maxRetries) {
            await _db.updateOperationStatus(
              requestId: op.requestId,
              status: AuthorityOpStatus.failed,
              retryCount: nextRetry,
              nextRetryAt: null,
              lastError:
                  outcome.errorMessage ?? 'Sync timed out after retries.',
              remoteId: op.remoteId,
            );
          } else {
            await _db.updateOperationStatus(
              requestId: op.requestId,
              status: AuthorityOpStatus.pending,
              retryCount: nextRetry,
              nextRetryAt: _clock().add(computeBackoff(op.retryCount)),
              lastError: outcome.errorMessage,
              remoteId: op.remoteId,
            );
          }
          _connectivity.reportNetworkFailure();
          break;
        } else {
          await _db.updateOperationStatus(
            requestId: op.requestId,
            status: AuthorityOpStatus.failed,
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

  void _handleReconnect() {
    if (pendingCount > 0) {
      unawaited(syncPendingOperations(ignoreBackoff: true));
    }
  }

  void _scheduleRetryIfNeeded() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_connectivity.isOffline) return;

    DateTime? earliest;
    final now = _clock();
    for (final op in _operations) {
      if (op.status != AuthorityOpStatus.pending) continue;
      final t = op.nextRetryAt ?? now;
      if (earliest == null || t.isBefore(earliest)) {
        earliest = t;
      }
    }
    if (earliest == null) return;

    final wait = earliest.difference(now);
    final safeWait = wait.isNegative ? const Duration(seconds: 2) : wait;
    final capped = safeWait > const Duration(minutes: 2)
        ? const Duration(minutes: 2)
        : safeWait;

    _retryTimer = Timer(capped, () {
      unawaited(syncPendingOperations());
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _connectivity.removeOnReconnectListener(_handleReconnect);
    super.dispose();
  }
}
