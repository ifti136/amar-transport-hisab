import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import 'cloud_controller.dart';
import 'supabase_sync_remote.dart';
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
  );

  ref.listen(cloudControllerProvider, (previous, next) {
    final changedOwner = previous?.userId != next.userId ||
        previous?.config?.projectUrl != next.config?.projectUrl;
    if (next.isSignedIn && changedOwner) {
      unawaited(coordinator.start());
    } else if (!next.isSignedIn && previous?.isSignedIn == true) {
      coordinator.stop();
    }
  });

  if (ref.read(cloudControllerProvider).isSignedIn) {
    unawaited(coordinator.start());
  }

  return coordinator;
});
