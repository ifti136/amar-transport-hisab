import 'package:drift/drift.dart';

import '../db/database.dart';
import 'sync_meta_store.dart';
import 'sync_pull_service.dart';
import 'sync_push_service.dart';
import 'sync_remote.dart';

enum FirstConnectStatus { ready, needsConfirmation }

/// Decides what to do the first time this device connects to a cloud project.
class SyncFirstConnectService {
  final AppDatabase db;
  final SyncRemote remote;
  final SyncMetaStore meta;
  final SyncPullService pull;
  final SyncPushService push;
  final String ownerToken;

  SyncFirstConnectService({
    required this.db,
    required this.remote,
    required this.meta,
    required this.pull,
    required this.push,
    required this.ownerToken,
  });

  /// Returns [FirstConnectStatus.ready] after an automatic safe choice, or
  /// [FirstConnectStatus.needsConfirmation] when both sides already have books.
  Future<FirstConnectStatus> ensureReady() async {
    await meta.ensureOwner(ownerToken);
    if (await meta.isInitialComplete()) {
      await meta.clearPendingLocalPush();
      await meta.delete(SyncMetaStore.restoredKey);
      return FirstConnectStatus.ready;
    }

    // A previous local-only push failed partway. The cloud rows can only be
    // this device's own upload, because the cloud was empty when it started.
    // Finish the push instead of warning that the cloud will replace local.
    if (await meta.hasPendingLocalPush()) {
      await _pushLocalAndComplete();
      return FirstConnectStatus.ready;
    }

    final localHasBooks = await _localHasBooks();
    final cloudHasBooks = await _cloudHasBooks();

    if (!localHasBooks && !cloudHasBooks) {
      await meta.markInitialComplete();
      return FirstConnectStatus.ready;
    }

    if (localHasBooks && !cloudHasBooks) {
      await _pushLocalAndComplete();
      return FirstConnectStatus.ready;
    }

    if (!localHasBooks && cloudHasBooks) {
      await pull.replaceLocalWithRemote();
      await meta.markInitialComplete();
      return FirstConnectStatus.ready;
    }

    return FirstConnectStatus.needsConfirmation;
  }

  /// The owner accepted the warning: cloud replaces this device's books.
  Future<void> confirmCloudReplace() async {
    await pull.replaceLocalWithRemote();
    await meta.markInitialComplete();
    await meta.clearPendingLocalPush();
  }

  /// After a restore: upload this device's books so they win over the cloud.
  ///
  /// Records that exist only in the cloud are not deleted; the next pull adds
  /// them back to this device.
  Future<void> confirmKeepLocal() async {
    final now = DateTime.now();
    await db.transaction(() async {
      for (final entity in SyncEntity.businessEntities) {
        await db.customUpdate(
          'UPDATE ${entity.table} SET dirty = 1, updated_at = ?',
          variables: [Variable.withDateTime(now)],
        );
      }
      for (final key in SyncPushService.syncedAppSettingKeys) {
        await db.customUpdate(
          'UPDATE app_settings SET dirty = 1, updated_at = ? WHERE key = ?',
          variables: [Variable.withDateTime(now), Variable.withString(key)],
        );
      }
      await db.customUpdate('UPDATE audit_log SET dirty = 1');
    });
    await _pushLocalAndComplete();
  }

  Future<void> _pushLocalAndComplete() async {
    await meta.markPendingLocalPush();
    await push.pushAll();
    await meta.markInitialComplete();
    await meta.clearPendingLocalPush();
  }

  Future<bool> _localHasBooks() async {
    for (final entity in SyncEntity.businessEntities) {
      final row = await db
          .customSelect('SELECT 1 AS found FROM ${entity.table} LIMIT 1')
          .getSingleOrNull();
      if (row != null) return true;
    }
    return false;
  }

  Future<bool> _cloudHasBooks() async {
    for (final entity in SyncEntity.businessEntities) {
      if (await remote.hasRows(entity)) return true;
    }
    return false;
  }
}
