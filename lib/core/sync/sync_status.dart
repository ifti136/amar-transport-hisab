/// High-level push state. The status banner UI is added in 1.5.1+30.
enum SyncPushStatus {
  idle,
  syncing,
  synced,
  offline,
  error,
}

class SyncPushState {
  final SyncPushStatus status;
  final int pendingCount;
  final DateTime? lastSyncedAt;
  final Object? error;

  const SyncPushState({
    this.status = SyncPushStatus.idle,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.error,
  });

  SyncPushState copyWith({
    SyncPushStatus? status,
    int? pendingCount,
    DateTime? lastSyncedAt,
    Object? error,
    bool clearError = false,
    bool clearLastSyncedAt = false,
  }) {
    return SyncPushState(
      status: status ?? this.status,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt:
          clearLastSyncedAt ? null : (lastSyncedAt ?? this.lastSyncedAt),
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  String toString() => 'SyncPushState(status: $status, pending: $pendingCount, '
      'lastSyncedAt: $lastSyncedAt, error: $error)';
}
