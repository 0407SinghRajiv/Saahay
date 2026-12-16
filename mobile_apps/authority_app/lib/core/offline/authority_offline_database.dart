import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'authority_sync_models.dart';

class AuthorityCacheRecord {
  const AuthorityCacheRecord({
    required this.payloadJson,
    required this.syncedAt,
    required this.expiresAt,
  });

  final String payloadJson;
  final DateTime syncedAt;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => now.isAfter(expiresAt);
}

abstract class AuthorityStorageBackend {
  Future<void> putCache({
    required String cacheKey,
    required String userScope,
    required String category,
    required String payloadJson,
    required int syncedAtMs,
    required int expiresAtMs,
  });

  Future<Map<String, dynamic>?> getCache({
    required String cacheKey,
    required String userScope,
  });

  Future<void> deleteCacheByKey(String cacheKey);
  Future<void> pruneExpired(int nowMs);

  Future<void> enqueueOp(Map<String, dynamic> row);
  Future<void> updateOpStatus({
    required String requestId,
    required String status,
    required int retryCount,
    required int nextRetryAtMs,
    required String? lastError,
    required String? remoteId,
    required int updatedAtMs,
  });
  Future<List<Map<String, dynamic>>> listOps({
    required String userId,
    String? opType,
  });
  Future<void> deleteOp(String requestId);
  Future<void> clearUserData(String userId);
}

class HybridAuthorityStorageBackend implements AuthorityStorageBackend {
  HybridAuthorityStorageBackend({
    MethodChannel? channel,
    FallbackAuthorityStorageBackend? fallback,
  })  : _channel = channel ?? const MethodChannel(_channelName),
        _fallback = fallback ?? FallbackAuthorityStorageBackend();

  static const String _channelName = 'com.sahaay.authority/offline_db';

  final MethodChannel _channel;
  final FallbackAuthorityStorageBackend _fallback;
  bool _channelAvailable = !kIsWeb && Platform.isAndroid;

  Future<T> _callOrFallback<T>(
    Future<T> Function() channelCall,
    Future<T> Function() fallbackCall,
  ) async {
    if (!_channelAvailable) return fallbackCall();
    try {
      return await channelCall();
    } on MissingPluginException {
      _channelAvailable = false;
      return fallbackCall();
    } on PlatformException {
      return fallbackCall();
    }
  }

  @override
  Future<void> putCache({
    required String cacheKey,
    required String userScope,
    required String category,
    required String payloadJson,
    required int syncedAtMs,
    required int expiresAtMs,
  }) {
    return _callOrFallback(
      () => _channel.invokeMethod<void>('putCache', {
        'cacheKey': cacheKey,
        'userScope': userScope,
        'category': category,
        'payloadJson': payloadJson,
        'syncedAtMs': syncedAtMs,
        'expiresAtMs': expiresAtMs,
      }),
      () => _fallback.putCache(
        cacheKey: cacheKey,
        userScope: userScope,
        category: category,
        payloadJson: payloadJson,
        syncedAtMs: syncedAtMs,
        expiresAtMs: expiresAtMs,
      ),
    );
  }

  @override
  Future<Map<String, dynamic>?> getCache({
    required String cacheKey,
    required String userScope,
  }) {
    return _callOrFallback(
      () => _channel.invokeMapMethod<String, dynamic>('getCache', {
        'cacheKey': cacheKey,
        'userScope': userScope,
      }),
      () => _fallback.getCache(cacheKey: cacheKey, userScope: userScope),
    );
  }

  @override
  Future<void> deleteCacheByKey(String cacheKey) {
    return _callOrFallback(
      () => _channel.invokeMethod<void>('deleteCacheByKey', {
        'cacheKey': cacheKey,
      }),
      () => _fallback.deleteCacheByKey(cacheKey),
    );
  }

  @override
  Future<void> pruneExpired(int nowMs) {
    return _callOrFallback(
      () => _channel.invokeMethod<void>('pruneExpired', {'nowMs': nowMs}),
      () => _fallback.pruneExpired(nowMs),
    );
  }

  @override
  Future<void> enqueueOp(Map<String, dynamic> row) {
    return _callOrFallback(
      () => _channel.invokeMethod<void>('enqueueOp', row),
      () => _fallback.enqueueOp(row),
    );
  }

  @override
  Future<void> updateOpStatus({
    required String requestId,
    required String status,
    required int retryCount,
    required int nextRetryAtMs,
    required String? lastError,
    required String? remoteId,
    required int updatedAtMs,
  }) {
    return _callOrFallback(
      () => _channel.invokeMethod<void>('updateOpStatus', {
        'requestId': requestId,
        'status': status,
        'retryCount': retryCount,
        'nextRetryAtMs': nextRetryAtMs,
        'lastError': lastError,
        'remoteId': remoteId,
        'updatedAtMs': updatedAtMs,
      }),
      () => _fallback.updateOpStatus(
        requestId: requestId,
        status: status,
        retryCount: retryCount,
        nextRetryAtMs: nextRetryAtMs,
        lastError: lastError,
        remoteId: remoteId,
        updatedAtMs: updatedAtMs,
      ),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> listOps({
    required String userId,
    String? opType,
  }) {
    return _callOrFallback(
      () async {
        final raw = await _channel.invokeListMethod<dynamic>('listOps', {
          'userId': userId,
          'opType': opType,
        });
        if (raw == null) return const [];
        return raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      },
      () => _fallback.listOps(userId: userId, opType: opType),
    );
  }

  @override
  Future<void> deleteOp(String requestId) {
    return _callOrFallback(
      () => _channel.invokeMethod<void>('deleteOp', {'requestId': requestId}),
      () => _fallback.deleteOp(requestId),
    );
  }

  @override
  Future<void> clearUserData(String userId) {
    return _callOrFallback(
      () => _channel.invokeMethod<void>('clearUserData', {'userId': userId}),
      () => _fallback.clearUserData(userId),
    );
  }
}

class FallbackAuthorityStorageBackend implements AuthorityStorageBackend {
  static const String _cachePrefsPrefix = 'sahaay_auth_sqlite_cache_v1_';
  static const String _queuePrefsKey = 'sahaay_auth_sqlite_queue_v1';

  final Map<String, Map<String, dynamic>> _cacheMem = {};
  final Map<String, Map<String, dynamic>> _queueMem = {};
  bool _hydratedQueue = false;

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<void> _ensureQueueHydrated() async {
    if (_hydratedQueue) return;
    _hydratedQueue = true;
    final prefs = await _prefs();
    final raw = prefs?.getString(_queuePrefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        for (final entry in decoded.entries) {
          if (entry.value is Map) {
            _queueMem[entry.key] = Map<String, dynamic>.from(entry.value as Map);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _persistQueue() async {
    final prefs = await _prefs();
    if (prefs == null) return;
    await prefs.setString(_queuePrefsKey, jsonEncode(_queueMem));
  }

  @override
  Future<void> putCache({
    required String cacheKey,
    required String userScope,
    required String category,
    required String payloadJson,
    required int syncedAtMs,
    required int expiresAtMs,
  }) async {
    final row = <String, dynamic>{
      'cacheKey': cacheKey,
      'userScope': userScope,
      'category': category,
      'payloadJson': payloadJson,
      'syncedAtMs': syncedAtMs,
      'expiresAtMs': expiresAtMs,
    };
    _cacheMem['$userScope::$cacheKey'] = row;
    final prefs = await _prefs();
    await prefs?.setString(
      '$_cachePrefsPrefix${userScope}_$cacheKey',
      jsonEncode(row),
    );
  }

  @override
  Future<Map<String, dynamic>?> getCache({
    required String cacheKey,
    required String userScope,
  }) async {
    final mem = _cacheMem['$userScope::$cacheKey'];
    if (mem != null) return Map<String, dynamic>.from(mem);

    final prefs = await _prefs();
    final raw = prefs?.getString('$_cachePrefsPrefix${userScope}_$cacheKey');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cacheMem['$userScope::$cacheKey'] = decoded;
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<void> deleteCacheByKey(String cacheKey) async {
    _cacheMem.removeWhere((k, _) => k.endsWith('::$cacheKey'));
    final prefs = await _prefs();
    if (prefs == null) return;
    for (final k in prefs.getKeys().toList()) {
      if (k.startsWith(_cachePrefsPrefix) && k.endsWith('_$cacheKey')) {
        await prefs.remove(k);
      }
    }
  }

  @override
  Future<void> pruneExpired(int nowMs) async {
    _cacheMem.removeWhere((_, v) {
      final exp = (v['expiresAtMs'] as num?)?.toInt() ?? 0;
      return exp > 0 && exp < nowMs;
    });
    final prefs = await _prefs();
    if (prefs == null) return;
    for (final k in prefs.getKeys().toList()) {
      if (!k.startsWith(_cachePrefsPrefix)) continue;
      final raw = prefs.getString(k);
      if (raw == null) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final exp = (decoded['expiresAtMs'] as num?)?.toInt() ?? 0;
          if (exp > 0 && exp < nowMs) {
            await prefs.remove(k);
          }
        }
      } catch (_) {}
    }
  }

  @override
  Future<void> enqueueOp(Map<String, dynamic> row) async {
    await _ensureQueueHydrated();
    final id = (row['requestId'] ?? '').toString();
    if (id.isEmpty) return;
    _queueMem[id] = Map<String, dynamic>.from(row);
    await _persistQueue();
  }

  @override
  Future<void> updateOpStatus({
    required String requestId,
    required String status,
    required int retryCount,
    required int nextRetryAtMs,
    required String? lastError,
    required String? remoteId,
    required int updatedAtMs,
  }) async {
    await _ensureQueueHydrated();
    final existing = _queueMem[requestId];
    if (existing == null) return;
    existing['status'] = status;
    existing['retryCount'] = retryCount;
    existing['nextRetryAtMs'] = nextRetryAtMs;
    existing['lastError'] = lastError;
    existing['remoteId'] = remoteId;
    existing['updatedAtMs'] = updatedAtMs;
    await _persistQueue();
  }

  @override
  Future<List<Map<String, dynamic>>> listOps({
    required String userId,
    String? opType,
  }) async {
    await _ensureQueueHydrated();
    final filtered = _queueMem.values.where((row) {
      if ((row['userId'] ?? '').toString() != userId) return false;
      if (opType != null &&
          opType.isNotEmpty &&
          (row['opType'] ?? '').toString() != opType) {
        return false;
      }
      return true;
    }).toList();
    filtered.sort((a, b) {
      final pCmp = ((a['priority'] as num?)?.toInt() ?? 1)
          .compareTo((b['priority'] as num?)?.toInt() ?? 1);
      if (pCmp != 0) return pCmp;
      return ((a['createdAtMs'] as num?)?.toInt() ?? 0)
          .compareTo((b['createdAtMs'] as num?)?.toInt() ?? 0);
    });
    return filtered.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  @override
  Future<void> deleteOp(String requestId) async {
    await _ensureQueueHydrated();
    _queueMem.remove(requestId);
    await _persistQueue();
  }

  @override
  Future<void> clearUserData(String userId) async {
    _cacheMem.removeWhere((_, v) => v['userScope'] == userId);
    final prefs = await _prefs();
    if (prefs != null) {
      final prefix = '$_cachePrefsPrefix${userId}_';
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith(prefix)) {
          await prefs.remove(k);
        }
      }
    }
    await _ensureQueueHydrated();
    _queueMem.removeWhere((_, row) => (row['userId'] ?? '').toString() == userId);
    await _persistQueue();
  }
}

/// Authority-scoped SQLite offline storage for command dashboard state and
/// pending action queue.
class AuthorityOfflineDatabase {
  AuthorityOfflineDatabase({
    AuthorityStorageBackend? backend,
    DateTime Function()? clock,
  })  : _backend = backend ?? HybridAuthorityStorageBackend(),
        _clock = clock ?? DateTime.now;

  static const String authoritySharedScope = 'authority_shared';

  final AuthorityStorageBackend _backend;
  final DateTime Function() _clock;

  static String generateRequestId([String prefix = 'auth']) {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final uuid = '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
    return prefix.isEmpty ? uuid : '$prefix-$uuid';
  }

  Future<void> putCache({
    required String key,
    required String category,
    required String payloadJson,
    String userScope = authoritySharedScope,
    Duration ttl = const Duration(hours: 24),
  }) async {
    final now = _clock();
    await _backend.putCache(
      cacheKey: key,
      userScope: userScope,
      category: category,
      payloadJson: payloadJson,
      syncedAtMs: now.millisecondsSinceEpoch,
      expiresAtMs: now.add(ttl).millisecondsSinceEpoch,
    );
  }

  Future<AuthorityCacheRecord?> getCache({
    required String key,
    String userScope = authoritySharedScope,
    bool allowExpired = true,
  }) async {
    final raw = await _backend.getCache(cacheKey: key, userScope: userScope);
    if (raw == null) return null;
    final payloadJson = (raw['payloadJson'] ?? '').toString();
    if (payloadJson.isEmpty) return null;
    final record = AuthorityCacheRecord(
      payloadJson: payloadJson,
      syncedAt: DateTime.fromMillisecondsSinceEpoch(
        (raw['syncedAtMs'] as num?)?.toInt() ?? 0,
      ),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (raw['expiresAtMs'] as num?)?.toInt() ?? 0,
      ),
    );
    if (!allowExpired && record.isExpiredAt(_clock())) {
      await _backend.deleteCacheByKey(key);
      return null;
    }
    return record;
  }

  Future<void> pruneExpired() =>
      _backend.pruneExpired(_clock().millisecondsSinceEpoch);

  Future<void> enqueueOperation(AuthorityQueuedOp op) =>
      _backend.enqueueOp(op.toMap());

  Future<void> updateOperationStatus({
    required String requestId,
    required AuthorityOpStatus status,
    required int retryCount,
    DateTime? nextRetryAt,
    String? lastError,
    String? remoteId,
  }) {
    return _backend.updateOpStatus(
      requestId: requestId,
      status: status.dbValue,
      retryCount: retryCount,
      nextRetryAtMs: nextRetryAt?.millisecondsSinceEpoch ?? 0,
      lastError: lastError,
      remoteId: remoteId,
      updatedAtMs: _clock().millisecondsSinceEpoch,
    );
  }

  Future<List<AuthorityQueuedOp>> listOperations({
    required String userId,
    AuthorityQueuedOpType? type,
  }) async {
    if (userId.trim().isEmpty) return const [];
    final rows = await _backend.listOps(
      userId: userId,
      opType: type?.dbValue,
    );
    return rows.map(AuthorityQueuedOp.fromMap).toList();
  }

  Future<void> deleteOperation(String requestId) =>
      _backend.deleteOp(requestId);

  Future<void> clearOfficerScope(String userId) async {
    if (userId.trim().isEmpty) return;
    await _backend.clearUserData(userId);
    await _backend.clearUserData(authoritySharedScope);
  }
}
