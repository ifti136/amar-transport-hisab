import 'package:drift/drift.dart';

import '../db/database.dart';
import 'sync_remote.dart';

/// Local-only sync bookkeeping: the owner/project token, the first-connect
/// flag, and one pull cursor per entity.
class SyncMetaStore {
  static const String ownerKey = 'sync_owner';
  static const String initialCompleteKey = 'sync_initial_complete';
  static const String pendingLocalPushKey = 'sync_pending_local_push';
  static const String lastSyncedAtKey = 'sync_last_synced_at';

  final AppDatabase db;

  const SyncMetaStore(this.db);

  /// Set after a backup restore so the next connect can offer to upload the
  /// restored books instead of only replacing them with the cloud copy.
  static const String restoredKey = 'sync_restored';

  // v2: cursors now hold server receive times. The new name makes every device
  // do one full pull, which also recovers rows the old cursors skipped.
  static String cursorKey(SyncEntity entity) =>
      'pull_cursor_v2:${entity.table}';

  Future<String?> read(String key) async {
    final row = await (db.select(db.syncMeta)..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> write(String key, String value) async {
    await db.into(db.syncMeta).insertOnConflictUpdate(
          SyncMetaCompanion.insert(key: key, value: value),
        );
  }

  Future<void> delete(String key) async {
    await (db.delete(db.syncMeta)..where((t) => t.key.equals(key))).go();
  }

  /// Clears all bookkeeping when the owner/project token changes.
  ///
  /// Returns true when the token changed (including the first call).
  Future<bool> ensureOwner(String ownerToken) async {
    final stored = await read(ownerKey);
    if (stored == ownerToken) return false;
    final restored = stored == null ? await read(restoredKey) : null;
    await db.delete(db.syncMeta).go();
    await write(ownerKey, ownerToken);
    if (restored != null) await write(restoredKey, restored);
    return true;
  }

  Future<bool> isInitialComplete() async =>
      await read(initialCompleteKey) == '1';

  Future<void> markInitialComplete() async {
    await write(initialCompleteKey, '1');
    await delete(restoredKey);
  }

  /// True while a local-only first push may have uploaded only some rows.
  ///
  /// The marker is written before the first push and cleared after it
  /// succeeds, so a retry cannot mistake a partial upload for another
  /// device's books and offer to replace the local copy with it.
  Future<bool> hasPendingLocalPush() async =>
      await read(pendingLocalPushKey) == '1';

  Future<void> markPendingLocalPush() => write(pendingLocalPushKey, '1');

  Future<void> clearPendingLocalPush() => delete(pendingLocalPushKey);

  Future<DateTime?> readLastSyncedAt() async {
    final raw = await read(lastSyncedAtKey);
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  Future<void> writeLastSyncedAt(DateTime timestamp) =>
      write(lastSyncedAtKey, timestamp.toUtc().toIso8601String());

  Future<void> clearLastSyncedAt() => delete(lastSyncedAtKey);

  Future<DateTime?> readCursor(SyncEntity entity) async {
    final raw = await read(cursorKey(entity));
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  Future<void> writeCursor(SyncEntity entity, DateTime? updatedAt) async {
    final key = cursorKey(entity);
    if (updatedAt == null) {
      await delete(key);
      return;
    }
    await write(key, updatedAt.toUtc().toIso8601String());
  }

  Future<void> clearCursors() async {
    for (final entity in SyncEntity.values) {
      await delete(cursorKey(entity));
    }
  }
}
