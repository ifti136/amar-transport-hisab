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
  final Future<int> Function(SyncRemote remote)? afterRun;
  final Duration debounce;
  final int batchSize;
  final int maxBatchesPerEntity;

  StreamSubscription<Set<TableUpdate>>? _updates;
  Timer? _timer;
  bool _running = false;
  bool _afterRunning = false;
  bool _afterRunFollowUp = false;
  bool _reschedule = false;
  bool _disposed = false;
  SyncPushState _state;

  SyncScheduler({
    required this.db,
    required this.remoteFactory,
    required this.onState,
    this.pull,
    this.afterRun,
    this.debounce = const Duration(milliseconds: 750),
    this.batchSize = SyncPushService.defaultBatchSize,
    this.maxBatchesPerEntity = SyncPushService.defaultMaxBatchesPerEntity,
    DateTime? initialLastSyncedAt,
  }) : _state = SyncPushState(lastSyncedAt: initialLastSyncedAt);

  SyncPushState get state => _state;

  void start() {
    if (_disposed) return;
    _updates ??= db.tableUpdates().listen((updates) {
      // Sync bookkeeping (cursors, last-sync time) is not user data. Reacting
      // to it would make every push schedule another push forever.
      if (_isSyncMetaOnly(updates)) return;
      // Pull and mark-clean writes happen while a run is active. Ignoring them
      // prevents a pull from re-scheduling itself forever; a concurrent user
      // edit is caught by the remaining-pending check after the push.
      if (!_running) _schedule();
    });
    _schedule();
  }

  Future<void> onResume() => syncNow();

  /// Runs one push immediately. Concurrent calls are coalesced.
  ///
  /// [runAfterRun] is false for user-initiated syncs so the result reflects
  /// the data upload and never waits for receipt uploads.
  Future<void> syncNow({bool runAfterRun = true}) async {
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
      if (runAfterRun) await _runAfterRun(remote);
      if (_reschedule) {
        _reschedule = false;
        _schedule();
      }
      return;
    }

    _running = true;
    var succeeded = false;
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
        succeeded = true;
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
        lastSyncedAt: remaining == 0 ? DateTime.now() : _state.lastSyncedAt,
      ));
      succeeded = true;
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
      if (succeeded && runAfterRun) await _runAfterRun(remote);
      if (_reschedule) {
        _reschedule = false;
        _schedule();
      }
    }
  }

  Future<void> _runAfterRun(SyncRemote remote) async {
    final callback = afterRun;
    if (callback == null || _disposed) return;
    if (_afterRunning) {
      // A row saved during a slow upload still needs a follow-up run, but the
      // callback itself must never overlap another invocation. Do not request
      // the run here: the caller would schedule a timer that keeps starting
      // full pull/push cycles on every debounce while the upload is blocked.
      // Consume this when the in-flight callback finishes instead.
      _afterRunFollowUp = true;
      return;
    }
    _afterRunning = true;
    try {
      final uploaded = await callback(remote);
      if (uploaded > 0) _reschedule = true;
    } catch (_) {
      // Receipt cleanup is best-effort; the next scheduled run retries it.
    } finally {
      _afterRunning = false;
      if (_afterRunFollowUp) {
        _afterRunFollowUp = false;
        _reschedule = true;
      }
    }
  }

  bool _isSyncMetaOnly(Set<TableUpdate> updates) {
    if (updates.isEmpty) return false;
    final metaTable = db.syncMeta.actualTableName;
    return updates.every((update) => update.table == metaTable);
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
