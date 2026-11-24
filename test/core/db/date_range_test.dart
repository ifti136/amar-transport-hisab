import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/db/daos/expense_dao.dart';
import 'package:transport_hisab/core/db/database.dart';

void main() {
  test('expense and fuel end-day filters include late same-day rows', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final audit = AuditService(db);
    final expenseDao = ExpenseDao(db, audit);
    final fuelDao = FuelDao(db, audit);

    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'END-DAY-1'),
        );
    final lateOnEndDay = DateTime(2026, 6, 10, 18, 30);
    final expenseId = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            category: 'toll',
            amountPaisa: 12000,
            expenseDate: lateOnEndDay,
          ),
        );
    await db.into(db.fuelRecords).insert(
          FuelRecordsCompanion.insert(
            vehicleId: vehicleId,
            expenseId: expenseId,
            litresCenti: 1000,
            ratePerLitrePaisa: 10000,
            odometer: const Value(0),
            fuelDate: lateOnEndDay,
          ),
        );

    final selectedDay = DateTime(2026, 6, 10);

    // A raw date-only `to` excludes the late part of the selected day. The
    // shared helper is what report/filter callers must use.
    expect(
      await expenseDao.getExpenses(from: selectedDay, to: selectedDay),
      isEmpty,
    );
    expect(
      await fuelDao.getFuelRecords(from: selectedDay, to: selectedDay),
      isEmpty,
    );

    final bounds = inclusiveDateBounds(selectedDay, selectedDay);
    expect(
      (await expenseDao.getExpenses(from: bounds.from, to: bounds.to))
          .map((e) => e.id),
      contains(expenseId),
    );
    expect(
      (await fuelDao.getFuelRecords(from: bounds.from, to: bounds.to))
          .map((f) => f.expenseId),
      contains(expenseId),
    );
  });

  test('monthly and annual ranges include their final day only', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final audit = AuditService(db);
    final expenseDao = ExpenseDao(db, audit);

    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'BOUNDARY-1'),
        );
    final janEnd = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            category: 'toll',
            amountPaisa: 1000,
            expenseDate: DateTime(2026, 1, 31, 23, 30),
          ),
        );
    final febStart = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            category: 'toll',
            amountPaisa: 2000,
            expenseDate: DateTime(2026, 2, 1, 0, 30),
          ),
        );

    final january =
        inclusiveDateBounds(DateTime(2026, 1, 1), DateTime(2026, 1, 31));
    final januaryIds = (await expenseDao.getExpenses(
      from: january.from,
      to: january.to,
    ))
        .map((e) => e.id);
    expect(januaryIds, contains(janEnd));
    expect(januaryIds, isNot(contains(febStart)));

    final year =
        inclusiveDateBounds(DateTime(2026, 1, 1), DateTime(2026, 12, 31));
    final yearIds = (await expenseDao.getExpenses(
      from: year.from,
      to: year.to,
    ))
        .map((e) => e.id);
    expect(yearIds, containsAll([janEnd, febStart]));

    final february =
        inclusiveDateBounds(DateTime(2026, 2, 1), DateTime(2026, 2, 28));
    final februaryIds = (await expenseDao.getExpenses(
      from: february.from,
      to: february.to,
    ))
        .map((e) => e.id);
    expect(februaryIds, contains(febStart));
    expect(februaryIds, isNot(contains(janEnd)));
  });
}
