import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:transport_hisab/core/db/database.dart';

const _v1Schema = '''CREATE TABLE vehicles (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  reg_no TEXT NOT NULL UNIQUE,
  type TEXT NOT NULL,
  insurance_expiry INTEGER,
  fitness_expiry INTEGER,
  tax_expiry INTEGER,
  status TEXT NOT NULL DEFAULT 'active',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE drivers (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  phone TEXT NOT NULL,
  monthly_salary_paisa INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'active',
  joined_date INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE customers (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  phone TEXT NOT NULL,
  opening_balance_paisa INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE trips (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  vehicle_id INTEGER NOT NULL REFERENCES vehicles (id),
  driver_id INTEGER NOT NULL REFERENCES drivers (id),
  customer_id INTEGER NOT NULL REFERENCES customers (id),
  trip_date INTEGER NOT NULL,
  agreed_fare_paisa INTEGER NOT NULL,
  advance_paisa INTEGER NOT NULL DEFAULT 0,
  start_odo INTEGER NOT NULL,
  end_odo INTEGER,
  status TEXT NOT NULL DEFAULT 'completed',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE customer_payments (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  trip_id INTEGER NOT NULL REFERENCES trips (id),
  customer_id INTEGER NOT NULL REFERENCES customers (id),
  amount_paisa INTEGER NOT NULL,
  payment_date INTEGER NOT NULL,
  note TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE expenses (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  category TEXT NOT NULL,
  amount_paisa INTEGER NOT NULL,
  expense_date INTEGER NOT NULL,
  vehicle_id INTEGER REFERENCES vehicles (id),
  trip_id INTEGER REFERENCES trips (id),
  note TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE fuel_records (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  vehicle_id INTEGER NOT NULL REFERENCES vehicles (id),
  expense_id INTEGER NOT NULL REFERENCES expenses (id),
  fuel_date INTEGER NOT NULL,
  litres REAL NOT NULL,
  rate_per_litre_paisa INTEGER NOT NULL,
  odometer INTEGER NOT NULL,
  trip_id INTEGER REFERENCES trips (id),
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE driver_transactions (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  driver_id INTEGER NOT NULL REFERENCES drivers (id),
  type TEXT NOT NULL,
  amount_paisa INTEGER NOT NULL,
  transaction_date INTEGER NOT NULL,
  note TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE vehicle_loans (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  vehicle_id INTEGER NOT NULL REFERENCES vehicles (id),
  principal_paisa INTEGER NOT NULL,
  annual_interest_rate_bps INTEGER NOT NULL,
  start_date INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE loan_installments (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  loan_id INTEGER NOT NULL REFERENCES vehicle_loans (id),
  installment_date INTEGER NOT NULL,
  total_paid_paisa INTEGER NOT NULL,
  principal_portion_paisa INTEGER NOT NULL,
  interest_portion_paisa INTEGER NOT NULL,
  note TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE TABLE audit_log (
  id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  table_name TEXT NOT NULL,
  row_id INTEGER NOT NULL,
  action TEXT NOT NULL,
  old_values TEXT,
  new_values TEXT,
  user_note TEXT,
  created_at INTEGER NOT NULL
);

CREATE TABLE app_settings (
  key TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);
''';

void main() {
  test('Migrates v1 database to current schema preserving trips and distance',
      () async {
    // 1. Create an in-memory SQLite database using raw sqlite3 to simulate an authentic v1 schema
    final rawDb = sqlite3.openInMemory();

    // Set schema version to 1
    rawDb.execute('PRAGMA user_version = 1;');

    // Create v1 schema (trips had customer_id NOT NULL and NO custom_customer_name column)
    rawDb.execute(_v1Schema);

    // 2. Insert sample records in v1
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    rawDb.execute('''
      INSERT INTO vehicles (id, reg_no, type, created_at, updated_at) VALUES (1, 'DHK-11-2233', 'Covered Van 3T', $now, $now);
      INSERT INTO drivers (id, name, phone, monthly_salary_paisa, joined_date, created_at, updated_at) VALUES (1, 'Rahim Mia', '01711111111', 2500000, $now, $now, $now);
      INSERT INTO customers (id, name, phone, created_at, updated_at) VALUES (1, 'Beximco Logistics', '01911111111', $now, $now);
      INSERT INTO trips (id, vehicle_id, driver_id, customer_id, trip_date, agreed_fare_paisa, advance_paisa, start_odo, end_odo, status, created_at, updated_at)
        VALUES (1, 1, 1, 1, $now, 1500000, 500000, 10000, 10250, 'completed', $now, $now);
      INSERT INTO customer_payments (id, trip_id, customer_id, amount_paisa, payment_date, created_at, updated_at)
        VALUES (1, 1, 1, 500000, $now, $now, $now);
    ''');

    // Verify v1 trips table has NO custom_customer_name column
    final v1Columns = rawDb.select('PRAGMA table_info(trips)');
    final colNamesV1 = v1Columns.map((row) => row['name'] as String).toList();
    expect(colNamesV1.contains('custom_customer_name'), isFalse);

    // 3. Open the database using AppDatabase with NativeDatabase.opened(rawDb)
    // Drift will trigger onUpgrade from version 1 to 3!
    final appDb = AppDatabase(NativeDatabase.opened(rawDb));

    // Perform a select on trips via AppDatabase to trigger beforeOpen and onUpgrade
    final allTrips = await appDb.select(appDb.trips).get();

    // 4. Verify existing record was preserved intact
    expect(allTrips.length, 1);
    expect(allTrips.first.id, 1);
    expect(allTrips.first.agreedFarePaisa, 1500000);
    expect(allTrips.first.advancePaisa, 500000);
    expect(allTrips.first.customerId, 1);
    expect(allTrips.first.customCustomerName, isNull);
    expect(allTrips.first.distanceKm, 250);
    expect(allTrips.first.startOdo, 10000);
    expect(allTrips.first.endOdo, 10250);
    expect(allTrips.first.refundedPaisa, 0);

    // 5. Verify custom_customer_name column now exists
    final v2Columns = rawDb.select('PRAGMA table_info(trips)');
    final colNamesV2 = v2Columns.map((row) => row['name'] as String).toList();
    expect(colNamesV2.contains('custom_customer_name'), isTrue);
    expect(
        colNamesV2,
        containsAll(
          ['distance_km', 'refunded_paisa', 'refund_date'],
        ));

    // 6. Verify inserting a trip with custom customer name and null customer_id works!
    final newTripId = await appDb.into(appDb.trips).insert(
          TripsCompanion.insert(
            vehicleId: 1,
            driverId: 1,
            tripDate: DateTime.now(),
            agreedFarePaisa: 2000000,
            startOdo: const Value(10250),
            customCustomerName: const Value('Direct Cash Party'),
          ),
        );

    final updatedTrips = await appDb.select(appDb.trips).get();
    expect(updatedTrips.length, 2);
    final partyTrip = updatedTrips.firstWhere((t) => t.id == newTripId);
    expect(partyTrip.customerId, isNull);
    expect(partyTrip.customCustomerName, 'Direct Cash Party');

    // 7. Existing rows get cross-device ids and start dirty.
    final migratedTrips = await appDb.select(appDb.trips).get();
    expect(migratedTrips.first.syncId, isNotEmpty);
    expect(migratedTrips.first.syncId.startsWith('legacy-'), isFalse);
    expect(migratedTrips.first.dirty, isTrue);
    expect(migratedTrips.first.syncedAt, isNull);
    final migratedPayments = await appDb.select(appDb.customerPayments).get();
    expect(migratedPayments.single.syncId, isNotEmpty);
    expect(migratedPayments.single.dirty, isTrue);

    // 8. Verify PRAGMA user_version is updated to the current schema
    final versionResult = rawDb.select('PRAGMA user_version');
    expect(versionResult.first['user_version'], 7);

    await appDb.close();
  });

  test('Fresh installation creates all 13 tables and current schemaVersion',
      () async {
    final appDb = AppDatabase(NativeDatabase.memory());

    // Trigger creation
    final tables = await appDb.customSelect('''
      SELECT name FROM sqlite_master 
      WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'drift_%'
      ORDER BY name
    ''').get();

    expect(tables.length, 13);

    final tripsCols =
        await appDb.customSelect('PRAGMA table_info(trips)').get();
    final colNames = tripsCols.map((c) => c.data['name'] as String).toList();
    expect(colNames, contains('custom_customer_name'));
    expect(
        colNames,
        containsAll(
          ['distance_km', 'refunded_paisa', 'refund_date'],
        ));

    final version = await appDb.customSelect('PRAGMA user_version').getSingle();
    expect(version.data['user_version'], 7);

    await appDb.close();
  });

  test(
      'Migrates v2 database to current schema without losing custom names or distance',
      () async {
    final rawDb = sqlite3.openInMemory();
    rawDb.execute('PRAGMA user_version = 2;');
    rawDb.execute(_v1Schema);
    // v2 added custom_customer_name.
    rawDb.execute('ALTER TABLE trips ADD COLUMN custom_customer_name TEXT;');

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    rawDb.execute('''
      INSERT INTO vehicles (id, reg_no, type, created_at, updated_at)
        VALUES (1, 'DHK-22-3344', 'Covered Van 3T', $now, $now);
      INSERT INTO drivers (id, name, phone, monthly_salary_paisa, joined_date, created_at, updated_at)
        VALUES (1, 'Karim', '01711111111', 2000000, $now, $now, $now);
      INSERT INTO customers (id, name, phone, created_at, updated_at)
        VALUES (1, 'Customer', '01911111111', $now, $now);
      INSERT INTO trips (id, vehicle_id, driver_id, customer_id,
        custom_customer_name, trip_date, agreed_fare_paisa, advance_paisa,
        start_odo, end_odo, status, created_at, updated_at)
        VALUES (1, 1, 1, 1, 'Walk-in Party', $now, 500000, 100000,
        0, 120, 'completed', $now, $now);
      INSERT INTO expenses (id, category, amount_paisa, expense_date,
        vehicle_id, created_at, updated_at)
        VALUES (1, 'diesel', 50000, $now, 1, $now, $now);
      INSERT INTO fuel_records (id, vehicle_id, expense_id, litres,
        rate_per_litre_paisa, odometer, fuel_date, created_at, updated_at)
        VALUES (1, 1, 1, 10, 5000, 0, $now, $now, $now);
    ''');

    final appDb = AppDatabase(NativeDatabase.opened(rawDb));
    final trips = await appDb.select(appDb.trips).get();
    final fuel = await appDb.select(appDb.fuelRecords).get();

    expect(trips.single.customCustomerName, 'Walk-in Party');
    expect(trips.single.distanceKm, 120);
    expect(trips.single.startOdo, isNull);
    expect(trips.single.endOdo, isNull);
    expect(trips.single.refundedPaisa, 0);
    expect(fuel.single.odometer, isNull);
    expect(fuel.single.litresCenti, 1000);

    final version = await appDb.customSelect('PRAGMA user_version').getSingle();
    expect(version.data['user_version'], 7);

    await appDb.close();
  });

  test(
      'current schema rejects invalid amounts, statuses, and duplicate registrations',
      () async {
    final appDb = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    final firstId = await appDb.into(appDb.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHK-33-4455'),
        );

    await expectLater(
      appDb.into(appDb.expenses).insert(ExpensesCompanion.insert(
            vehicleId: firstId,
            category: 'toll',
            amountPaisa: 0,
            expenseDate: now,
          )),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      appDb.into(appDb.vehicles).insert(VehiclesCompanion.insert(
            regNo: 'dhk-33-4455',
          )),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      appDb.into(appDb.vehicles).insert(VehiclesCompanion.insert(
            regNo: 'DHK-44-5566',
            status: const Value('lost'),
          )),
      throwsA(isA<SqliteException>()),
    );

    await appDb.close();
  });

  test('v7 dirty triggers mark normal edits but not sync writes', () async {
    final appDb = AppDatabase(NativeDatabase.memory());
    final id = await appDb.into(appDb.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'DHK-77-8899'),
        );

    var row = await (appDb.select(appDb.vehicles)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    expect(row.syncId, isNotEmpty);
    expect(row.dirty, isTrue);

    final firstSync = DateTime.now();
    await (appDb.update(appDb.vehicles)..where((t) => t.id.equals(id))).write(
      VehiclesCompanion(
        dirty: const Value(false),
        syncedAt: Value(firstSync),
      ),
    );
    row = await (appDb.select(appDb.vehicles)..where((t) => t.id.equals(id)))
        .getSingle();
    expect(row.dirty, isFalse);

    // A normal edit leaves dirty=0 and the same synced_at, so the trigger
    // must put the row back in the push queue.
    await (appDb.update(appDb.vehicles)..where((t) => t.id.equals(id))).write(
      const VehiclesCompanion(regNo: Value('DHK-77-9900')),
    );
    row = await (appDb.select(appDb.vehicles)..where((t) => t.id.equals(id)))
        .getSingle();
    expect(row.dirty, isTrue);

    // Sync marking a row clean must not immediately re-dirty it.
    await (appDb.update(appDb.vehicles)..where((t) => t.id.equals(id))).write(
      VehiclesCompanion(
        dirty: const Value(false),
        syncedAt: Value(DateTime.now()),
      ),
    );
    row = await (appDb.select(appDb.vehicles)..where((t) => t.id.equals(id)))
        .getSingle();
    expect(row.dirty, isFalse);

    await appDb.close();
  });

  test('app_settings syncs only business settings and tracks edits', () async {
    final appDb = AppDatabase(NativeDatabase.memory());
    await appDb.into(appDb.appSettings).insert(
          AppSettingsCompanion.insert(
            key: 'business_name',
            value: 'Amar Transport',
          ),
        );

    var setting = await (appDb.select(appDb.appSettings)
          ..where((t) => t.key.equals('business_name')))
        .getSingle();
    expect(setting.dirty, isTrue);
    expect(setting.updatedAt, isNotNull);

    await (appDb.update(appDb.appSettings)
          ..where((t) => t.key.equals('business_name')))
        .write(const AppSettingsCompanion(value: Value('New Name')));
    setting = await (appDb.select(appDb.appSettings)
          ..where((t) => t.key.equals('business_name')))
        .getSingle();
    expect(setting.dirty, isTrue);
    expect(setting.value, 'New Name');

    await appDb.close();
  });
}
