import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/driver_dao.dart';
import 'package:transport_hisab/core/db/daos/driver_loan_dao.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/salary_accrual_service.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  test('accrual is idempotent and writes an audit row', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final audit = AuditService(db);
    final driverDao = DriverDao(db, audit);
    final transactionDao = DriverTransactionDao(db, audit);
    final service = SalaryAccrualService(db, driverDao, transactionDao);

    final now = DateTime.now();
    final driverId = await db.into(db.drivers).insert(DriversCompanion.insert(
          name: 'Test Driver',
          monthlySalaryPaisa: 1500000,
          joinedDate: DateTime(now.year, now.month, 1),
        ));

    await Future.wait([
      service.ensureMonthlySalaryAccrued(),
      service.ensureMonthlySalaryAccrued(),
    ]);
    await service.accrueSalaryForMonth(driverId, DateTime(now.year, now.month));

    final salaryRows = await (db.select(db.driverTransactions)
          ..where((t) => t.driverId.equals(driverId) & t.type.equals('salary_earned')))
        .get();
    expect(salaryRows, hasLength(1));
    expect(salaryRows.single.amountPaisa, 1500000);

    final auditRows = await (db.select(db.auditLog)
          ..where((t) =>
              t.targetTable.equals('driver_transactions') &
              t.action.equals('insert')))
        .get();
    expect(auditRows, isNotEmpty);
  });
}
