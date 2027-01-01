import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/customer_payment_dao.dart';
import 'package:transport_hisab/core/db/daos/driver_dao.dart';
import 'package:transport_hisab/core/db/daos/driver_loan_dao.dart';
import 'package:transport_hisab/core/db/daos/trip_dao.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/salary_accrual_service.dart';
import 'package:transport_hisab/domain/accounting/driver_salary.dart';
import 'package:transport_hisab/domain/accounting/entry_deletion.dart';

import '../../support/sync_seed.dart';

void main() {
  late AppDatabase db;
  late AuditService audit;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    audit = AuditService(db);
  });
  tearDown(() => db.close());

  test('editing a trip moves its payments, expenses and fuel', () async {
    final seed = await seedSyncRows(db);
    await (db.update(db.expenses)..where((t) => t.id.equals(seed.expense.id)))
        .write(ExpensesCompanion(tripId: Value(seed.trip.id)));
    final customerId = await db
        .into(db.customers)
        .insert(CustomersCompanion.insert(name: 'Second'));
    final vehicleId = await db
        .into(db.vehicles)
        .insert(VehiclesCompanion.insert(regNo: 'DHA-22-2222'));

    await TripDao(db, audit).updateTripWithLinks(
      TripsCompanion(
        customerId: Value(customerId),
        vehicleId: Value(vehicleId),
      ),
      id: seed.trip.id,
    );

    final payment = await db.select(db.customerPayments).getSingle();
    final expense = await db.select(db.expenses).getSingle();
    final fuel = await db.select(db.fuelRecords).getSingle();
    expect(payment.customerId, customerId);
    expect(expense.vehicleId, vehicleId);
    expect(fuel.vehicleId, vehicleId);
  });

  test('duplicate monthly accruals collapse to one', () async {
    final driverId = await db.into(db.drivers).insert(DriversCompanion.insert(
          name: 'Driver',
          monthlySalaryPaisa: 3000000,
          joinedDate: DateTime(2026, 4, 1),
        ));
    for (var i = 0; i < 2; i++) {
      await db.into(db.driverTransactions).insert(
            DriverTransactionsCompanion.insert(
              driverId: driverId,
              type: 'salary_earned',
              amountPaisa: 3000000,
              transactionDate: DateTime(2026, 4, 1),
            ),
          );
    }
    final service = SalaryAccrualService(
        db, DriverDao(db, audit), DriverTransactionDao(db, audit));

    await service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 4, 30));
    await service.ensureMonthlySalaryAccrued(asOf: DateTime(2026, 4, 30));

    final live = await (db.select(db.driverTransactions)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    expect(live, hasLength(1));
  });

  test('accrual ids match across devices', () {
    final month = DateTime(2026, 4);
    expect(SalaryAccrualService.accrualSyncId('a', month),
        SalaryAccrualService.accrualSyncId('a', month));
    expect(SalaryAccrualService.accrualSyncId('a', month),
        isNot(SalaryAccrualService.accrualSyncId('a', DateTime(2026, 5))));
  });

  test('a back-dated salary payment cannot pay twice', () {
    const payable = SalaryPayable(
      earnedPaisa: 3000000,
      paidPaisa: 0,
      deductedPaisa: 0,
      outstandingAdvancePaisa: 500000,
      deductionPaisa: 500000,
      pendingCapPaisa: 0,
      advanceCapPaisa: 0,
    );
    expect(payable.netPayablePaisa, 0);
    expect(payable.maxDeductionPaisa, 0);
  });

  test('a deducted advance cannot be deleted first', () {
    expect(
      driverEntryDeleteBlock(
        type: 'advance_given',
        amountPaisa: 100,
        advanceOutstandingPaisa: 40,
        loanOutstandingPaisa: 0,
      ),
      DeleteBlock.advanceAlreadyDeducted,
    );
  });

  test('deleting a salary payment removes its deduction too', () async {
    final seed = await seedSyncRows(db);
    final dao = DriverTransactionDao(db, audit);
    final ids = <int>[];
    for (final type in ['salary_paid', 'advance_deducted']) {
      ids.add(await db.into(db.driverTransactions).insert(
            DriverTransactionsCompanion.insert(
              driverId: seed.driver.id,
              type: type,
              amountPaisa: 100,
              transactionDate: DateTime(2026, 2, 1),
            ),
          ));
    }

    expect(await dao.deleteEntry(ids.first), DeleteBlock.none);

    final live = await (db.select(db.driverTransactions)
          ..where((t) => t.id.isIn(ids) & t.deletedAt.isNull()))
        .get();
    expect(live, isEmpty);
  });

  test('a deleted payment leaves the books', () async {
    final seed = await seedSyncRows(db);

    final block =
        await CustomerPaymentDao(db, audit).deletePayment(seed.payment.id);

    expect(block, DeleteBlock.none);
    final row = await db.select(db.customerPayments).getSingle();
    expect(row.deletedAt, isNotNull);
  });
}
