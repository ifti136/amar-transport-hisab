import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show TableUpdate;

import '../db/database.dart';
import 'sync_push_service.dart';
import 'sync_remote.dart';
import 'sync_status.dart';

/// Debounces local writes into one push, and pushes again on app resume.
///
/// The scheduler is intentionally unaware of Supabase. [remoteFactory] returns
/// null when cloud sync is not configured or the user is signed out, so normal
/// offline use never creates a network client.
class SyncScheduler {
  final AppDatabase db;
  final SyncRemote? Function() remoteFactory;
  final void Function(SyncPushState state) onState;
  final Duration debounce;
  final int batchSize;
  final int maxBatchesPerEntity;

  StreamSubscription<Set<TableUpdate>>? _updates;
  Timer? _timer;
  bool _running = false;
  bool _reschedule = false;
  bool _disposed = false;
  SyncPushState _state = const SyncPushState();

  SyncScheduler({
    required this.db,
    required this.remoteFactory,
    required this.onState,
    this.debounce = const Duration(milliseconds: 750),
    this.batchSize = SyncPushService.defaultBatchSize,
    this.maxBatchesPerEntity = SyncPushService.defaultMaxBatchesPerEntity,
  });

  SyncPushState get state => _state;

  void start() {
    if (_disposed) return;
    _updates ??= db.tableUpdates().listen((_) => _schedule());
    _schedule();
  }

  Future<void> onResume() => syncNow();

  /// Runs one push immediately. Concurrent calls are coalesced.
  Future<void> syncNow() async {
    if (_disposed) return;
    if (_running) {
      _reschedule = true;
      return;
    }

    _timer?.cancel();
    final pending = await _countPending();
    final remote = remoteFactory();
    if (remote == null) {
      _emit(_state.copyWith(
        status: SyncPushStatus.idle,
        pendingCount: pending,
        clearError: true,
      ));
      return;
    }
    if (pending == 0) {
      _emit(_state.copyWith(
        status: SyncPushStatus.synced,
        pendingCount: 0,
        clearError: true,
      ));
      return;
    }

    _running = true;
    _emit(_state.copyWith(
      status: SyncPushStatus.syncing,
      pendingCount: pending,
      clearError: true,
    ));

    try {
      await SyncPushService(
        db: db,
        remote: remote,
        batchSize: batchSize,
        maxBatchesPerEntity: maxBatchesPerEntity,
      ).pushAll();

      final remaining = await _countPending();
      _emit(SyncPushState(
        status: remaining == 0 ? SyncPushStatus.synced : SyncPushStatus.idle,
        pendingCount: remaining,
        lastSyncedAt: DateTime.now(),
      ));
    } on SocketException catch (error) {
      _emit(_failure(SyncPushStatus.offline, pending, error));
    } on TimeoutException catch (error) {
      _emit(_failure(SyncPushStatus.offline, pending, error));
    } on HttpException catch (error) {
      _emit(_failure(SyncPushStatus.offline, pending, error));
    } catch (error) {
      _emit(_failure(SyncPushStatus.error, pending, error));
    } finally {
      _running = false;
      if (_reschedule) {
        _reschedule = false;
        _schedule();
      }
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _updates?.cancel();
    _updates = null;
  }

  void _schedule() {
    if (_disposed) return;
    if (_running) {
      _reschedule = true;
      return;
    }
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(syncNow()));
  }

  Future<int> _countPending() async {
    try {
      return await SyncPendingCounter.count(db);
    } catch (error) {
      _emit(_failure(SyncPushStatus.error, _state.pendingCount, error));
      return _state.pendingCount;
    }
  }

  SyncPushState _failure(
    SyncPushStatus status,
    int pending,
    Object error,
  ) {
    return SyncPushState(
      status: status,
      pendingCount: pending,
      lastSyncedAt: _state.lastSyncedAt,
      error: error,
    );
  }

  void _emit(SyncPushState state) {
    if (_disposed) return;
    _state = state;
    onState(state);
  }
}
