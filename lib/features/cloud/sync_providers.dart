import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/sync/sync_scheduler.dart';
import '../../core/sync/sync_status.dart';
import 'cloud_controller.dart';
import 'supabase_sync_remote.dart';

class SyncStatusNotifier extends StateNotifier<SyncPushState> {
  SyncStatusNotifier() : super(const SyncPushState());

  void update(SyncPushState state) {
    if (mounted) this.state = state;
  }
}

final syncStatusProvider =
    StateNotifierProvider<SyncStatusNotifier, SyncPushState>((ref) {
  return SyncStatusNotifier();
});

/// Starts the write/resume scheduler for the signed-in owner.
///
/// 1.5.0+27 builds and tests this scheduler but deliberately does not watch it
/// from the app shell yet. Automatic push must wait for the 1.5.1+28
/// first-connect decision; otherwise existing local books could be uploaded
/// into a cloud that already has another device's data before the warning and
/// replacement flow runs.
final syncSchedulerProvider = Provider<SyncScheduler>((ref) {
  final db = ref.watch(databaseProvider);
  final scheduler = SyncScheduler(
    db: db,
    remoteFactory: () {
      final cloud = ref.read(cloudControllerProvider);
      final client = ref.read(cloudControllerProvider.notifier).client;
      if (!cloud.isSignedIn || client == null) return null;
      return SupabaseSyncRemote(client);
    },
    onState: (state) {
      ref.read(syncStatusProvider.notifier).update(state);
    },
  );

  ref.listen(cloudControllerProvider, (previous, next) {
    if (next.isSignedIn && previous?.userId != next.userId) {
      unawaited(scheduler.syncNow());
    }
  });

  scheduler.start();
  ref.onDispose(scheduler.dispose);
  return scheduler;
});
