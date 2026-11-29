import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/trip_dao.dart';
import 'package:transport_hisab/core/db/daos/expense_dao.dart';
import 'package:transport_hisab/core/db/daos/customer_payment_dao.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('Database Schema', () {
    test('creates all 13 tables', () async {
      // Verify all tables exist by querying sqlite_master
      final tables = await db.customSelect('''
        SELECT name FROM sqlite_master 
        WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'drift_%'
        ORDER BY name
      ''').get();

      final tableNames =
          tables.map((row) => row.data['name'] as String).toList();

      expect(
          tableNames,
          containsAll([
            'vehicles',
            'drivers',
            'customers',
            'trips',
            'customer_payments',
            'expenses',
            'fuel_records',
            'driver_transactions',
            'vehicle_loans',
            'loan_installments',
            'audit_log',
            'app_settings',
            'sync_meta',
          ]));
      expect(tableNames.length, 13);
    });

    test('vehicles table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(vehicles)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'reg_no',
            'type',
            'insurance_expiry',
            'fitness_expiry',
            'tax_expiry',
            'status',
            'created_at',
            'updated_at',
            'deleted_at',
            'sync_id',
            'dirty',
            'synced_at'
          ]));
    });

    test('drivers table has correct columns', () async {
      final columns = await db.customSelect('PRAGMA table_info(drivers)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'name',
            'phone',
            'monthly_salary_paisa',
            'status',
            'joined_date',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('customers table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(customers)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'name',
            'phone',
            'opening_balance_paisa',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('trips table has correct columns and foreign keys', () async {
      final columns = await db.customSelect('PRAGMA table_info(trips)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'vehicle_id',
            'driver_id',
            'customer_id',
            'custom_customer_name',
            'trip_date',
            'agreed_fare_paisa',
            'advance_paisa',
            'refunded_paisa',
            'refund_date',
            'start_odo',
            'end_odo',
            'distance_km',
            'status',
            'created_at',
            'updated_at',
            'deleted_at',
            'sync_id',
            'dirty',
            'synced_at'
          ]));
    });

    test('customer_payments table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(customer_payments)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'trip_id',
            'customer_id',
            'amount_paisa',
            'payment_date',
            'note',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('expenses table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(expenses)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'vehicle_id',
            'trip_id',
            'category',
            'amount_paisa',
            'expense_date',
            'note',
            'photo_path',
            'photo_object_path',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('fuel_records table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(fuel_records)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'vehicle_id',
            'expense_id',
            'litres_centi',
            'rate_per_litre_paisa',
            'odometer',
            'fuel_date',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('driver_transactions table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(driver_transactions)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'driver_id',
            'type',
            'amount_paisa',
            'transaction_date',
            'note',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('vehicle_loans table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(vehicle_loans)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'vehicle_id',
            'principal_paisa',
            'annual_interest_rate_bps',
            'start_date',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('loan_installments table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(loan_installments)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'loan_id',
            'installment_date',
            'total_paid_paisa',
            'principal_portion_paisa',
            'interest_portion_paisa',
            'note',
            'created_at',
            'updated_at',
            'deleted_at'
          ]));
    });

    test('audit_log table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(audit_log)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(
          columnNames,
          containsAll([
            'id',
            'table_name',
            'row_id',
            'field_name',
            'old_value',
            'new_value',
            'action',
            'timestamp',
            'user_note'
          ]));
    });

    test('app_settings table has correct columns', () async {
      final columns =
          await db.customSelect('PRAGMA table_info(app_settings)').get();
      final columnNames =
          columns.map((row) => row.data['name'] as String).toSet();

      expect(columnNames, containsAll(['key', 'value']));
    });
  });

  group('Indexes', () {
    test('vehicles indexes exist', () async {
      final indexes = await db.customSelect('''
        SELECT name FROM sqlite_master 
        WHERE type='index' AND tbl_name='vehicles'
      ''').get();
      final indexNames =
          indexes.map((row) => row.data['name'] as String).toSet();

      expect(
          indexNames,
          containsAll([
            'idx_vehicles_status',
            'idx_vehicles_insurance_expiry',
          ]));
    });

    test('trips indexes exist', () async {
      final indexes = await db.customSelect('''
        SELECT name FROM sqlite_master 
        WHERE type='index' AND tbl_name='trips'
      ''').get();
      final indexNames =
          indexes.map((row) => row.data['name'] as String).toSet();

      expect(
          indexNames,
          containsAll([
            'idx_trips_vehicle_date',
            'idx_trips_customer_date',
            'idx_trips_driver_date',
            'idx_trips_status_date',
          ]));
    });

    test('expenses indexes exist', () async {
      final indexes = await db.customSelect('''
        SELECT name FROM sqlite_master 
        WHERE type='index' AND tbl_name='expenses'
      ''').get();
      final indexNames =
          indexes.map((row) => row.data['name'] as String).toSet();

      expect(
          indexNames,
          containsAll([
            'idx_expenses_vehicle_date',
            'idx_expenses_trip',
            'idx_expenses_category_date',
          ]));
    });

    test('ledger indexes exist on fresh installs', () async {
      for (final entry in {
        'customer_payments': 'idx_customer_payments_trip',
        'fuel_records': 'idx_fuel_vehicle_date',
        'driver_transactions': 'idx_driver_transactions_driver_type_date',
        'vehicle_loans': 'idx_vehicle_loans_vehicle',
        'loan_installments': 'idx_loan_installments_loan_date',
      }.entries) {
        final indexes = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type='index' AND tbl_name='${entry.key}'",
            )
            .get();
        expect(
          indexes.map((row) => row.data['name']),
          contains(entry.value),
          reason: entry.key,
        );
      }
    });

    test('odometers are nullable and checks reject negative money', () async {
      await db.into(db.vehicles).insert(
            VehiclesCompanion.insert(regNo: 'CHK-1'),
          );
      await db.into(db.drivers).insert(
            DriversCompanion.insert(
              name: 'Check Driver',
              monthlySalaryPaisa: 100000,
              joinedDate: DateTime.now(),
            ),
          );
      final tripId = await db.into(db.trips).insert(
            TripsCompanion.insert(
              vehicleId: 1,
              driverId: 1,
              tripDate: DateTime.now(),
              agreedFarePaisa: 100000,
              distanceKm: const Value(500),
            ),
          );
      final row = await (db.select(db.trips)..where((t) => t.id.equals(tripId)))
          .getSingle();
      expect(row.startOdo, isNull);
      expect(row.endOdo, isNull);
      expect(row.distanceKm, 500);
      expect(row.refundedPaisa, 0);

      expect(
        () => db.into(db.trips).insert(
              TripsCompanion.insert(
                vehicleId: 1,
                driverId: 1,
                tripDate: DateTime.now(),
                agreedFarePaisa: -1,
              ),
            ),
        throwsA(anything),
      );
    });
  });

  group('Foreign Keys', () {
    test('foreign keys are enabled', () async {
      final result = await db.customSelect('PRAGMA foreign_keys').get();
      expect(result.first.data['foreign_keys'], 1);
    });

    test('trips.vehicle_id references vehicles.id', () async {
      // Insert a vehicle, driver, customer
      await db.into(db.vehicles).insert(
            VehiclesCompanion.insert(
              regNo: 'WB-1234',
              type: const Value('Covered Van'),
            ),
          );
      await db.into(db.drivers).insert(
            DriversCompanion.insert(
              name: 'Driver 1',
              phone: const Value('01700000000'),
              monthlySalaryPaisa: 1000000,
              joinedDate: DateTime.now(),
            ),
          );
      await db.into(db.customers).insert(
            CustomersCompanion.insert(
              name: 'Customer 1',
              phone: const Value('01800000000'),
            ),
          );

      // Insert a trip with valid vehicle_id
      await db.into(db.trips).insert(
            TripsCompanion.insert(
              vehicleId: 1,
              driverId: 1,
              customerId: const Value(1),
              tripDate: DateTime.now(),
              agreedFarePaisa: 1000000,
              startOdo: const Value(10000),
            ),
          );

      // Insert a trip without customer, with customCustomerName
      final tripId = await db.into(db.trips).insert(
            TripsCompanion.insert(
              vehicleId: 1,
              driverId: 1,
              customCustomerName: const Value('Custom Trader Corp'),
              tripDate: DateTime.now(),
              agreedFarePaisa: 500000,
              startOdo: const Value(12000),
              status: const Value('pending'),
            ),
          );

      final trip = await (db.select(db.trips)
            ..where((t) => t.id.equals(tripId)))
          .getSingle();
      expect(trip.customerId, isNull);
      expect(trip.customCustomerName, 'Custom Trader Corp');
      expect(trip.status, 'pending');
    });
  });

  group('Soft Delete', () {
    test('vehicles have deleted_at column', () async {
      await db.into(db.vehicles).insert(
            VehiclesCompanion.insert(regNo: 'WB-1234'),
          );

      final vehicle = await db.select(db.vehicles).getSingle();
      expect(vehicle.deletedAt, isNull);

      // Soft delete
      await (db.update(db.vehicles)..where((t) => t.id.equals(1)))
          .write(VehiclesCompanion(deletedAt: Value(DateTime.now())));

      final deletedVehicle = await (db.select(db.vehicles)
            ..where((t) => t.deletedAt.isNull()))
          .getSingleOrNull();
      expect(
          deletedVehicle, isNull); // Excluded when filtered by deletedAt.isNull

      // But exists with deleted_at
      final withDeleted = await (db.select(db.vehicles)
            ..where((t) => t.id.equals(1)))
          .getSingleOrNull();
      expect(withDeleted, isNotNull);
      expect(withDeleted!.deletedAt, isNotNull);
    });
  });

  group('DAOs and Audit Logging', () {
    test(
        'TripDao and ExpenseDao insertWithAudit and getById work without error',
        () async {
      final auditService = AuditService(db);
      final tripDao = TripDao(db, auditService);
      final expenseDao = ExpenseDao(db, auditService);

      // Insert vehicle and driver
      await db
          .into(db.vehicles)
          .insert(VehiclesCompanion.insert(regNo: 'DHAKA-11'));
      await db.into(db.drivers).insert(DriversCompanion.insert(
            name: 'Karim',
            monthlySalaryPaisa: 1500000,
            joinedDate: DateTime.now(),
          ));

      final tripId = await tripDao.insertWithAudit(
        TripsCompanion(
          vehicleId: const Value(1),
          driverId: const Value(1),
          tripDate: Value(DateTime.now()),
          agreedFarePaisa: const Value(200000),
          advancePaisa: const Value(50000),
          startOdo: const Value(0),
          endOdo: const Value(120),
          status: const Value('pending'),
        ),
      );

      final tripData = await tripDao.getTripWithOutstanding(tripId);
      expect(tripData, isNotNull);
      expect(tripData!.outstanding, 150000);
      expect(tripData.trip.status, 'pending');

      final auditRows = await (db.select(db.auditLog)
            ..where(
                (a) => a.targetTable.equals('trips') & a.rowId.equals(tripId)))
          .get();
      expect(auditRows, isNotEmpty);
      expect(
        auditRows.every((a) => a.rowSyncId == tripData.trip.syncId),
        isTrue,
      );

      final expenseId = await expenseDao.insertWithAudit(
        ExpensesCompanion(
          vehicleId: const Value(1),
          tripId: Value(tripId),
          category: const Value('toll'),
          amountPaisa: const Value(15000),
          expenseDate: Value(DateTime.now()),
        ),
      );
      expect(expenseId, isPositive);
    });

    test('CustomerDao and CustomerPaymentDao work with nullable customerId',
        () async {
      final auditService = AuditService(db);
      final tripDao = TripDao(db, auditService);
      final customerPaymentDao = CustomerPaymentDao(db, auditService);

      await db
          .into(db.vehicles)
          .insert(VehiclesCompanion.insert(regNo: 'DHAKA-22'));
      await db.into(db.drivers).insert(DriversCompanion.insert(
            name: 'Rahim',
            monthlySalaryPaisa: 1200000,
            joinedDate: DateTime.now(),
          ));

      final tripId = await tripDao.insertWithAudit(
        TripsCompanion(
          vehicleId: const Value(1),
          driverId: const Value(1),
          customCustomerName: const Value('Walk-in Customer'),
          tripDate: Value(DateTime.now()),
          agreedFarePaisa: const Value(300000),
          advancePaisa: const Value(0),
          startOdo: const Value(0),
          status: const Value('completed'),
        ),
      );

      final paymentId = await customerPaymentDao.insertWithAudit(
        CustomerPaymentsCompanion(
          tripId: Value(tripId),
          customerId: const Value(null),
          amountPaisa: const Value(100000),
          paymentDate: Value(DateTime.now()),
        ),
      );
      expect(paymentId, isPositive);

      final tripWithOutstanding = await tripDao.getTripWithOutstanding(tripId);
      expect(tripWithOutstanding, isNotNull);
      expect(tripWithOutstanding!.totalPaid, 100000);
      expect(tripWithOutstanding.outstanding, 200000);
    });

    test('FuelDao and ExpenseDao cascade soft delete consistency', () async {
      final auditService = AuditService(db);
      final expenseDao = ExpenseDao(db, auditService);
      final fuelDao = FuelDao(db, auditService);

      await db
          .into(db.vehicles)
          .insert(VehiclesCompanion.insert(regNo: 'DHAKA-33'));

      final expenseId = await expenseDao.insertWithAudit(
        ExpensesCompanion(
          vehicleId: const Value(1),
          category: const Value('diesel'),
          amountPaisa: const Value(500000),
          expenseDate: Value(DateTime.now()),
        ),
      );

      final fuelId = await fuelDao.insertWithAudit(
        FuelRecordsCompanion(
          vehicleId: const Value(1),
          expenseId: Value(expenseId),
          litresCenti: const Value(5000),
          ratePerLitrePaisa: const Value(10000),
          odometer: const Value(0),
          fuelDate: Value(DateTime.now()),
        ),
      );

      expect(fuelId, isPositive);

      // Verify fetch by expense ID
      final linkedFuel = await fuelDao.getFuelRecordByExpenseId(expenseId);
      expect(linkedFuel, isNotNull);
      expect(linkedFuel!.id, fuelId);

      // Soft delete fuel and linked expense
      await fuelDao.softDeleteWithAudit(fuelId);
      await expenseDao.softDeleteWithAudit(expenseId);

      final deletedFuel = await fuelDao.getById(fuelId);
      expect(deletedFuel, isNull);
      final deletedExpense = await expenseDao.getById(expenseId);
      expect(deletedExpense, isNull);
    });
  });
}
