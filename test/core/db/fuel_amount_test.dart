import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/expense_dao.dart';
import 'package:transport_hisab/core/db/database.dart';

void main() {
  late AppDatabase db;
  late FuelDao fuelDao;
  late ExpenseDao expenseDao;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final audit = AuditService(db);
    fuelDao = FuelDao(db, audit);
    expenseDao = ExpenseDao(db, audit);
  });

  tearDown(() async {
    await db.close();
  });

  test('fuel amount comes from the linked expense, not rate * litres',
      () async {
    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-1'),
        );
    final expenseId = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            category: 'diesel',
            amountPaisa: 100000,
            expenseDate: DateTime(2026, 1, 10),
            note: const Value('Original note'),
          ),
        );
    await db.into(db.fuelRecords).insert(
          FuelRecordsCompanion.insert(
            vehicleId: vehicleId,
            expenseId: expenseId,
            litresCenti: 1000,
            ratePerLitrePaisa: 50000,
            odometer: const Value(100),
            fuelDate: DateTime(2026, 1, 10),
          ),
        );

    var rows = await fuelDao.getFuelRecordsWithAmounts();
    expect(rows, hasLength(1));
    expect(rows.single.amountPaisa, 100000);
    expect(rows.single.ratePerLitrePaisa, 10000);

    // A user-edited total wins; the stale stored rate must not be used.
    await expenseDao.updateWithAudit(
      const ExpensesCompanion(amountPaisa: Value(120000)),
      id: expenseId,
      userNote: 'Total corrected',
    );

    rows = await fuelDao.getFuelRecordsWithAmounts();
    expect(rows.single.amountPaisa, 120000);
    expect(rows.single.ratePerLitrePaisa, 12000);
  });

  test('fuel consumption totals use linked expense amounts', () async {
    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-1'),
        );

    Future<void> addFuel({
      required DateTime date,
      required int odometer,
      required int amountPaisa,
    }) async {
      final expenseId = await db.into(db.expenses).insert(
            ExpensesCompanion.insert(
              vehicleId: vehicleId,
              category: 'diesel',
              amountPaisa: amountPaisa,
              expenseDate: date,
            ),
          );
      await db.into(db.fuelRecords).insert(
            FuelRecordsCompanion.insert(
              vehicleId: vehicleId,
              expenseId: expenseId,
              litresCenti: 1000,
              ratePerLitrePaisa: 1,
              odometer: Value(odometer),
              fuelDate: date,
            ),
          );
    }

    await addFuel(
      date: DateTime(2026, 1, 1),
      odometer: 0,
      amountPaisa: 100000,
    );
    await addFuel(
      date: DateTime(2026, 1, 10),
      odometer: 100,
      amountPaisa: 120000,
    );
    await addFuel(
      date: DateTime(2026, 1, 20),
      odometer: 250,
      amountPaisa: 90000,
    );

    final consumption = await fuelDao.getFuelConsumption(
      vehicleId,
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 31, 23, 59, 59),
    );
    expect(consumption, isNotNull);
    expect(consumption!.totalCostPaisa, 210000);
  });

  test('A27: consumption uses odometer gap between fills, cost uses expense',
      () async {
    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-A27'),
        );

    Future<void> fill(int day, int odo, int amount) async {
      final expenseId = await db.into(db.expenses).insert(
            ExpensesCompanion.insert(
              vehicleId: vehicleId,
              category: 'diesel',
              amountPaisa: amount,
              expenseDate: DateTime(2026, 1, day),
            ),
          );
      await db.into(db.fuelRecords).insert(
            FuelRecordsCompanion.insert(
              vehicleId: vehicleId,
              expenseId: expenseId,
              litresCenti: 1000,
              ratePerLitrePaisa: 1,
              odometer: Value(odo),
              fuelDate: DateTime(2026, 1, day),
            ),
          );
    }

    await fill(1, 1000, 100000);
    await fill(10, 1500, 120000);

    final consumption = await fuelDao.getFuelConsumption(
      vehicleId,
      DateTime(2026, 1, 1),
      DateTime(2026, 2, 1),
    );
    expect(consumption, isNotNull);
    expect(consumption!.totalKm, 500);
    expect(consumption.totalLitres, 10);
    expect(consumption.kmPerLitre, 50);
    expect(consumption.costPerKm, 240);
    expect(consumption.totalCostPaisa, 120000);
  });
}
