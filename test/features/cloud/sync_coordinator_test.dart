import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/sync/sync_meta_store.dart';
import 'package:transport_hisab/core/sync/sync_push_service.dart';
import 'package:transport_hisab/core/sync/sync_remote.dart';
import 'package:transport_hisab/features/cloud/sync_coordinator.dart';

import '../../support/fake_sync_remote.dart';
import '../../support/sync_seed.dart';

void main() {
  late AppDatabase db;
  late FakeSyncRemote remote;
  late SyncCoordinator coordinator;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeSyncRemote();
    coordinator = SyncCoordinator(
      db: db,
      remoteFactory: () => remote,
      ownerToken: () => 'https://project.supabase.co|user-1',
    );
  });

  tearDown(() async {
    coordinator.dispose();
    await db.close();
  });

  test('empty local and empty cloud becomes ready', () async {
    await coordinator.start();

    expect(coordinator.state.phase, SyncCoordinatorPhase.ready);
    expect(coordinator.state.error, isNull);
  });

  test('local-only books are pushed before the scheduler starts', () async {
    await seedSyncRows(db);

    await coordinator.start();

    expect(coordinator.state.phase, SyncCoordinatorPhase.ready);
    expect(remote.totalRows, 13);
  });

  test('a partial local-only push resumes instead of warning', () async {
    final seeded = await seedSyncRows(db);
    remote.failWith = Exception('offline');

    await coordinator.start();
    expect(coordinator.state.phase, SyncCoordinatorPhase.error);
    expect(await SyncMetaStore(db).hasPendingLocalPush(), isTrue);

    // Simulate rows that made it to the cloud before the failure. Without the
    // marker this looks like another device's books and would prompt replace.
    remote.upserts[SyncEntity.vehicles] = [
      {
        'id': 'partial-upload',
        'updated_at': DateTime(2026, 1, 1).toIso8601String()
      },
    ];
    remote.failWith = null;

    await coordinator.start();

    expect(coordinator.state.phase, SyncCoordinatorPhase.ready);
    expect(await SyncMetaStore(db).hasPendingLocalPush(), isFalse);
    expect(
      remote.rowsFor(SyncEntity.vehicles).map((row) => row['id']),
      contains(seeded.vehicle.syncId),
    );
  });

  test('both sides populated requires confirmation, then replaces local',
      () async {
    final sourceDb = AppDatabase(NativeDatabase.memory());
    addTearDown(sourceDb.close);
    final source = await seedSyncRows(sourceDb);
    await SyncPushService(db: sourceDb, remote: remote).pushAll();

    await seedSyncRows(db);
    final original = await db.select(db.vehicles).getSingle();
    expect(original.syncId, isNot(source.vehicle.syncId));

    await coordinator.start();
    expect(coordinator.state.phase, SyncCoordinatorPhase.needsConfirmation);

    await coordinator.confirmCloudReplace();

    expect(coordinator.state.phase, SyncCoordinatorPhase.ready);
    final replaced = await db.select(db.vehicles).getSingle();
    expect(replaced.syncId, source.vehicle.syncId);
  });

  test('manual sync persists the last-synced time', () async {
    await seedSyncRows(db);
    await coordinator.start();
    await coordinator.syncNow();

    final meta = SyncMetaStore(db);
    await _waitForAsync(() async => await meta.readLastSyncedAt() != null);

    expect(coordinator.state.push.lastSyncedAt, isNotNull);
    expect(await meta.readLastSyncedAt(), isNotNull);
  });

  test('start seeds the push state from saved bookkeeping', () async {
    final saved = DateTime(2026, 3, 4, 5, 6);
    final meta = SyncMetaStore(db);
    await meta.write(
      SyncMetaStore.ownerKey,
      'https://project.supabase.co|user-1',
    );
    await meta.writeLastSyncedAt(saved);

    await coordinator.start();

    expect(coordinator.state.push.lastSyncedAt, saved);
  });

  test('resetAfterRestore clears the saved and visible last-synced time',
      () async {
    await seedSyncRows(db);
    await coordinator.start();
    await coordinator.syncNow();
    final meta = SyncMetaStore(db);
    await _waitForAsync(() async => await meta.readLastSyncedAt() != null);

    await coordinator.resetAfterRestore();

    expect(await meta.readLastSyncedAt(), isNull);
    expect(coordinator.state.push.lastSyncedAt, isNull);
  });

  test('stopping clears the ready state', () async {
    await seedSyncRows(db);
    await coordinator.start();
    coordinator.stop();

    expect(coordinator.state.phase, SyncCoordinatorPhase.idle);
    expect(coordinator.state.push.status.name, 'idle');
  });
}

Future<void> _waitForAsync(Future<bool> Function() predicate) async {
  for (var i = 0; i < 100; i++) {
    if (await predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Timed out waiting for condition');
}
