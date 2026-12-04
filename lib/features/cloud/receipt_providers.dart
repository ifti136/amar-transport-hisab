import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/services/receipt_display_service.dart';
import '../../core/services/receipt_sync_service.dart';
import '../../core/sync/receipt_remote.dart';
import 'cloud_controller.dart';
import 'supabase_receipt_remote.dart';

/// Null while signed out, so normal offline use never creates a Storage client.
final receiptSyncServiceProvider = Provider<ReceiptSyncService?>((ref) {
  final cloud = ref.watch(cloudControllerProvider);
  final client = ref.read(cloudControllerProvider.notifier).client;
  if (!cloud.isSignedIn || client == null) return null;
  return ReceiptSyncService(
    db: ref.watch(databaseProvider),
    remote: SupabaseReceiptRemote(client),
  );
});

/// Resolves local receipts immediately and downloads remote receipts on demand.
/// The factory is evaluated per request, so sign-out takes effect immediately.
final receiptDisplayServiceProvider =
    Provider<ReceiptDisplayService>((ref) {
  ReceiptRemote? remote() {
    final cloud = ref.read(cloudControllerProvider);
    final client = ref.read(cloudControllerProvider.notifier).client;
    if (!cloud.isSignedIn || client == null) return null;
    return SupabaseReceiptRemote(client);
  }

  return ReceiptDisplayService(remoteFactory: remote);
});
