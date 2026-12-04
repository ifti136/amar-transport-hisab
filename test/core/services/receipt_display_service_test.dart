import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/receipt_display_service.dart';
import 'package:transport_hisab/core/sync/receipt_remote.dart';

import '../../support/fake_receipt_remote.dart';

void main() {
  const owner = FakeReceiptRemote.defaultOwner;
  const syncId = FakeReceiptRemote.expenseId;
  const objectPath = '$owner/expenses/$syncId/123.png';
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  late Directory root;
  late String receiptsDir;
  late String cacheDir;
  late FakeReceiptRemote remote;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('receipt_display_test');
    receiptsDir = '${root.path}/receipts';
    cacheDir = '${root.path}/receipts_cache';
    await Directory(receiptsDir).create(recursive: true);
    remote = FakeReceiptRemote();
    remote.objects[objectPath] = png;
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  ReceiptDisplayService service({ReceiptRemoteFactory? factory}) =>
      ReceiptDisplayService(
        remoteFactory: factory ?? () => remote,
        receiptsDirectory: () async => receiptsDir,
        cacheDirectory: () async => cacheDir,
      );

  Future<Expense> expense({
    String? photoPath,
    String? photoObjectPath,
    String syncId = FakeReceiptRemote.expenseId,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-11-1111'),
        );
    final id = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            category: 'maintenance',
            amountPaisa: 10000,
            expenseDate: DateTime(2026, 1, 1),
            photoPath: Value(photoPath),
            photoObjectPath: Value(photoObjectPath),
            syncId: Value(syncId),
          ),
        );
    return (db.select(db.expenses)..where((t) => t.id.equals(id))).getSingle();
  }

  test('uses a managed local receipt without downloading', () async {
    final local = File('$receiptsDir/local.png');
    await local.writeAsBytes(png);
    final row = await expense(
      photoPath: local.path,
      photoObjectPath: objectPath,
    );

    final resolved = await service().resolve(row);

    expect(resolved.path, local.path);
    expect(remote.downloads, isEmpty);
  });

  test('falls back to the object and caches it on demand', () async {
    final row = await expense(
      photoPath: '$receiptsDir/missing.png',
      photoObjectPath: objectPath,
    );

    final resolved = await service().resolve(row);

    final expected = '$cacheDir/$syncId/123.png';
    expect(resolved.path, expected);
    expect(await resolved.readAsBytes(), png);
    expect(remote.downloads, [objectPath]);

    await service().resolve(row);
    expect(remote.downloads, hasLength(1));
  });

  test('ignores local paths outside the managed receipts folder', () async {
    final outside = File('${root.path}/outside.png');
    await outside.writeAsBytes(png);
    final row = await expense(
      photoPath: outside.path,
      photoObjectPath: objectPath,
    );

    final resolved = await service().resolve(row);

    expect(resolved.path, '$cacheDir/$syncId/123.png');
    expect(remote.downloads, [objectPath]);
  });

  test('ignores an empty local file', () async {
    final local = File('$receiptsDir/empty.png');
    await local.writeAsBytes(const []);
    final row = await expense(
      photoPath: local.path,
      photoObjectPath: objectPath,
    );

    final resolved = await service().resolve(row);

    expect(resolved.path, '$cacheDir/$syncId/123.png');
    expect(remote.downloads, hasLength(1));
  });

  test('reports unavailable when there is no local or cloud path', () async {
    final row = await expense();

    await expectLater(
      service().resolve(row),
      throwsA(
        isA<ReceiptDisplayException>().having(
          (error) => error.error,
          'error',
          ReceiptDisplayError.unavailable,
        ),
      ),
    );
  });

  test('reports signed out instead of creating a request', () async {
    final row = await expense(photoObjectPath: objectPath);

    await expectLater(
      service(factory: () => null).resolve(row),
      throwsA(
        isA<ReceiptDisplayException>().having(
          (error) => error.error,
          'error',
          ReceiptDisplayError.notSignedIn,
        ),
      ),
    );
  });

  test('rejects a path owned by another account', () async {
    final otherOwner = '33333333-3333-4333-8333-333333333333';
    final row = await expense(
      photoObjectPath: '$otherOwner/expenses/$syncId/123.png',
    );

    await expectLater(
      service().resolve(row),
      throwsA(
        isA<ReceiptDisplayException>().having(
          (error) => error.error,
          'error',
          ReceiptDisplayError.invalidObjectPath,
        ),
      ),
    );
    expect(remote.downloads, isEmpty);
  });

  test('rejects a path for a different expense', () async {
    const otherExpense = '44444444-4444-4444-8444-444444444444';
    final row = await expense(
      photoObjectPath: '$owner/expenses/$otherExpense/123.png',
    );

    await expectLater(
      service().resolve(row),
      throwsA(
        isA<ReceiptDisplayException>().having(
          (error) => error.error,
          'error',
          ReceiptDisplayError.invalidObjectPath,
        ),
      ),
    );
    expect(remote.downloads, isEmpty);
  });

  test('rejects a traversal-like object path', () async {
    final row = await expense(photoObjectPath: '../../evil.png');

    await expectLater(
      service().resolve(row),
      throwsA(
        isA<ReceiptDisplayException>().having(
          (error) => error.error,
          'error',
          ReceiptDisplayError.invalidObjectPath,
        ),
      ),
    );
    expect(remote.downloads, isEmpty);
  });

  test('reports a download failure without caching a file', () async {
    remote.downloadError = const FileSystemException('network');
    final row = await expense(photoObjectPath: objectPath);

    await expectLater(
      service().resolve(row),
      throwsA(
        isA<ReceiptDisplayException>().having(
          (error) => error.error,
          'error',
          ReceiptDisplayError.downloadFailed,
        ),
      ),
    );
    expect(await File('$cacheDir/$syncId/123.png').exists(), isFalse);
  });

  test('clearCache removes downloaded receipts', () async {
    final row = await expense(photoObjectPath: objectPath);
    final resolved = await service().resolve(row);
    expect(await resolved.exists(), isTrue);

    await service().clearCache();

    expect(await resolved.exists(), isFalse);
  });
}

typedef ReceiptRemoteFactory = ReceiptRemote? Function();
