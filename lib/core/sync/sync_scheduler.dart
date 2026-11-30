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
  final Future<void> Function(SyncRemote remote)? pull;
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
    this.pull,
    this.debounce = const Duration(milliseconds: 750),
    this.batchSize = SyncPushService.defaultBatchSize,
    this.maxBatchesPerEntity = SyncPushService.defaultMaxBatchesPerEntity,
  });

  SyncPushState get state => _state;

  void start() {
    if (_disposed) return;
    _updates ??= db.tableUpdates().listen((_) {
      // Pull and mark-clean writes happen while a run is active. Ignoring them
      // prevents a pull from re-scheduling itself forever; a concurrent user
      // edit is caught by the remaining-pending check after the push.
      if (!_running) _schedule();
    });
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
    final remote = remoteFactory();
    if (remote == null) {
      final pending = await _countPending();
      _emit(_state.copyWith(
        status: SyncPushStatus.idle,
        pendingCount: pending,
        clearError: true,
      ));
      return;
    }

    final initialPending =
        pull == null ? await SyncPendingCounter.count(db) : null;
    if (initialPending == 0) {
      _emit(SyncPushState(
        status: SyncPushStatus.synced,
        pendingCount: 0,
        lastSyncedAt: DateTime.now(),
      ));
      return;
    }

    _running = true;
    _emit(_state.copyWith(
      status: SyncPushStatus.syncing,
      pendingCount: initialPending ?? _state.pendingCount,
      clearError: true,
    ));

    try {
      if (pull != null) await pull!(remote);

      final pending = await SyncPendingCounter.count(db);
      if (pending == 0) {
        _emit(SyncPushState(
          status: SyncPushStatus.synced,
          pendingCount: 0,
          lastSyncedAt: DateTime.now(),
        ));
        return;
      }

      _emit(_state.copyWith(
        status: SyncPushStatus.syncing,
        pendingCount: pending,
      ));
      await SyncPushService(
        db: db,
        remote: remote,
        batchSize: batchSize,
        maxBatchesPerEntity: maxBatchesPerEntity,
      ).pushAll();

      final remaining = await SyncPendingCounter.count(db);
      if (remaining > 0) _reschedule = true;
      _emit(SyncPushState(
        status: remaining == 0 ? SyncPushStatus.synced : SyncPushStatus.idle,
        pendingCount: remaining,
        lastSyncedAt: DateTime.now(),
      ));
    } on SocketException catch (error) {
      _emit(_failure(
        SyncPushStatus.offline,
        await _pendingForFailure(),
        error,
      ));
    } on TimeoutException catch (error) {
      _emit(_failure(
        SyncPushStatus.offline,
        await _pendingForFailure(),
        error,
      ));
    } on HttpException catch (error) {
      _emit(_failure(
        SyncPushStatus.offline,
        await _pendingForFailure(),
        error,
      ));
    } catch (error) {
      _emit(_failure(
        SyncPushStatus.error,
        await _pendingForFailure(),
        error,
      ));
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

  Future<int> _pendingForFailure() async {
    try {
      return await SyncPendingCounter.count(db);
    } catch (_) {
      return _state.pendingCount;
    }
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
