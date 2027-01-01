import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/sync/sync_first_connect.dart';
import '../../core/sync/sync_meta_store.dart';
import '../../core/sync/sync_pull_service.dart';
import '../../core/sync/sync_push_service.dart';
import '../../core/sync/sync_remote.dart';
import '../../core/sync/sync_scheduler.dart';
import '../../core/sync/sync_status.dart';

enum SyncCoordinatorPhase {
  idle,
  checking,
  needsConfirmation,
  ready,
  error,
}

class SyncCoordinatorState {
  final SyncCoordinatorPhase phase;
  final SyncPushState push;
  final bool busy;
  final Object? error;

  /// True when the confirmation follows a backup restore.
  final bool afterRestore;

  const SyncCoordinatorState({
    this.phase = SyncCoordinatorPhase.idle,
    this.push = const SyncPushState(),
    this.busy = false,
    this.error,
    this.afterRestore = false,
  });

  bool get isReady => phase == SyncCoordinatorPhase.ready;
  bool get needsCloudReplace => phase == SyncCoordinatorPhase.needsConfirmation;

  SyncCoordinatorState copyWith({
    SyncCoordinatorPhase? phase,
    SyncPushState? push,
    bool? busy,
    Object? error,
    bool clearError = false,
    bool? afterRestore,
  }) {
    return SyncCoordinatorState(
      phase: phase ?? this.phase,
      push: push ?? this.push,
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
      afterRestore: afterRestore ?? this.afterRestore,
    );
  }
}

/// Owns first-connect and the automatic pull/push loop.
///
/// It is a [StateNotifier] so the app shell can watch it and the first-connect
/// gate can show one confirmation dialog when both sides already have books.
class SyncCoordinator extends StateNotifier<SyncCoordinatorState> {
  final AppDatabase db;
  final SyncRemote? Function() remoteFactory;
  final String? Function() ownerToken;
  final Future<int> Function()? uploadReceipts;

  SyncScheduler? _scheduler;
  SyncFirstConnectService? _firstConnect;
  String? _activeOwner;
  DateTime? _lastPersistedSync;
  bool _starting = false;
  bool _disposed = false;

  SyncCoordinator({
    required this.db,
    required this.remoteFactory,
    required this.ownerToken,
    this.uploadReceipts,
  }) : super(const SyncCoordinatorState());

  /// Checks first-connect once, then starts the automatic refresh loop.
  Future<void> start() async {
    if (_disposed || _starting) return;

    final owner = ownerToken();
    final remote = remoteFactory();
    if (owner == null || remote == null) {
      _stopScheduler();
      _set(const SyncCoordinatorState());
      return;
    }

    if (state.isReady && _activeOwner == owner) {
      await _scheduler?.onResume();
      return;
    }

    _starting = true;
    _stopScheduler();
    _set(state.copyWith(
      phase: SyncCoordinatorPhase.checking,
      busy: true,
      clearError: true,
    ));

    try {
      final meta = SyncMetaStore(db);
      final pull = SyncPullService(db: db, remote: remote, meta: meta);
      final push = SyncPushService(db: db, remote: remote);
      final first = SyncFirstConnectService(
        db: db,
        remote: remote,
        meta: meta,
        pull: pull,
        push: push,
        ownerToken: owner,
      );

      final decision = await first.ensureReady();
      _firstConnect = first;
      _activeOwner = owner;

      if (decision == FirstConnectStatus.needsConfirmation) {
        final restored = await meta.read(SyncMetaStore.restoredKey) != null;
        _set(state.copyWith(
          afterRestore: restored,
          phase: SyncCoordinatorPhase.needsConfirmation,
          busy: false,
          clearError: true,
        ));
        return;
      }

      await _activateScheduler();
      _set(state.copyWith(
        phase: SyncCoordinatorPhase.ready,
        busy: false,
        clearError: true,
      ));
    } catch (error) {
      _set(state.copyWith(
        phase: SyncCoordinatorPhase.error,
        busy: false,
        error: error,
      ));
    } finally {
      _starting = false;
    }
  }

  /// Owner confirmed: replace this device's books with the cloud copy.
  Future<void> confirmCloudReplace() async {
    final first = _firstConnect;
    if (_disposed || first == null) return;

    _set(state.copyWith(
      phase: SyncCoordinatorPhase.checking,
      busy: true,
      clearError: true,
    ));

    try {
      await first.confirmCloudReplace();
      await _activateScheduler();
      _set(state.copyWith(
        phase: SyncCoordinatorPhase.ready,
        busy: false,
        clearError: true,
      ));
    } catch (error) {
      _set(state.copyWith(
        phase: SyncCoordinatorPhase.error,
        busy: false,
        error: error,
      ));
    }
  }

  /// Owner chose to upload the restored books instead.
  Future<void> confirmKeepLocal() async {
    final first = _firstConnect;
    if (_disposed || first == null) return;

    _set(state.copyWith(
      phase: SyncCoordinatorPhase.checking,
      busy: true,
      clearError: true,
    ));

    try {
      await first.confirmKeepLocal();
      await _activateScheduler();
      _set(state.copyWith(
        phase: SyncCoordinatorPhase.ready,
        busy: false,
        clearError: true,
      ));
    } catch (error) {
      _set(state.copyWith(
        phase: SyncCoordinatorPhase.error,
        busy: false,
        error: error,
      ));
    }
  }

  Future<void> onResume() async {
    if (_disposed) return;
    if (state.isReady) {
      await _scheduler?.onResume();
      return;
    }
    await start();
  }

  /// User-initiated sync: pushes the latest local data and never waits for
  /// receipt uploads, so the button resolves quickly on a slow connection.
  Future<void> syncNow() async {
    if (_disposed) return;
    if (!state.isReady) {
      await start();
      if (_disposed || !state.isReady) return;
    }
    await _scheduler?.syncNow(runAfterRun: false);
  }

  /// Forgets the last successful sync after a backup/cloud restore so stale
  /// timestamps cannot be shown for the new local database.
  Future<void> resetAfterRestore() async {
    try {
      final meta = SyncMetaStore(db);
      await meta.clearLastSyncedAt();
      await meta.write(SyncMetaStore.restoredKey, '1');
    } catch (_) {
      // The restored database may still be settling; the in-memory reset below
      // is what the UI needs immediately.
    }
    _lastPersistedSync = null;
    _stopScheduler();
    _firstConnect = null;
    _activeOwner = null;
    _set(const SyncCoordinatorState());
    if (ownerToken() != null && remoteFactory() != null) {
      await start();
    }
  }

  /// Called on sign-out or when the cloud configuration is removed.
  void stop() {
    _stopScheduler();
    _firstConnect = null;
    _activeOwner = null;
    _set(const SyncCoordinatorState());
  }

  Future<void> _activateScheduler() async {
    final meta = SyncMetaStore(db);
    final lastSyncedAt = await meta.readLastSyncedAt();
    final upload = uploadReceipts;
    _scheduler ??= SyncScheduler(
      db: db,
      remoteFactory: remoteFactory,
      pull: (remote) => SyncPullService(
        db: db,
        remote: remote,
        meta: SyncMetaStore(db),
      ).pullAll(),
      afterRun: upload == null ? null : (_) => upload(),
      initialLastSyncedAt: lastSyncedAt,
      onState: _onPushState,
    );
    _scheduler!.start();
    _set(state.copyWith(push: _scheduler!.state));
  }

  void _onPushState(SyncPushState push) {
    if (_disposed) return;
    _set(state.copyWith(push: push));
    final syncedAt = push.lastSyncedAt;
    if (push.status != SyncPushStatus.synced ||
        push.pendingCount != 0 ||
        syncedAt == null ||
        syncedAt == _lastPersistedSync) {
      return;
    }
    _lastPersistedSync = syncedAt;
    unawaited(_persistLastSyncedAt(syncedAt));
  }

  Future<void> _persistLastSyncedAt(DateTime timestamp) async {
    try {
      await SyncMetaStore(db).writeLastSyncedAt(timestamp);
    } catch (_) {
      // Bookkeeping is best-effort; the next successful sync retries it.
    }
  }

  void _stopScheduler() {
    _scheduler?.dispose();
    _scheduler = null;
  }

  void _set(SyncCoordinatorState next) {
    if (!_disposed) state = next;
  }

  @override
  void dispose() {
    _disposed = true;
    _stopScheduler();
    super.dispose();
  }
}
