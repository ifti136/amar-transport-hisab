import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import 'cloud_controller.dart';
import 'receipt_providers.dart';
import 'supabase_sync_remote.dart';
import '../../core/sync/sync_status.dart';
import 'sync_coordinator.dart';

/// Starts first-connect and the automatic pull/push loop for the signed-in
/// owner. The app shell watches this provider so the coordinator stays alive.
final syncCoordinatorProvider =
    StateNotifierProvider<SyncCoordinator, SyncCoordinatorState>((ref) {
  final db = ref.watch(databaseProvider);

  String? ownerToken() {
    final cloud = ref.read(cloudControllerProvider);
    final client = ref.read(cloudControllerProvider.notifier).client;
    final projectUrl = cloud.config?.projectUrl;
    final userId = cloud.userId;
    if (!cloud.isSignedIn || client == null) return null;
    if (projectUrl == null || userId == null) return null;
    return '$projectUrl|$userId';
  }

  final coordinator = SyncCoordinator(
    db: db,
    remoteFactory: () {
      final cloud = ref.read(cloudControllerProvider);
      final client = ref.read(cloudControllerProvider.notifier).client;
      if (!cloud.isSignedIn || client == null) return null;
      return SupabaseSyncRemote(client);
    },
    ownerToken: ownerToken,
    uploadReceipts: () async {
      final service = ref.read(receiptSyncServiceProvider);
      if (service == null) return 0;
      return service.uploadPending();
    },
  );

  ref.listen(cloudControllerProvider, (previous, next) {
    final changedOwner = previous?.userId != next.userId ||
        previous?.config?.projectUrl != next.config?.projectUrl;
    final display = ref.read(receiptDisplayServiceProvider);
    if (next.isSignedIn && changedOwner) {
      unawaited(display.clearCache());
      unawaited(coordinator.start());
    } else if (!next.isSignedIn && previous?.isSignedIn == true) {
      coordinator.stop();
      unawaited(display.clearCache());
    }
  });

  if (ref.read(cloudControllerProvider).isSignedIn) {
    unawaited(coordinator.start());
  }

  return coordinator;
});

/// Read-only sync summary for the dashboard status action.
class SyncViewState {
  final bool available;
  final SyncPushState push;
  final SyncCoordinatorPhase phase;
  final bool busy;

  const SyncViewState({
    this.available = false,
    this.push = const SyncPushState(),
    this.phase = SyncCoordinatorPhase.idle,
    this.busy = false,
  });

  bool get isSyncing =>
      push.status == SyncPushStatus.syncing ||
      phase == SyncCoordinatorPhase.checking;
}

final syncStateProvider = Provider<SyncViewState>((ref) {
  final cloud = ref.watch(cloudControllerProvider);
  final coordinator = ref.watch(syncCoordinatorProvider);
  return SyncViewState(
    available: cloud.isConfigured && cloud.isSignedIn,
    push: coordinator.push,
    phase: coordinator.phase,
    busy: coordinator.busy || coordinator.push.status == SyncPushStatus.syncing,
  );
});
