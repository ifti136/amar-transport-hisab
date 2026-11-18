import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/driver_dao.dart';
import 'package:transport_hisab/core/db/daos/driver_loan_dao.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/salary_accrual_service.dart';

class _Harness {
  final AppDatabase db;
  final DriverDao driverDao;
  final DriverTransactionDao transactionDao;
  final SalaryAccrualService service;

  _Harness(this.db, this.driverDao, this.transactionDao, this.service);
}

Future<_Harness> createHarness() async {
  final db = AppDatabase(NativeDatabase.memory());
  final audit = AuditService(db);
  final driverDao = DriverDao(db, audit);
  final transactionDao = DriverTransactionDao(db, audit);
  final service = SalaryAccrualService(db, driverDao, transactionDao);
  return _Harness(db, driverDao, transactionDao, service);
}

Future<int> insertDriver(
  AppDatabase db, {
  required DateTime joinedDate,
  int salary = 3000000,
  String status = 'active',
}) {
  return db.into(db.drivers).insert(DriversCompanion.insert(
        name: 'Test Driver',
        monthlySalaryPaisa: salary,
        joinedDate: joinedDate,
        status: Value(status),
      ));
}

Future<List<DriverTransaction>> salaryRows(AppDatabase db, int driverId) {
  return (db.select(db.driverTransactions)
        ..where(
            (t) => t.driverId.equals(driverId) & t.type.equals('salary_earned'))
        ..orderBy([(t) => OrderingTerm.asc(t.transactionDate)]))
      .get();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  test('joining mid-month is prorated and dated at the join date', () async {
    final h = await createHarness();
    addTearDown(h.db.close);
    final driverId =
        await insertDriver(h.db, joinedDate: DateTime(2026, 4, 16));

    await h.service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 4, 30));

    final rows = await salaryRows(h.db, driverId);
    expect(rows, hasLength(1));
    expect(rows.single.amountPaisa, 1500000);
    expect(rows.single.transactionDate, DateTime(2026, 4, 16));
  });

  test('every missed month is accrued with later months dated first-of-month',
      () async {
    final h = await createHarness();
    addTearDown(h.db.close);
    final driverId =
        await insertDriver(h.db, joinedDate: DateTime(2026, 1, 10));

    await h.service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 3, 15));

    final rows = await salaryRows(h.db, driverId);
    expect(rows, hasLength(3));
    expect(rows[0].transactionDate, DateTime(2026, 1, 10));
    expect(rows[0].amountPaisa, 2129032); // 30,000.00 × 22 / 31 days
    expect(rows[1].transactionDate, DateTime(2026, 2, 1));
    expect(rows[1].amountPaisa, 3000000);
    expect(rows[2].transactionDate, DateTime(2026, 3, 1));
    expect(rows[2].amountPaisa, 3000000);
  });

  test(
      'running twice creates no duplicate month and writes one audit per month',
      () async {
    final h = await createHarness();
    addTearDown(h.db.close);
    final driverId =
        await insertDriver(h.db, joinedDate: DateTime(2026, 1, 10));

    await h.service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 3, 15));
    await h.service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 3, 15));
    await h.service.accrueSalaryForMonth(driverId, DateTime(2026, 2));

    expect(await salaryRows(h.db, driverId), hasLength(3));

    final auditRows = await (h.db.select(h.db.auditLog)
          ..where((t) =>
              t.targetTable.equals('driver_transactions') &
              t.action.equals('insert')))
        .get();
    expect(auditRows.map((row) => row.rowId).toSet(), hasLength(3));
  });

  test('a future join, including a future day this month, accrues nothing',
      () async {
    final h = await createHarness();
    addTearDown(h.db.close);
    final laterMonth =
        await insertDriver(h.db, joinedDate: DateTime(2026, 5, 1));
    final laterThisMonth =
        await insertDriver(h.db, joinedDate: DateTime(2026, 4, 20));

    await h.service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 4, 10));

    expect(await salaryRows(h.db, laterMonth), isEmpty);
    expect(await salaryRows(h.db, laterThisMonth), isEmpty);
  });

  test('inactive drivers are not backfilled', () async {
    final h = await createHarness();
    addTearDown(h.db.close);
    final driverId = await insertDriver(
      h.db,
      joinedDate: DateTime(2026, 1, 10),
      status: 'inactive',
    );

    await h.service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 3, 15));

    expect(await salaryRows(h.db, driverId), isEmpty);
  });

  test('a soft-deleted accrual is not recreated', () async {
    final h = await createHarness();
    addTearDown(h.db.close);
    final driverId =
        await insertDriver(h.db, joinedDate: DateTime(2026, 4, 16));
    await h.db.into(h.db.driverTransactions).insert(
          DriverTransactionsCompanion.insert(
            driverId: driverId,
            type: 'salary_earned',
            amountPaisa: 1500000,
            transactionDate: DateTime(2026, 4, 16),
            deletedAt: Value(DateTime(2026, 5, 1)),
          ),
        );

    await h.service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 4, 30));

    final rows = await salaryRows(h.db, driverId);
    expect(rows, hasLength(1));
    expect(rows.single.deletedAt, isNotNull);
  });

  test('manual month accrual prorates the joining month', () async {
    final h = await createHarness();
    addTearDown(h.db.close);
    final driverId = await insertDriver(
      h.db,
      joinedDate: DateTime(2026, 1, 16),
      salary: 1000000,
    );

    await h.service.accrueSalaryForMonth(driverId, DateTime(2026, 1));

    final rows = await salaryRows(h.db, driverId);
    expect(rows, hasLength(1));
    expect(rows.single.amountPaisa, 516129);
    expect(rows.single.transactionDate, DateTime(2026, 1, 16));
  });
}
