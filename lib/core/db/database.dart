import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'tables/vehicles.dart';
import 'tables/drivers.dart';
import 'tables/customers.dart';
import 'tables/trips.dart';
import 'tables/customer_payments.dart';
import 'tables/expenses.dart';
import 'tables/fuel_records.dart';
import 'tables/driver_transactions.dart';
import 'tables/vehicle_loans.dart';
import 'tables/loan_installments.dart';
import 'tables/audit_log.dart';
import 'tables/app_settings.dart';

part 'database.g.dart';

@DriftDatabase(tables: [
  Vehicles,
  Drivers,
  Customers,
  Trips,
  CustomerPayments,
  Expenses,
  FuelRecords,
  DriverTransactions,
  VehicleLoans,
  LoanInstallments,
  AuditLog,
  AppSettings,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? e]) : super(e ?? _openConnection());

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexes();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            // v1 -> v2 made customer_id nullable on payments.
            await m.alterTable(TableMigration(customerPayments));
          }
          if (from < 3) {
            // v2 -> v3: nullable odometers, explicit distance, refund columns.
            // A v1 DB has no custom_customer_name; a v2 DB does. Only
            // declare it new (and therefore NULL) when the source lacks it.
            final tripCols =
                await customSelect('PRAGMA table_info(trips)').get();
            final hasCustomName = tripCols
                .any((row) => row.data['name'] == 'custom_customer_name');
            await m.alterTable(TableMigration(
              trips,
              newColumns: [
                trips.distanceKm,
                trips.refundedPaisa,
                trips.refundDate,
                if (!hasCustomName) trips.customCustomerName,
              ],
              columnTransformer: hasCustomName
                  ? const {}
                  : {
                      trips.customCustomerName:
                          const CustomExpression<String>('NULL'),
                    },
            ));
            // Old builds stored the trip distance in end_odo and a placeholder 0
            // in start_odo. Preserve that distance, then drop the fake readings.
            await customStatement(
              'UPDATE trips SET distance_km = CASE '
              'WHEN end_odo IS NULL THEN NULL '
              'WHEN start_odo IS NULL OR start_odo = 0 THEN end_odo '
              'ELSE end_odo - start_odo END '
              'WHERE distance_km IS NULL',
            );
            await customStatement(
              'UPDATE trips SET start_odo = NULL, end_odo = NULL '
              'WHERE start_odo = 0',
            );
            // Fuel odometer/checks are handled by the v5 rebuild; keeping the
            // current table definition out of older steps lets migrations
            // remain historical as the schema evolves.
            await _createIndexes();
          }
          if (from < 4) {
            // v3 -> v4: value and enum checks on every financial table.
            // Rebuilding each table preserves rows; indexes are recreated
            // below because SQLite drops them with the old table.
            final tables = <TableInfo<Table, dynamic>>[
              vehicles,
              drivers,
              customerPayments,
              expenses,
              driverTransactions,
              vehicleLoans,
              loanInstallments,
            ];
            for (final table in tables) {
              await m.alterTable(TableMigration(table));
            }
            await _createIndexes();
          }
          if (from < 5) {
            // v4 -> v5: store litres as integer hundredths (F8). The old
            // REAL column is dropped by the table rebuild.
            await m.alterTable(TableMigration(
              fuelRecords,
              newColumns: [fuelRecords.litresCenti],
              columnTransformer: {
                fuelRecords.litresCenti: const CustomExpression<int>(
                    'CAST(ROUND(litres * 100) AS INTEGER)'),
                fuelRecords.odometer:
                    const CustomExpression<int>('NULLIF(odometer, 0)'),
              },
            ));
            await _createIndexes();
          }
          if (from < 6) {
            // v5 -> v6: separate storage object path from the local cache path.
            await m.alterTable(TableMigration(
              expenses,
              newColumns: [expenses.photoObjectPath],
            ));
            await _createIndexes();
          }
        },
      );

  Future<void> _createIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_vehicles_status ON vehicles(status)',
      'CREATE INDEX IF NOT EXISTS idx_vehicles_insurance_expiry ON vehicles(insurance_expiry)',
      'CREATE INDEX IF NOT EXISTS idx_drivers_status ON drivers(status)',
      'CREATE INDEX IF NOT EXISTS idx_customers_name ON customers(name)',
      'CREATE INDEX IF NOT EXISTS idx_trips_vehicle_date ON trips(vehicle_id, trip_date)',
      'CREATE INDEX IF NOT EXISTS idx_trips_customer_date ON trips(customer_id, trip_date)',
      'CREATE INDEX IF NOT EXISTS idx_trips_driver_date ON trips(driver_id, trip_date)',
      'CREATE INDEX IF NOT EXISTS idx_trips_status_date ON trips(status, trip_date)',
      'CREATE INDEX IF NOT EXISTS idx_customer_payments_trip ON customer_payments(trip_id)',
      'CREATE INDEX IF NOT EXISTS idx_customer_payments_customer_date ON customer_payments(customer_id, payment_date)',
      'CREATE INDEX IF NOT EXISTS idx_expenses_vehicle_date ON expenses(vehicle_id, expense_date)',
      'CREATE INDEX IF NOT EXISTS idx_expenses_trip ON expenses(trip_id)',
      'CREATE INDEX IF NOT EXISTS idx_expenses_category_date ON expenses(category, expense_date)',
      'CREATE INDEX IF NOT EXISTS idx_fuel_vehicle_date ON fuel_records(vehicle_id, fuel_date)',
      'CREATE INDEX IF NOT EXISTS idx_driver_transactions_driver_type_date ON driver_transactions(driver_id, type, transaction_date)',
      'CREATE INDEX IF NOT EXISTS idx_vehicle_loans_vehicle ON vehicle_loans(vehicle_id)',
      'CREATE INDEX IF NOT EXISTS idx_loan_installments_loan_date ON loan_installments(loan_id, installment_date)',
      'CREATE INDEX IF NOT EXISTS idx_audit_table_row ON audit_log(table_name, row_id)',
    ];
    for (final statement in statements) {
      await customStatement(statement);
    }
    // F4: one active vehicle per registration, case-insensitive. Old installs
    // may already contain duplicates; keep working and let the DAO reject new
    // ones instead of aborting the whole migration.
    try {
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_vehicles_reg_no_unique '
        'ON vehicles(lower(reg_no)) WHERE deleted_at IS NULL',
      );
    } catch (_) {
      // Duplicates exist; DAO validation still prevents new duplicates.
    }
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'amar_transport_hisab.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

final auditServiceProvider = Provider<AuditService>((ref) {
  final db = ref.watch(databaseProvider);
  return AuditService(db);
});

extension ValueExtension<T> on Value<T> {
  T? get valueOrNull => present ? value : null;
}
