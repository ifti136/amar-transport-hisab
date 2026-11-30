import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/sync/sync_push_service.dart';
import 'package:transport_hisab/core/sync/sync_remote.dart';

import '../../support/fake_sync_remote.dart';

void main() {
  late AppDatabase db;
  late FakeSyncRemote remote;
  late SyncPushService service;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeSyncRemote();
    service = SyncPushService(db: db, remote: remote);
  });

  tearDown(() async {
    await db.close();
  });

  test('pushes in FK order and translates local ids to sync ids', () async {
    final seeded = await _seedEverything(db);
    final before = await service.countPending();
    expect(before, 13);

    final pushed = await service.pushAll();
    expect(pushed, 13);
    expect(remote.upsertCalls, SyncEntity.pushOrder);

    final vehicleRow = remote.rowsFor(SyncEntity.vehicles).single;
    expect(vehicleRow['id'], seeded.vehicle.syncId);
    expect(vehicleRow.keys, isNot(contains('sync_id')));
    expect(vehicleRow.keys, isNot(contains('dirty')));

    final tripRow = remote.rowsFor(SyncEntity.trips).single;
    expect(tripRow['vehicle_id'], seeded.vehicle.syncId);
    expect(tripRow['driver_id'], seeded.driver.syncId);
    expect(tripRow['customer_id'], seeded.customer.syncId);

    final paymentRow = remote.rowsFor(SyncEntity.customerPayments).single;
    expect(paymentRow['trip_id'], seeded.trip.syncId);
    expect(paymentRow['customer_id'], seeded.customer.syncId);

    final expenseRow = remote.rowsFor(SyncEntity.expenses).single;
    expect(expenseRow['vehicle_id'], seeded.vehicle.syncId);
    expect(expenseRow['trip_id'], seeded.trip.syncId);
    expect(expenseRow['photo_object_path'], 'receipts/u/receipt.jpg');
    expect(expenseRow.keys, isNot(contains('photo_path')));

    final fuelRow = remote.rowsFor(SyncEntity.fuelRecords).single;
    expect(fuelRow['vehicle_id'], seeded.vehicle.syncId);
    expect(fuelRow['expense_id'], seeded.expense.syncId);

    final driverTx = remote.rowsFor(SyncEntity.driverTransactions).single;
    expect(driverTx['driver_id'], seeded.driver.syncId);

    final loanRow = remote.rowsFor(SyncEntity.vehicleLoans).single;
    expect(loanRow['vehicle_id'], seeded.vehicle.syncId);

    final installment = remote.rowsFor(SyncEntity.loanInstallments).single;
    expect(installment['loan_id'], seeded.loan.syncId);

    final settings = remote.rowsFor(SyncEntity.appSettings);
    expect(
      settings.map((row) => row['key']),
      unorderedEquals(['business_name', 'opening_cash_paisa']),
    );

    final audit = remote.rowsFor(SyncEntity.auditLog).single;
    expect(audit['row_sync_id'], seeded.vehicle.syncId);
    expect(audit['target_table'], 'vehicles');
    expect(audit['occurred_at'], isA<String>());
    expect(audit['updated_at'], audit['occurred_at']);

    expect(await service.countPending(), 0);

    final vehicle = await (db.select(db.vehicles)
          ..where((t) => t.id.equals(seeded.vehicle.id)))
        .getSingle();
    expect(vehicle.dirty, isFalse);
    expect(vehicle.syncedAt, isNotNull);

    final localOnlySetting = await (db.select(db.appSettings)
          ..where((t) => t.key.equals('theme_mode')))
        .getSingle();
    expect(localOnlySetting.dirty, isTrue);
  });

  test('a second run sends only newly dirty rows', () async {
    await _seedVehicleAndDriver(db);
    await service.pushAll();
    expect(remote.upsertCalls, [SyncEntity.vehicles, SyncEntity.drivers]);

    final secondId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-22-2222'),
        );
    remote.upsertCalls.clear();

    final pushed = await service.pushAll();
    expect(pushed, 1);
    expect(remote.upsertCalls, [SyncEntity.vehicles]);
    expect(remote.rowsFor(SyncEntity.vehicles), hasLength(2));
    expect(remote.rowsFor(SyncEntity.vehicles).last['id'], isNotNull);

    final second = await (db.select(db.vehicles)
          ..where((t) => t.id.equals(secondId)))
        .getSingle();
    expect(second.dirty, isFalse);
  });

  test('a concurrent edit is not marked clean', () async {
    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHA-33-3333'),
        );

    remote.onUpsert = (entity, rows) async {
      if (entity != SyncEntity.vehicles) return;
      await (db.update(db.vehicles)..where((t) => t.id.equals(vehicleId)))
          .write(
        VehiclesCompanion(
          regNo: const Value('EDITED-DURING-PUSH'),
          updatedAt: Value(DateTime(2030, 1, 1, 0, 0, 1)),
        ),
      );
    };

    await service.pushAll();

    final vehicle = await (db.select(db.vehicles)
          ..where((t) => t.id.equals(vehicleId)))
        .getSingle();
    expect(vehicle.regNo, 'EDITED-DURING-PUSH');
    expect(vehicle.dirty, isTrue);
    expect(await service.countPending(), 1);
  });

  test('device-local settings never count as pending', () async {
    await db.into(db.appSettings).insert(
          AppSettingsCompanion.insert(
            key: 'theme_mode',
            value: 'dark',
          ),
        );

    expect(await service.countPending(), 0);
    await service.pushAll();
    expect(remote.rowsFor(SyncEntity.appSettings), isEmpty);
  });
}

class _Seeded {
  final Vehicle vehicle;
  final Driver driver;
  final Customer customer;
  final Trip trip;
  final CustomerPayment payment;
  final Expense expense;
  final FuelRecord fuel;
  final DriverTransaction driverTx;
  final VehicleLoan loan;
  final LoanInstallment installment;

  const _Seeded({
    required this.vehicle,
    required this.driver,
    required this.customer,
    required this.trip,
    required this.payment,
    required this.expense,
    required this.fuel,
    required this.driverTx,
    required this.loan,
    required this.installment,
  });
}

Future<_Seeded> _seedEverything(AppDatabase db) async {
  final seeded = await _seedVehicleAndDriver(db);
  final now = DateTime(2026, 1, 1, 10);

  final customerId = await db.into(db.customers).insert(
        CustomersCompanion.insert(
          name: 'Karim',
          openingBalancePaisa: const Value(50000),
        ),
      );
  final customer = await (db.select(db.customers)
        ..where((t) => t.id.equals(customerId)))
      .getSingle();

  final tripId = await db.into(db.trips).insert(
        TripsCompanion.insert(
          vehicleId: seeded.vehicle.id,
          driverId: seeded.driver.id,
          customerId: Value(customerId),
          tripDate: now,
          agreedFarePaisa: 250000,
          status: const Value('completed'),
        ),
      );
  final trip = await (db.select(db.trips)..where((t) => t.id.equals(tripId)))
      .getSingle();

  final paymentId = await db.into(db.customerPayments).insert(
        CustomerPaymentsCompanion.insert(
          tripId: tripId,
          customerId: Value(customerId),
          amountPaisa: 100000,
          paymentDate: now,
        ),
      );
  final payment = await (db.select(db.customerPayments)
        ..where((t) => t.id.equals(paymentId)))
      .getSingle();

  final expenseId = await db.into(db.expenses).insert(
        ExpensesCompanion.insert(
          vehicleId: seeded.vehicle.id,
          tripId: Value(tripId),
          category: 'Diesel',
          amountPaisa: 30000,
          expenseDate: now,
          photoObjectPath: const Value('receipts/u/receipt.jpg'),
        ),
      );
  final expense = await (db.select(db.expenses)
        ..where((t) => t.id.equals(expenseId)))
      .getSingle();

  final fuelId = await db.into(db.fuelRecords).insert(
        FuelRecordsCompanion.insert(
          vehicleId: seeded.vehicle.id,
          expenseId: expenseId,
          litresCenti: 1000,
          ratePerLitrePaisa: 30000,
          fuelDate: now,
        ),
      );
  final fuel = await (db.select(db.fuelRecords)
        ..where((t) => t.id.equals(fuelId)))
      .getSingle();

  final driverTxId = await db.into(db.driverTransactions).insert(
        DriverTransactionsCompanion.insert(
          driverId: seeded.driver.id,
          type: 'salary_paid',
          amountPaisa: 100000,
          transactionDate: now,
        ),
      );
  final driverTx = await (db.select(db.driverTransactions)
        ..where((t) => t.id.equals(driverTxId)))
      .getSingle();

  final loanId = await db.into(db.vehicleLoans).insert(
        VehicleLoansCompanion.insert(
          vehicleId: seeded.vehicle.id,
          principalPaisa: 5000000,
          annualInterestRateBps: 1200,
          startDate: now,
        ),
      );
  final loan = await (db.select(db.vehicleLoans)
        ..where((t) => t.id.equals(loanId)))
      .getSingle();

  final installmentId = await db.into(db.loanInstallments).insert(
        LoanInstallmentsCompanion.insert(
          loanId: loanId,
          installmentDate: now,
          totalPaidPaisa: 500000,
          principalPortionPaisa: 450000,
          interestPortionPaisa: 50000,
        ),
      );
  final installment = await (db.select(db.loanInstallments)
        ..where((t) => t.id.equals(installmentId)))
      .getSingle();

  await db.into(db.appSettings).insert(
        AppSettingsCompanion.insert(
          key: 'business_name',
          value: 'Amar Transport',
        ),
      );
  await db.into(db.appSettings).insert(
        AppSettingsCompanion.insert(
          key: 'opening_cash_paisa',
          value: '500000',
        ),
      );
  await db.into(db.appSettings).insert(
        AppSettingsCompanion.insert(
          key: 'theme_mode',
          value: 'dark',
        ),
      );

  await db.into(db.auditLog).insert(
        AuditLogCompanion.insert(
          targetTable: 'vehicles',
          rowId: seeded.vehicle.id,
          fieldName: 'reg_no',
          oldValue: const Value('old'),
          newValue: const Value('DHA-11-1111'),
          action: 'update',
          rowSyncId: Value(seeded.vehicle.syncId),
        ),
      );

  return _Seeded(
    vehicle: seeded.vehicle,
    driver: seeded.driver,
    customer: customer,
    trip: trip,
    payment: payment,
    expense: expense,
    fuel: fuel,
    driverTx: driverTx,
    loan: loan,
    installment: installment,
  );
}

Future<({Vehicle vehicle, Driver driver})> _seedVehicleAndDriver(
  AppDatabase db,
) async {
  final now = DateTime(2026, 1, 1, 10);
  final vehicleId = await db.into(db.vehicles).insert(
        VehiclesCompanion.insert(regNo: 'DHA-11-1111'),
      );
  final driverId = await db.into(db.drivers).insert(
        DriversCompanion.insert(
          name: 'Rahim',
          monthlySalaryPaisa: 1500000,
          joinedDate: now,
        ),
      );

  final vehicle = await (db.select(db.vehicles)
        ..where((t) => t.id.equals(vehicleId)))
      .getSingle();
  final driver = await (db.select(db.drivers)
        ..where((t) => t.id.equals(driverId)))
      .getSingle();
  return (vehicle: vehicle, driver: driver);
}
