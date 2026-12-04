import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/receipt_sync_service.dart';

import '../../support/fake_receipt_remote.dart';

void main() {
  late AppDatabase db;
  late FakeReceiptRemote remote;
  late Directory root;
  late String receiptsDir;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeReceiptRemote();
    root = await Directory.systemTemp.createTemp('receipt_sync_test');
    receiptsDir = Directory('${root.path}/receipts').path;
    await Directory(receiptsDir).create(recursive: true);
  });

  tearDown(() async {
    await db.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  ReceiptSyncService service() => ReceiptSyncService(
        db: db,
        remote: remote,
        receiptsDirectory: () async => receiptsDir,
      );

  Future<Vehicle> seedVehicle() async {
    final id = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-11-1111'),
        );
    return (db.select(db.vehicles)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<Expense> seedExpense(
    Vehicle vehicle, {
    String? photoPath,
    String? photoObjectPath,
    DateTime? deletedAt,
  }) async {
    final id = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicle.id,
            category: 'maintenance',
            amountPaisa: 10000,
            expenseDate: DateTime(2026, 1, 1),
            photoPath: Value(photoPath),
            photoObjectPath: Value(photoObjectPath),
            deletedAt: Value(deletedAt),
          ),
        );
    return (db.select(db.expenses)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<File> writeReceipt(String name, List<int> bytes) async {
    final file = File('$receiptsDir/$name');
    await file.writeAsBytes(bytes);
    return file;
  }

  test('uploads a pending local receipt and conditionally marks it dirty',
      () async {
    final vehicle = await seedVehicle();
    final file = await writeReceipt('receipt.jpg', [1, 2, 3]);
    final expense = await seedExpense(vehicle, photoPath: file.path);

    final uploaded = await service().uploadPending();

    expect(uploaded, 1);
    expect(remote.uploads, hasLength(1));
    expect(remote.uploads.single.contentType, 'image/jpeg');
    expect(remote.uploads.single.bytes, [1, 2, 3]);
    expect(
      remote.uploads.single.objectPath,
      matches(
        RegExp(
          '^${FakeReceiptRemote.defaultOwner}/expenses/'
          '${expense.syncId}/\\d+\\.jpg\$',
        ),
      ),
    );

    final saved = await (db.select(db.expenses)
          ..where((t) => t.id.equals(expense.id)))
        .getSingle();
    expect(saved.photoPath, file.path);
    expect(saved.photoObjectPath, remote.uploads.single.objectPath);
    expect(saved.dirty, isTrue);
    expect(saved.updatedAt.isAfter(expense.updatedAt), isTrue);

    expect(await service().uploadPending(), 0);
    expect(remote.uploads, hasLength(1));
  });

  test('caps each pass at ten uploads and leaves the rest pending', () async {
    final vehicle = await seedVehicle();
    final expenses = <Expense>[];
    for (var i = 0; i < 12; i++) {
      final file = await writeReceipt('receipt_$i.jpg', [i + 1]);
      expenses.add(await seedExpense(vehicle, photoPath: file.path));
    }

    final uploaded = await service().uploadPending();

    expect(uploaded, 10);
    expect(remote.uploads, hasLength(10));
    final rows = await (db.select(db.expenses)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    expect(rows.take(10).every((row) => row.photoObjectPath != null), isTrue);
    expect(rows.skip(10).every((row) => row.photoObjectPath == null), isTrue);
  });

  test('skips missing, empty, oversized, and outside-folder photos', () async {
    final vehicle = await seedVehicle();
    final valid = await writeReceipt('valid.jpg', [1]);
    final empty = await writeReceipt('empty.jpg', const []);
    final oversized = File('$receiptsDir/oversized.jpg');
    final raf = await oversized.open(mode: FileMode.write);
    await raf.truncate(10 * 1024 * 1024);
    await raf.close();

    final outsideDir =
        await Directory.systemTemp.createTemp('receipt_outside');
    addTearDown(() => outsideDir.delete(recursive: true));
    final outside = File('${outsideDir.path}/outside.jpg');
    await outside.writeAsBytes([1]);

    final validRow = await seedExpense(vehicle, photoPath: valid.path);
    await seedExpense(vehicle, photoPath: empty.path);
    await seedExpense(vehicle, photoPath: oversized.path);
    await seedExpense(vehicle, photoPath: outside.path);
    await seedExpense(vehicle, photoPath: '$receiptsDir/missing.jpg');

    expect(await service().uploadPending(), 1);
    expect(remote.uploads, hasLength(1));

    final saved = await (db.select(db.expenses)
          ..where((t) => t.id.equals(validRow.id)))
        .getSingle();
    expect(saved.photoObjectPath, isNotNull);
  });

  test('a conflicting write-back is not counted and leaves the row pending',
      () async {
    final vehicle = await seedVehicle();
    final file = await writeReceipt('race.jpg', [1, 2]);
    final expense = await seedExpense(vehicle, photoPath: file.path);

    remote.onUpload = (objectPath, bytes) async {
      await (db.update(db.expenses)
            ..where((t) => t.id.equals(expense.id)))
          .write(ExpensesCompanion(
        updatedAt: Value(expense.updatedAt.add(const Duration(seconds: 1))),
      ));
    };

    expect(await service().uploadPending(), 0);
    expect(remote.uploads, hasLength(1));

    final saved = await (db.select(db.expenses)
          ..where((t) => t.id.equals(expense.id)))
        .getSingle();
    expect(saved.photoObjectPath, isNull);
    expect(saved.photoPath, file.path);
  });

  test('never uploads a soft-deleted expense', () async {
    final vehicle = await seedVehicle();
    final file = await writeReceipt('deleted.jpg', [1]);
    await seedExpense(
      vehicle,
      photoPath: file.path,
      deletedAt: DateTime(2026, 1, 2),
    );

    expect(await service().uploadPending(), 0);
    expect(remote.uploads, isEmpty);
  });

  test('a failed upload does not abort later photos', () async {
    final vehicle = await seedVehicle();
    final first = await writeReceipt('first.jpg', [1]);
    final second = await writeReceipt('second.jpg', [2]);
    await seedExpense(vehicle, photoPath: first.path);
    await seedExpense(vehicle, photoPath: second.path);

    var uploadCalls = 0;
    remote.onUpload = (objectPath, bytes) async {
      uploadCalls++;
      if (uploadCalls == 1) {
        throw const FileSystemException('upload failed');
      }
    };

    expect(await service().uploadPending(), 1);
    expect(remote.uploads, hasLength(1));
    expect(remote.uploads.single.objectPath, endsWith('.jpg'));
    final rows = await db.select(db.expenses).get();
    expect(rows.where((row) => row.photoObjectPath != null), hasLength(1));
  });
}
