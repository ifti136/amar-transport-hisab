import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/sync/sync_remote.dart';
import 'package:transport_hisab/core/sync/sync_scheduler.dart';
import 'package:transport_hisab/core/sync/sync_status.dart';

import '../../support/fake_sync_remote.dart';

void main() {
  late AppDatabase db;
  late FakeSyncRemote remote;
  late SyncScheduler scheduler;
  late List<SyncPushState> states;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeSyncRemote();
    states = [];
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );
  });

  tearDown(() async {
    scheduler.dispose();
    await db.close();
  });

  test('pushes after a debounced local write', () async {
    scheduler.start();
    await _waitFor(() => states.isNotEmpty);
    expect(states.last.status, SyncPushStatus.synced);

    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-44-4444'),
        );

    await _waitFor(() => remote.rowsFor(SyncEntity.vehicles).length == 1);
    await _waitFor(() => scheduler.state.pendingCount == 0);
    expect(scheduler.state.status, SyncPushStatus.synced);
    expect(scheduler.state.lastSyncedAt, isNotNull);
  });

  test('a pull write does not reschedule the scheduler forever', () async {
    var pulls = 0;
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      pull: (remote) async {
        pulls++;
        await db.into(db.appSettings).insert(
              AppSettingsCompanion.insert(
                key: 'business_name',
                value: 'Pulled',
                dirty: const Value(false),
              ),
            );
      },
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );

    scheduler.start();
    await _waitFor(() => pulls == 1);
    await Future<void>.delayed(const Duration(milliseconds: 120));

    expect(pulls, 1);
    expect(scheduler.state.status, SyncPushStatus.synced);
  });

  test('pushes immediately on app resume', () async {
    scheduler.start();
    await _waitFor(() => states.isNotEmpty);

    await db.into(db.drivers).insert(
          DriversCompanion.insert(
            name: 'Rahim',
            monthlySalaryPaisa: 1500000,
            joinedDate: DateTime(2026, 1, 1),
          ),
        );

    await scheduler.onResume();
    expect(remote.rowsFor(SyncEntity.drivers), hasLength(1));
    expect(scheduler.state.pendingCount, 0);
  });

  test('stays idle and offline while no remote is available', () async {
    SyncRemote? current;
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => current,
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );
    scheduler.start();
    await _waitFor(() => states.isNotEmpty);
    expect(scheduler.state.status, SyncPushStatus.idle);

    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-55-5555'),
        );
    await _waitFor(() => scheduler.state.pendingCount == 1);
    expect(scheduler.state.status, SyncPushStatus.idle);
    expect(remote.upsertCalls, isEmpty);

    current = remote;
    await scheduler.onResume();
    expect(remote.rowsFor(SyncEntity.vehicles), hasLength(1));
    expect(scheduler.state.status, SyncPushStatus.synced);
  });

  test('afterRun runs after a successful push with running cleared', () async {
    var afterRuns = 0;
    var rowsSeen = -1;
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      afterRun: (_) async {
        afterRuns++;
        if (rowsSeen < 0) {
          rowsSeen = remote.rowsFor(SyncEntity.vehicles).length;
        }
        if (afterRuns == 1) {
          await db.into(db.appSettings).insert(
                AppSettingsCompanion.insert(
                  key: 'business_name',
                  value: 'written',
                ),
              );
        }
        return 0;
      },
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );

    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-77-7777'),
        );
    scheduler.start();

    expect(rowsSeen, -1);
    await _waitFor(() => rowsSeen == 1);
    await _waitFor(
      () => remote.rowsFor(SyncEntity.appSettings).length == 1,
    );
    expect(afterRuns, greaterThanOrEqualTo(1));
  });

  test('upload counts request one follow-up run', () async {
    var afterRuns = 0;
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      afterRun: (_) async {
        afterRuns++;
        return afterRuns == 1 ? 1 : 0;
      },
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );

    scheduler.start();
    await _waitFor(() => afterRuns >= 2);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(afterRuns, 2);
  });

  test('afterRun never overlaps and a concurrent run adds one follow-up',
      () async {
    final gate = Completer<void>();
    var active = 0;
    var maxActive = 0;
    var afterRuns = 0;
    var pulls = 0;
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      pull: (_) async {
        pulls++;
      },
      afterRun: (_) async {
        afterRuns++;
        active++;
        if (active > maxActive) maxActive = active;
        try {
          if (afterRuns == 1) await gate.future;
        } finally {
          active--;
        }
        return 0;
      },
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );

    // The pull callback drives the normal `_running` path even though the
    // database is empty, so the second run can start while the callback blocks.
    final first = scheduler.syncNow();
    await _waitFor(() => afterRuns == 1);

    await scheduler.syncNow();
    expect(afterRuns, 1, reason: 'the blocked callback must not overlap');
    final pullsAfterSecondRun = pulls;
    expect(pullsAfterSecondRun, 2);

    // While the upload is blocked there must be no polling loop: the skipped
    // callback only records a deferred follow-up, it does not schedule a timer.
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(afterRuns, 1);
    expect(pulls, pullsAfterSecondRun);

    gate.complete();
    await first;

    await _waitFor(() => afterRuns == 2);
    await _waitFor(() => pulls == pullsAfterSecondRun + 1);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(afterRuns, 2);
    expect(maxActive, 1);
    expect(pulls, pullsAfterSecondRun + 1);
  });

  test('afterRun is skipped when the table push fails', () async {
    var afterRuns = 0;
    remote.failWith = const SocketException('no network');
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      afterRun: (_) async {
        afterRuns++;
        return 0;
      },
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );

    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-88-8888'),
        );
    await scheduler.syncNow();

    expect(scheduler.state.status, SyncPushStatus.offline);
    expect(afterRuns, 0);
  });

  test('syncNow(runAfterRun: false) pushes without waiting for receipts',
      () async {
    var afterRuns = 0;
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      afterRun: (_) async {
        afterRuns++;
        return 0;
      },
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );

    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-99-9999'),
        );
    await scheduler.syncNow(runAfterRun: false);

    expect(remote.rowsFor(SyncEntity.vehicles), hasLength(1));
    expect(afterRuns, 0);
    expect(scheduler.state.status, SyncPushStatus.synced);
  });

  test('sync_meta writes never schedule another push', () async {
    var pulls = 0;
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      pull: (_) async {
        pulls++;
      },
      onState: states.add,
      debounce: const Duration(milliseconds: 10),
    );

    scheduler.start();
    await _waitFor(() => pulls == 1);
    final upsertsBefore = remote.upsertCalls.length;

    await db.into(db.syncMeta).insertOnConflictUpdate(
          SyncMetaCompanion.insert(
            key: 'sync_last_synced_at',
            value: DateTime.now().toIso8601String(),
          ),
        );
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(pulls, 1);
    expect(remote.upsertCalls.length, upsertsBefore);
  });

  test('seeds the last-synced time from saved bookkeeping', () {
    final saved = DateTime(2026, 2, 3, 4, 5);
    scheduler.dispose();
    scheduler = SyncScheduler(
      db: db,
      remoteFactory: () => remote,
      onState: states.add,
      initialLastSyncedAt: saved,
    );

    expect(scheduler.state.lastSyncedAt, saved);
  });

  test('reports offline on a socket failure without losing dirty rows',
      () async {
    remote.failWith = const SocketException('no network');
    scheduler.start();
    await _waitFor(() => states.isNotEmpty);

    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-66-6666'),
        );
    await _waitFor(
      () => scheduler.state.status == SyncPushStatus.offline,
    );

    expect(scheduler.state.pendingCount, 1);
    expect(scheduler.state.error, isA<SocketException>());
    final vehicle = await db.select(db.vehicles).getSingle();
    expect(vehicle.dirty, isTrue);
  });
}

Future<void> _waitFor(bool Function() predicate) async {
  for (var i = 0; i < 100; i++) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Timed out waiting for condition');
}
