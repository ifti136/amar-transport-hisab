import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/sync/sync_meta_store.dart';
import 'package:transport_hisab/core/sync/sync_pull_service.dart';
import 'package:transport_hisab/core/sync/sync_push_service.dart';
import 'package:transport_hisab/core/sync/sync_remote.dart';

import '../../support/fake_sync_remote.dart';
import '../../support/sync_seed.dart';

void main() {
  late AppDatabase sourceDb;
  late AppDatabase targetDb;
  late FakeSyncRemote remote;

  setUp(() async {
    sourceDb = AppDatabase(NativeDatabase.memory());
    targetDb = AppDatabase(NativeDatabase.memory());
    remote = FakeSyncRemote();
  });

  tearDown(() async {
    await sourceDb.close();
    await targetDb.close();
  });

  test('pulls every entity and resolves local foreign keys', () async {
    await seedSyncRows(sourceDb);
    await SyncPushService(db: sourceDb, remote: remote).pushAll();

    final meta = SyncMetaStore(targetDb);
    await meta.ensureOwner('project|user');
    final pull = SyncPullService(db: targetDb, remote: remote, meta: meta);
    final result = await pull.pullAll();

    expect(result.applied, 13);
    expect(await targetDb.select(targetDb.vehicles).get(), hasLength(1));
    expect(await targetDb.select(targetDb.drivers).get(), hasLength(1));
    expect(await targetDb.select(targetDb.customers).get(), hasLength(1));
    expect(await targetDb.select(targetDb.trips).get(), hasLength(1));
    expect(
        await targetDb.select(targetDb.customerPayments).get(), hasLength(1));
    expect(await targetDb.select(targetDb.expenses).get(), hasLength(1));
    expect(await targetDb.select(targetDb.fuelRecords).get(), hasLength(1));
    expect(
      await targetDb.select(targetDb.driverTransactions).get(),
      hasLength(1),
    );
    expect(await targetDb.select(targetDb.vehicleLoans).get(), hasLength(1));
    expect(
        await targetDb.select(targetDb.loanInstallments).get(), hasLength(1));

    final vehicle = await targetDb.select(targetDb.vehicles).getSingle();
    final trip = await targetDb.select(targetDb.trips).getSingle();
    final payment =
        await targetDb.select(targetDb.customerPayments).getSingle();
    final fuel = await targetDb.select(targetDb.fuelRecords).getSingle();
    final loan = await targetDb.select(targetDb.vehicleLoans).getSingle();
    final installment =
        await targetDb.select(targetDb.loanInstallments).getSingle();
    final audit = await targetDb.select(targetDb.auditLog).getSingle();

    expect(trip.vehicleId, vehicle.id);
    expect(payment.tripId, trip.id);
    expect(fuel.vehicleId, vehicle.id);
    expect(loan.vehicleId, vehicle.id);
    expect(installment.loanId, loan.id);
    expect(audit.rowId, vehicle.id);

    final settings = await targetDb.select(targetDb.appSettings).get();
    expect(
      settings.map((row) => row.key),
      unorderedEquals(['business_name', 'opening_cash_paisa']),
    );
    expect(settings.every((row) => !row.dirty), isTrue);

    expect(await meta.readCursor(SyncEntity.vehicles), isNotNull);
  });

  test('newer remote row wins over a clean local row', () async {
    final seeded = await seedSyncRows(sourceDb);
    await SyncPushService(db: sourceDb, remote: remote).pushAll();
    final row = Map<String, dynamic>.from(
      remote.rowsFor(SyncEntity.vehicles).single,
    )..['reg_no'] = 'CLOUD-VAN';
    row['updated_at'] = DateTime(2026, 1, 2, 10).toIso8601String();
    remote.upserts[SyncEntity.vehicles] = [row];

    final meta = SyncMetaStore(targetDb);
    final pull = SyncPullService(db: targetDb, remote: remote, meta: meta);
    await pull.pullAll();

    final vehicle = await targetDb.select(targetDb.vehicles).getSingle();
    expect(vehicle.syncId, seeded.vehicle.syncId);
    expect(vehicle.regNo, 'CLOUD-VAN');
    expect(vehicle.dirty, isFalse);
  });

  test('equal timestamp keeps an unsynced local edit', () async {
    await seedSyncRows(sourceDb);
    await SyncPushService(db: sourceDb, remote: remote).pushAll();

    final meta = SyncMetaStore(targetDb);
    await SyncPullService(db: targetDb, remote: remote, meta: meta).pullAll();
    final local = await targetDb.select(targetDb.vehicles).getSingle();

    final remoteRow = Map<String, dynamic>.from(
      remote.rowsFor(SyncEntity.vehicles).single,
    )..['reg_no'] = 'CLOUD-VAN';
    remote.upserts[SyncEntity.vehicles] = [remoteRow];

    await (targetDb.update(targetDb.vehicles)
          ..where((t) => t.id.equals(local.id)))
        .write(
      VehiclesCompanion(
        regNo: const Value('LOCAL-EDIT'),
        updatedAt: Value(local.updatedAt),
        dirty: const Value(true),
      ),
    );

    await SyncPullService(db: targetDb, remote: remote, meta: meta).pullAll();

    final vehicle = await targetDb.select(targetDb.vehicles).getSingle();
    expect(vehicle.regNo, 'LOCAL-EDIT');
    expect(vehicle.dirty, isTrue);
  });

  test('keeps a local photo path only while the object path is unchanged',
      () async {
    final seeded = await seedSyncRows(sourceDb);
    await SyncPushService(db: sourceDb, remote: remote).pushAll();

    final meta = SyncMetaStore(targetDb);
    final pull = SyncPullService(db: targetDb, remote: remote, meta: meta);
    await pull.pullAll();

    const localPhoto = '/data/user/0/app/files/receipts/local.jpg';
    var expense = await targetDb.select(targetDb.expenses).getSingle();
    await (targetDb.update(targetDb.expenses)
          ..where((t) => t.id.equals(expense.id)))
        .write(ExpensesCompanion(photoPath: const Value(localPhoto)));

    final sameObject = Map<String, dynamic>.from(
      remote.rowsFor(SyncEntity.expenses).single,
    )..['updated_at'] =
        DateTime.now().toUtc().add(const Duration(days: 1)).toIso8601String();
    remote.upserts[SyncEntity.expenses] = [sameObject];
    await pull.pullAll();

    expense = await targetDb.select(targetDb.expenses).getSingle();
    expect(expense.photoPath, localPhoto);
    expect(expense.photoObjectPath, 'receipts/u/receipt.jpg');

    final base = DateTime.now().toUtc().add(const Duration(days: 1));
    final changedObject = Map<String, dynamic>.from(sameObject)
      ..['photo_object_path'] = 'receipts/u/receipt-2.jpg'
      ..['updated_at'] = base.add(const Duration(days: 1)).toIso8601String();
    remote.upserts[SyncEntity.expenses] = [changedObject];
    await pull.pullAll();

    expense = await targetDb.select(targetDb.expenses).getSingle();
    expect(expense.photoPath, isNull);
    expect(expense.photoObjectPath, 'receipts/u/receipt-2.jpg');

    final removedObject = Map<String, dynamic>.from(changedObject)
      ..['photo_object_path'] = null
      ..['updated_at'] = base.add(const Duration(days: 2)).toIso8601String();
    remote.upserts[SyncEntity.expenses] = [removedObject];
    await pull.pullAll();

    expense = await targetDb.select(targetDb.expenses).getSingle();
    expect(expense.photoPath, isNull);
    expect(expense.photoObjectPath, isNull);
    expect(seeded.expense.syncId, expense.syncId);
  });

  test('applies a remote tombstone and counts it', () async {
    await seedSyncRows(sourceDb);
    await SyncPushService(db: sourceDb, remote: remote).pushAll();
    final row = Map<String, dynamic>.from(
      remote.rowsFor(SyncEntity.vehicles).single,
    )..['deleted_at'] = DateTime(2026, 1, 3).toIso8601String();
    row['updated_at'] = DateTime(2026, 1, 3).toIso8601String();
    remote.upserts[SyncEntity.vehicles] = [row];

    final meta = SyncMetaStore(targetDb);
    final result =
        await SyncPullService(db: targetDb, remote: remote, meta: meta)
            .pullAll();

    final vehicle = await targetDb.select(targetDb.vehicles).getSingle();
    expect(vehicle.deletedAt, isNotNull);
    expect(result.tombstones, 1);
  });

  test('pages equal-second rows and keeps the precise cursor', () async {
    remote.upserts[SyncEntity.vehicles] = [
      for (final entry in [
        ('v1', '2026-01-01T10:00:00.100Z'),
        ('v2', '2026-01-01T10:00:00.200Z'),
        ('v3', '2026-01-01T10:00:00.300Z'),
      ])
        {
          'id': entry.$1,
          'reg_no': entry.$1,
          'updated_at': entry.$2,
        },
    ];

    final meta = SyncMetaStore(targetDb);
    await meta.ensureOwner('project|user');
    final result = await SyncPullService(
      db: targetDb,
      remote: remote,
      meta: meta,
      limit: 2,
      maxPagesPerEntity: 5,
    ).pullAll();

    expect(result.applied, 3);
    expect(await targetDb.select(targetDb.vehicles).get(), hasLength(3));
    expect(
      await meta.readCursor(SyncEntity.vehicles),
      DateTime.utc(2026, 1, 1, 10, 0, 0, 300),
    );
  });

  test('an unbounded page run aborts instead of truncating silently', () async {
    remote.upserts[SyncEntity.vehicles] = [
      for (final id in ['v1', 'v2'])
        {
          'id': id,
          'reg_no': id,
          'updated_at': '2026-01-01T10:00:00.100Z',
        },
    ];

    final meta = SyncMetaStore(targetDb);
    await meta.ensureOwner('project|user');
    final pull = SyncPullService(
      db: targetDb,
      remote: remote,
      meta: meta,
      limit: 1,
      maxPagesPerEntity: 1,
    );

    await expectLater(pull.pullAll(), throwsA(isA<SyncPullException>()));
    expect(await targetDb.select(targetDb.vehicles).get(), isEmpty);
  });

  test('a late upload with an old edit time is still pulled', () async {
    final meta = SyncMetaStore(targetDb);
    await meta.ensureOwner('project|user');
    await meta.writeCursor(
        SyncEntity.vehicles, DateTime.utc(2026, 1, 10));
    remote.upserts[SyncEntity.vehicles] = [
      {
        'id': 'late',
        'reg_no': 'late',
        'updated_at': '2026-01-01T10:00:00.000Z',
        'server_updated_at': '2026-01-11T10:00:00.000Z',
      },
    ];

    await SyncPullService(db: targetDb, remote: remote, meta: meta).pullAll();

    expect(await targetDb.select(targetDb.vehicles).get(), hasLength(1));
  });

  test('second pull uses the saved cursor', () async {
    await seedSyncRows(sourceDb);
    await SyncPushService(db: sourceDb, remote: remote).pushAll();

    final meta = SyncMetaStore(targetDb);
    final pull = SyncPullService(db: targetDb, remote: remote, meta: meta);
    await pull.pullAll();
    final cursor = await meta.readCursor(SyncEntity.vehicles);
    expect(cursor, isNotNull);

    remote.fetchSince.clear();
    final second = await pull.pullAll();

    expect(second.applied, lessThanOrEqualTo(13));
    expect(remote.fetchSince, contains(cursor));
    expect(second.skipped, greaterThan(0));
  });
}
