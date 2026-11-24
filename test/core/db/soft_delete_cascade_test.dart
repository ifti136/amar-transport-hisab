import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/trip_dao.dart';
import 'package:transport_hisab/core/db/database.dart';

void main() {
  late AppDatabase db;
  late TripDao dao;
  late int vehicleId;
  late int driverId;
  late int tripId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dao = TripDao(db, AuditService(db));

    vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-1'),
        );
    driverId = await db.into(db.drivers).insert(
          DriversCompanion.insert(
            name: 'Driver 1',
            monthlySalaryPaisa: 100000,
            joinedDate: DateTime(2026, 1, 1),
          ),
        );
    tripId = await db.into(db.trips).insert(
          TripsCompanion.insert(
            vehicleId: vehicleId,
            driverId: driverId,
            tripDate: DateTime(2026, 2, 1),
            agreedFarePaisa: 100000,
            startOdo: const Value(0),
            status: const Value('completed'),
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  test('trip delete cascades to payments, trip expenses and linked fuel',
      () async {
    await db.into(db.customerPayments).insert(
          CustomerPaymentsCompanion.insert(
            tripId: tripId,
            amountPaisa: 25000,
            paymentDate: DateTime(2026, 2, 2),
          ),
        );
    await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            tripId: Value(tripId),
            category: 'toll',
            amountPaisa: 5000,
            expenseDate: DateTime(2026, 2, 1),
          ),
        );
    final dieselExpenseId = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            tripId: Value(tripId),
            category: 'diesel',
            amountPaisa: 30000,
            expenseDate: DateTime(2026, 2, 1),
          ),
        );
    await db.into(db.fuelRecords).insert(
          FuelRecordsCompanion.insert(
            vehicleId: vehicleId,
            expenseId: dieselExpenseId,
            litresCenti: 300,
            ratePerLitrePaisa: 10000,
            odometer: const Value(100),
            fuelDate: DateTime(2026, 2, 1),
          ),
        );

    final impact = await dao.getDeleteImpact(tripId);
    expect(impact.paymentCount, 1);
    expect(impact.expenseCount, 2);
    expect(impact.fuelCount, 1);
    expect(impact.hasChildren, isTrue);

    await dao.softDeleteCascade(tripId, userNote: 'Trip deleted');

    expect(
      await (db.select(db.trips)..where((t) => t.deletedAt.isNull())).get(),
      isEmpty,
    );
    expect(
      await (db.select(db.customerPayments)..where((t) => t.deletedAt.isNull()))
          .get(),
      isEmpty,
    );
    expect(
      await (db.select(db.expenses)..where((t) => t.deletedAt.isNull())).get(),
      isEmpty,
    );
    expect(
      await (db.select(db.fuelRecords)..where((t) => t.deletedAt.isNull()))
          .get(),
      isEmpty,
    );

    // The rows still exist for audit, and every cascade child was audited.
    expect(await db.select(db.trips).get(), hasLength(1));
    expect(await db.select(db.expenses).get(), hasLength(2));
    expect(await db.select(db.fuelRecords).get(), hasLength(1));
    expect(await db.select(db.customerPayments).get(), hasLength(1));

    final audits = await db.select(db.auditLog).get();
    final softDeletedTables = audits
        .where((a) => a.action == 'soft_delete')
        .map((a) => a.targetTable)
        .toSet();
    expect(
      softDeletedTables,
      containsAll(['trips', 'customer_payments', 'expenses', 'fuel_records']),
    );
    expect(await dao.getById(tripId), isNull);
  });

  test('second cascade on a deleted trip is a no-op', () async {
    await dao.softDeleteCascade(tripId);

    final auditCount = (await db.select(db.auditLog).get()).length;
    await dao.softDeleteCascade(tripId);
    expect((await db.select(db.auditLog).get()).length, auditCount);
  });
}
