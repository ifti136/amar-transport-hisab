import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/db/daos/opening_balances_dao.dart';
import 'package:transport_hisab/core/db/database.dart';

void main() {
  late AppDatabase db;
  late OpeningBalancesDao dao;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    dao = OpeningBalancesDao(db, AuditService(db));
  });

  tearDown(() async {
    await db.close();
  });

  test('customer opening balance is audited without false null changes',
      () async {
    final customerId = await db.into(db.customers).insert(
          CustomersCompanion.insert(name: 'Rahim'),
        );

    await dao.setCustomerOpeningBalance(customerId, 50000);
    await dao.setCustomerOpeningBalance(customerId, 75000);

    final customer = await (db.select(db.customers)
          ..where((t) => t.id.equals(customerId)))
        .getSingle();
    expect(customer.openingBalancePaisa, 75000);

    final audits = await (db.select(db.auditLog)
          ..where((t) =>
              t.targetTable.equals('customers') & t.rowId.equals(customerId)))
        .get();

    final updateFields = audits
        .where((a) => a.action == 'update')
        .map((a) => a.fieldName)
        .toSet();
    expect(updateFields, contains('opening_balance_paisa'));
    // A partial update must not claim that untouched columns were cleared.
    expect(updateFields, isNot(contains('name')));
    expect(updateFields, isNot(contains('phone')));
    expect(
      audits.where((a) =>
          a.action == 'update' &&
          a.fieldName == 'opening_balance_paisa' &&
          a.oldValue == '0' &&
          a.newValue == '50000'),
      isNotEmpty,
    );
  });

  test('driver opening balance keeps one active row and uses books start',
      () async {
    final driverId = await db.into(db.drivers).insert(
          DriversCompanion.insert(
            name: 'Karim',
            monthlySalaryPaisa: 1000000,
            joinedDate: DateTime(2026, 1, 1),
          ),
        );

    await dao.setDriverOpeningBalance(driverId, 100000);

    // Simulate an older row whose date still needs correcting.
    final keep = await (db.select(db.driverTransactions)
          ..where((t) => t.driverId.equals(driverId))
          ..limit(1))
        .getSingle();
    await (db.update(db.driverTransactions)..where((t) => t.id.equals(keep.id)))
        .write(DriverTransactionsCompanion(
      transactionDate: Value(DateTime(2026, 1, 1)),
    ));

    // Simulate an older duplicate row.
    await db.into(db.driverTransactions).insert(
          DriverTransactionsCompanion.insert(
            driverId: driverId,
            type: 'opening_balance',
            amountPaisa: 999,
            transactionDate: DateTime(2026, 1, 1),
          ),
        );

    await dao.setDriverOpeningBalance(driverId, 150000);

    final active = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.type.equals('opening_balance') &
              t.deletedAt.isNull()))
        .get();
    expect(active, hasLength(1));
    expect(active.single.amountPaisa, 150000);
    expect(active.single.transactionDate, kBooksStartDate);
    expect(await dao.getDriverOpeningBalance(driverId), 150000);

    final all = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) & t.type.equals('opening_balance')))
        .get();
    expect(all.where((t) => t.deletedAt != null), hasLength(1));

    final audits = await (db.select(db.auditLog)
          ..where((t) =>
              t.targetTable.equals('driver_transactions') &
              t.rowId.equals(active.single.id)))
        .get();
    expect(audits.any((a) => a.action == 'update'), isTrue);
    expect(
      audits.any((a) =>
          a.action == 'update' &&
          a.fieldName == 'amount_paisa' &&
          a.newValue == '150000'),
      isTrue,
    );
    expect(
      audits.any((a) =>
          a.action == 'update' &&
          a.fieldName == 'transaction_date' &&
          a.newValue == kBooksStartDate.toIso8601String()),
      isTrue,
    );
    expect(audits.any((a) => a.fieldName == 'driver_id' && a.newValue == null),
        isFalse);
  });

  test('all opening balances include negative customer credit', () async {
    final customerId = await db.into(db.customers).insert(
          CustomersCompanion.insert(name: 'Credit Customer'),
        );
    await dao.setCustomerOpeningBalance(customerId, -5000);

    final balances = await dao.getAllOpeningBalances();
    final customers = balances['customers'] as Map<int, int>;
    expect(customers[customerId], -5000);
  });
}
