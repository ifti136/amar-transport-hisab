import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:uuid/uuid.dart';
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
import 'tables/sync_meta.dart';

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
  SyncMeta,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? e]) : super(e ?? _openConnection());

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexes();
          await _createSyncIndexes();
          await _createDirtyTriggers();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            // v1 -> v2 made customer_id nullable on payments. Newer columns
            // are introduced here as well so historical rebuilds never try to
            // copy a column the old table does not have.
            final sync =
                await _syncColumnsFor(customerPayments, 'customer_payments');
            await m.alterTable(TableMigration(
              customerPayments,
              newColumns: sync.columns,
              columnTransformer: sync.transformers,
            ));
          }
          if (from < 3) {
            // v2 -> v3: nullable odometers, explicit distance, refund columns.
            // A v1 DB has no custom_customer_name; a v2 DB does. Only
            // declare it new (and therefore NULL) when the source lacks it.
            final tripCols =
                await customSelect('PRAGMA table_info(trips)').get();
            final hasCustomName = tripCols
                .any((row) => row.data['name'] == 'custom_customer_name');
            final sync = await _syncColumnsFor(trips, 'trips');
            await m.alterTable(TableMigration(
              trips,
              newColumns: [
                trips.distanceKm,
                trips.refundedPaisa,
                trips.refundDate,
                if (!hasCustomName) trips.customCustomerName,
                ...sync.columns,
              ],
              columnTransformer: {
                ...sync.transformers,
                if (!hasCustomName)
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
            final tables = <String, TableInfo<Table, dynamic>>{
              'vehicles': vehicles,
              'drivers': drivers,
              'customer_payments': customerPayments,
              'expenses': expenses,
              'driver_transactions': driverTransactions,
              'vehicle_loans': vehicleLoans,
              'loan_installments': loanInstallments,
            };
            for (final entry in tables.entries) {
              final sync = await _syncColumnsFor(entry.value, entry.key);
              await m.alterTable(TableMigration(
                entry.value,
                newColumns: sync.columns,
                columnTransformer: sync.transformers,
              ));
            }
            await _createIndexes();
          }
          if (from < 5) {
            // v4 -> v5: store litres as integer hundredths (F8). The old
            // REAL column is dropped by the table rebuild.
            final sync = await _syncColumnsFor(fuelRecords, 'fuel_records');
            await m.alterTable(TableMigration(
              fuelRecords,
              newColumns: [fuelRecords.litresCenti, ...sync.columns],
              columnTransformer: {
                ...sync.transformers,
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
            final sync = await _syncColumnsFor(expenses, 'expenses');
            await m.alterTable(TableMigration(
              expenses,
              newColumns: [expenses.photoObjectPath, ...sync.columns],
              columnTransformer: sync.transformers,
            ));
            await _createIndexes();
          }
          if (from < 7) {
            // v6 -> v7: sync identity and dirty tracking. Additive rebuilds
            // preserve every existing row; UUIDs are backfilled afterwards.
            await _migrateToV7(m);
            await _createIndexes();
            await _createSyncIndexes();
            await _createDirtyTriggers();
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

  static const _syncedTableNames = [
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
  ];

  static const _dirtyTableNames = [..._syncedTableNames, 'app_settings'];

  Future<void> _migrateToV7(Migrator m) async {
    // sync_meta is local-only bookkeeping; create it idempotently.
    await customStatement(
      'CREATE TABLE IF NOT EXISTS "sync_meta" ("key" TEXT NOT NULL, '
      '"value" TEXT NOT NULL, PRIMARY KEY ("key"))',
    );

    await _addSyncColumns(m, vehicles, 'vehicles');
    await _addSyncColumns(m, drivers, 'drivers');
    await _addSyncColumns(m, customers, 'customers');
    await _addSyncColumns(m, trips, 'trips');
    await _addSyncColumns(m, customerPayments, 'customer_payments');
    await _addSyncColumns(m, expenses, 'expenses');
    await _addSyncColumns(m, fuelRecords, 'fuel_records');
    await _addSyncColumns(m, driverTransactions, 'driver_transactions');
    await _addSyncColumns(m, vehicleLoans, 'vehicle_loans');
    await _addSyncColumns(m, loanInstallments, 'loan_installments');
    await _addSyncColumns(
      m,
      auditLog,
      'audit_log',
      extraColumns: [auditLog.rowSyncId],
    );

    if (!await _hasColumn('app_settings', 'dirty')) {
      await m.alterTable(TableMigration(
        appSettings,
        newColumns: [appSettings.dirty, appSettings.syncedAt],
        columnTransformer: {
          appSettings.dirty: const CustomExpression<bool>('1'),
        },
      ));
    }
    // Backfill a real UUID for every existing row. The rebuild above uses a
    // unique placeholder so the NOT NULL column can be copied, then Dart
    // replaces it with a v4 UUID.
    for (final table in _syncedTableNames) {
      final rows = await customSelect('SELECT id FROM $table').get();
      for (final row in rows) {
        final id = row.read<int>('id');
        await customUpdate(
          "UPDATE $table SET sync_id = ? "
          "WHERE id = ? AND (sync_id IS NULL OR sync_id LIKE 'legacy-%')",
          variables: [
            Variable<String>(const Uuid().v4()),
            Variable.withInt(id)
          ],
        );
      }
    }

    // Point existing audit history at the new cross-device row identities.
    for (final table in _syncedTableNames) {
      if (table == 'audit_log') continue;
      await customUpdate(
        'UPDATE audit_log SET row_sync_id = '
        '(SELECT sync_id FROM $table WHERE $table.id = audit_log.row_id) '
        'WHERE row_sync_id IS NULL AND table_name = ?',
        variables: [Variable<String>(table)],
      );
    }
  }

  Future<
      ({
        List<GeneratedColumn> columns,
        Map<GeneratedColumn, Expression> transformers
      })> _syncColumnsFor(
    TableInfo<Table, dynamic> table,
    String tableName,
  ) async {
    if (await _hasColumn(tableName, 'sync_id')) {
      return (
        columns: <GeneratedColumn>[],
        transformers: <GeneratedColumn, Expression>{},
      );
    }
    GeneratedColumn column(String name) =>
        table.$columns.firstWhere((c) => c.$name == name);
    final syncId = column('sync_id');
    return (
      columns: [syncId, column('dirty'), column('synced_at')],
      transformers: {
        syncId: const CustomExpression<String>("'legacy-' || id"),
        column('dirty'): const CustomExpression<bool>('1'),
      },
    );
  }

  Future<void> _addSyncColumns(
    Migrator m,
    TableInfo<Table, dynamic> table,
    String tableName, {
    List<GeneratedColumn> extraColumns = const [],
  }) async {
    final sync = await _syncColumnsFor(table, tableName);
    if (sync.columns.isEmpty) return;
    await m.alterTable(TableMigration(
      table,
      newColumns: [...sync.columns, ...extraColumns],
      columnTransformer: sync.transformers,
    ));
  }

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return rows.any((row) => row.data['name'] == column);
  }

  Future<void> _createSyncIndexes() async {
    for (final table in _syncedTableNames) {
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_${table}_sync_id '
        'ON $table(sync_id)',
      );
    }
    for (final table in _dirtyTableNames) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_${table}_dirty '
        'ON $table(dirty) WHERE dirty = 1',
      );
    }
  }

  Future<void> _createDirtyTriggers() async {
    // Mark a row dirty when a normal edit changes it. A clean row stays clean
    // when sync itself marks it clean (dirty 1 -> 0) or applies a pulled row
    // (dirty 0 -> 0 with a bumped synced_at). Inserts rely on the SQL default
    // dirty = 1; there is no insert trigger.
    for (final table in _syncedTableNames) {
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS trg_${table}_dirty
        AFTER UPDATE ON $table
        FOR EACH ROW
        WHEN NEW.dirty = OLD.dirty AND NEW.dirty = 0
          AND NEW.synced_at IS OLD.synced_at
        BEGIN
          UPDATE $table SET dirty = 1 WHERE id = NEW.id;
        END
      ''');
    }
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_app_settings_dirty
      AFTER UPDATE ON app_settings
      FOR EACH ROW
      WHEN NEW.dirty = OLD.dirty AND NEW.dirty = 0
        AND NEW.synced_at IS OLD.synced_at
      BEGIN
        UPDATE app_settings SET dirty = 1 WHERE key = NEW.key;
      END
    ''');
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
