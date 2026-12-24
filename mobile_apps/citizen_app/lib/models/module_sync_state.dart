/// Independent synchronization status for an individual citizen-app module.
enum ModuleSyncStatus {
  /// First fetch is in progress and no cached/previous data exists yet.
  initialLoading,

  /// Latest response succeeded and data is fresh.
  fresh,

  /// Showing previously retrieved local/cached data.
  cached,

  /// Background refresh is running while existing data remains visible.
  refreshing,

  /// Request completed cleanly but no reliable data/observations exist.
  unavailable,

  /// Request failed and no usable cached data exists for this module.
  failed,
}

/// Immutable status snapshot for a single independently managed data module
/// (weather, river discharge, flood risk, river history, alerts, or emergency info).
class ModuleSyncState {
  const ModuleSyncState({
    required this.status,
    this.lastUpdatedAt,
    this.errorMessage,
    this.hasData = false,
    this.retryCount = 0,
    this.nextRetryAt,
  });

  const ModuleSyncState.initial()
      : status = ModuleSyncStatus.initialLoading,
        lastUpdatedAt = null,
        errorMessage = null,
        hasData = false,
        retryCount = 0,
        nextRetryAt = null;

  final ModuleSyncStatus status;
  final DateTime? lastUpdatedAt;
  final String? errorMessage;
  final bool hasData;
  final int retryCount;
  final DateTime? nextRetryAt;

  bool get isInitialLoading => status == ModuleSyncStatus.initialLoading;
  bool get isFresh => status == ModuleSyncStatus.fresh;
  bool get isCached => status == ModuleSyncStatus.cached;
  bool get isRefreshing => status == ModuleSyncStatus.refreshing;
  bool get isUnavailable => status == ModuleSyncStatus.unavailable;
  bool get isFailed => status == ModuleSyncStatus.failed;
  bool get hasUsableData => hasData;

  ModuleSyncState copyWith({
    ModuleSyncStatus? status,
    DateTime? lastUpdatedAt,
    bool clearLastUpdatedAt = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    bool? hasData,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
  }) {
    return ModuleSyncState(
      status: status ?? this.status,
      lastUpdatedAt:
          clearLastUpdatedAt ? null : (lastUpdatedAt ?? this.lastUpdatedAt),
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      hasData: hasData ?? this.hasData,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
    );
  }
}
