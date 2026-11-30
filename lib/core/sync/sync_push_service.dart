import 'package:drift/drift.dart';

import '../db/database.dart';
import 'sync_remote.dart';

/// Raised when a local row cannot be expressed as a valid remote row.
class SyncPushException implements Exception {
  final String message;

  const SyncPushException(this.message);

  @override
  String toString() => 'SyncPushException: $message';
}

/// Pushes locally dirty rows to a [SyncRemote].
///
/// Tables are sent in [SyncEntity.pushOrder] so a child row's parent exists
/// before the child. Local integer foreign keys are translated to the parent
/// row's `sync_id`; the local `id` never leaves the device.
class SyncPushService {
  static const int defaultBatchSize = 100;
  static const int defaultMaxBatchesPerEntity = 50;

  /// Only business settings cross devices. Theme, language, app lock and
  /// notification preferences stay device-local.
  static const Set<String> syncedAppSettingKeys = {
    'business_name',
    'opening_cash_paisa',
  };

  final AppDatabase db;
  final SyncRemote remote;
  final int batchSize;
  final int maxBatchesPerEntity;

  SyncPushService({
    required this.db,
    required this.remote,
    this.batchSize = defaultBatchSize,
    this.maxBatchesPerEntity = defaultMaxBatchesPerEntity,
  })  : assert(batchSize > 0),
        assert(maxBatchesPerEntity > 0);

  /// Sends every dirty row and marks successfully sent rows clean.
  ///
  /// Returns the number of rows sent. A concurrent edit is protected by the
  /// mark-clean `updated_at` guard: if the row changed after it was read, it
  /// stays dirty for the next run.
  Future<int> pushAll() async {
    var pushed = 0;
    for (final entity in SyncEntity.pushOrder) {
      pushed += await _pushEntity(entity);
    }
    return pushed;
  }

  /// Number of rows waiting to be pushed, including business settings.
  Future<int> countPending() => SyncPendingCounter.count(db);

  Future<int> _pushEntity(SyncEntity entity) async {
    final cache = _SyncIdCache(db);
    var pushed = 0;

    for (var batch = 0; batch < maxBatchesPerEntity; batch++) {
      final rows = await _selectDirty(entity, cache);
      if (rows.isEmpty) break;

      await remote.upsert(
        entity,
        [for (final row in rows) row.payload],
      );
      pushed += rows.length;

      final marked = await _markClean(entity, rows, DateTime.now().toUtc());
      // A zero result means a concurrent edit kept every row dirty. Schedule
      // another run instead of looping on the same rows immediately.
      if (marked == 0) break;
    }

    return pushed;
  }

  Future<List<_DirtyRow>> _selectDirty(
    SyncEntity entity,
    _SyncIdCache cache,
  ) async {
    switch (entity) {
      case SyncEntity.vehicles:
        final rows = await (db.select(db.vehicles)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        return [
          for (final row in rows)
            _DirtyRow(
              id: row.id,
              updatedAt: row.updatedAt,
              syncId: row.syncId,
              payload: _vehicle(row),
            ),
        ];

      case SyncEntity.drivers:
        final rows = await (db.select(db.drivers)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        return [
          for (final row in rows)
            _DirtyRow(
              id: row.id,
              updatedAt: row.updatedAt,
              syncId: row.syncId,
              payload: _driver(row),
            ),
        ];

      case SyncEntity.customers:
        final rows = await (db.select(db.customers)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        return [
          for (final row in rows)
            _DirtyRow(
              id: row.id,
              updatedAt: row.updatedAt,
              syncId: row.syncId,
              payload: _customer(row),
            ),
        ];

      case SyncEntity.trips:
        final rows = await (db.select(db.trips)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.updatedAt,
            syncId: row.syncId,
            payload: await _trip(row, cache),
          ));
        }
        return result;

      case SyncEntity.customerPayments:
        final rows = await (db.select(db.customerPayments)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.updatedAt,
            syncId: row.syncId,
            payload: await _customerPayment(row, cache),
          ));
        }
        return result;

      case SyncEntity.expenses:
        final rows = await (db.select(db.expenses)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.updatedAt,
            syncId: row.syncId,
            payload: await _expense(row, cache),
          ));
        }
        return result;

      case SyncEntity.fuelRecords:
        final rows = await (db.select(db.fuelRecords)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.updatedAt,
            syncId: row.syncId,
            payload: await _fuelRecord(row, cache),
          ));
        }
        return result;

      case SyncEntity.driverTransactions:
        final rows = await (db.select(db.driverTransactions)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.updatedAt,
            syncId: row.syncId,
            payload: await _driverTransaction(row, cache),
          ));
        }
        return result;

      case SyncEntity.vehicleLoans:
        final rows = await (db.select(db.vehicleLoans)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.updatedAt,
            syncId: row.syncId,
            payload: await _vehicleLoan(row, cache),
          ));
        }
        return result;

      case SyncEntity.loanInstallments:
        final rows = await (db.select(db.loanInstallments)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.updatedAt,
            syncId: row.syncId,
            payload: await _loanInstallment(row, cache),
          ));
        }
        return result;

      case SyncEntity.appSettings:
        final rows = await (db.select(db.appSettings)
              ..where((t) =>
                  t.dirty.equals(true) & t.key.isIn(syncedAppSettingKeys))
              ..orderBy([(t) => OrderingTerm.asc(t.key)])
              ..limit(batchSize))
            .get();
        return [
          for (final row in rows)
            _DirtyRow(
              key: row.key,
              updatedAt: row.updatedAt,
              payload: _appSetting(row),
            ),
        ];

      case SyncEntity.auditLog:
        final rows = await (db.select(db.auditLog)
              ..where((t) => t.dirty.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(batchSize))
            .get();
        final result = <_DirtyRow>[];
        for (final row in rows) {
          result.add(_DirtyRow(
            id: row.id,
            updatedAt: row.timestamp,
            syncId: row.syncId,
            payload: _auditLog(row, await _rowSyncId(row)),
          ));
        }
        return result;
    }
  }

  Future<int> _markClean(
    SyncEntity entity,
    List<_DirtyRow> rows,
    DateTime syncedAt,
  ) async {
    var marked = 0;
    for (final row in rows) {
      final int changed;
      if (entity == SyncEntity.appSettings) {
        changed = await db.customUpdate(
          'UPDATE app_settings SET dirty = 0, synced_at = ? '
          'WHERE key = ? AND updated_at = ? AND dirty = 1',
          variables: [
            Variable.withDateTime(syncedAt),
            Variable<String>(row.key!),
            Variable.withDateTime(row.updatedAt),
          ],
        );
      } else if (entity == SyncEntity.auditLog) {
        changed = await db.customUpdate(
          'UPDATE audit_log SET dirty = 0, synced_at = ? '
          'WHERE id = ? AND sync_id = ? AND dirty = 1',
          variables: [
            Variable.withDateTime(syncedAt),
            Variable.withInt(row.id!),
            Variable<String>(row.syncId!),
          ],
        );
      } else {
        changed = await db.customUpdate(
          'UPDATE ${entity.table} SET dirty = 0, synced_at = ? '
          'WHERE id = ? AND updated_at = ? AND dirty = 1',
          variables: [
            Variable.withDateTime(syncedAt),
            Variable.withInt(row.id!),
            Variable.withDateTime(row.updatedAt),
          ],
        );
      }
      marked += changed;
    }
    return marked;
  }

  Future<String?> _rowSyncId(AuditLogData row) async {
    if (row.rowSyncId != null) return row.rowSyncId;
    if (!_businessTableNames.contains(row.targetTable)) return null;
    final result = await db.customSelect(
      'SELECT sync_id FROM ${row.targetTable} WHERE id = ?',
      variables: [Variable.withInt(row.rowId)],
    ).getSingleOrNull();
    return result?.read<String>('sync_id');
  }

  static const _businessTableNames = {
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
  };

  Map<String, dynamic> _vehicle(Vehicle row) => {
        'id': row.syncId,
        'reg_no': row.regNo,
        'type': row.type,
        'insurance_expiry': _iso(row.insuranceExpiry),
        'fitness_expiry': _iso(row.fitnessExpiry),
        'tax_expiry': _iso(row.taxExpiry),
        'status': row.status,
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Map<String, dynamic> _driver(Driver row) => {
        'id': row.syncId,
        'name': row.name,
        'phone': row.phone,
        'monthly_salary_paisa': row.monthlySalaryPaisa,
        'status': row.status,
        'joined_date': _iso(row.joinedDate),
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Map<String, dynamic> _customer(Customer row) => {
        'id': row.syncId,
        'name': row.name,
        'phone': row.phone,
        'opening_balance_paisa': row.openingBalancePaisa,
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Future<Map<String, dynamic>> _trip(
    Trip row,
    _SyncIdCache cache,
  ) async =>
      {
        'id': row.syncId,
        'vehicle_id': await cache.required('vehicles', row.vehicleId),
        'driver_id': await cache.required('drivers', row.driverId),
        'customer_id': row.customerId == null
            ? null
            : await cache.required('customers', row.customerId!),
        'custom_customer_name': row.customCustomerName,
        'trip_date': _iso(row.tripDate),
        'agreed_fare_paisa': row.agreedFarePaisa,
        'advance_paisa': row.advancePaisa,
        'refunded_paisa': row.refundedPaisa,
        'refund_date': _iso(row.refundDate),
        'start_odo': row.startOdo,
        'end_odo': row.endOdo,
        'distance_km': row.distanceKm,
        'status': row.status,
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Future<Map<String, dynamic>> _customerPayment(
    CustomerPayment row,
    _SyncIdCache cache,
  ) async =>
      {
        'id': row.syncId,
        'trip_id': await cache.required('trips', row.tripId),
        'customer_id': row.customerId == null
            ? null
            : await cache.required('customers', row.customerId!),
        'amount_paisa': row.amountPaisa,
        'payment_date': _iso(row.paymentDate),
        'note': row.note,
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Future<Map<String, dynamic>> _expense(
    Expense row,
    _SyncIdCache cache,
  ) async =>
      {
        'id': row.syncId,
        'vehicle_id': await cache.required('vehicles', row.vehicleId),
        'trip_id': row.tripId == null
            ? null
            : await cache.required('trips', row.tripId!),
        'category': row.category,
        'amount_paisa': row.amountPaisa,
        'expense_date': _iso(row.expenseDate),
        'note': row.note,
        'photo_object_path': row.photoObjectPath,
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Future<Map<String, dynamic>> _fuelRecord(
    FuelRecord row,
    _SyncIdCache cache,
  ) async =>
      {
        'id': row.syncId,
        'vehicle_id': await cache.required('vehicles', row.vehicleId),
        'expense_id': await cache.required('expenses', row.expenseId),
        'litres_centi': row.litresCenti,
        'rate_per_litre_paisa': row.ratePerLitrePaisa,
        'odometer': row.odometer,
        'fuel_date': _iso(row.fuelDate),
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Future<Map<String, dynamic>> _driverTransaction(
    DriverTransaction row,
    _SyncIdCache cache,
  ) async =>
      {
        'id': row.syncId,
        'driver_id': await cache.required('drivers', row.driverId),
        'type': row.type,
        'amount_paisa': row.amountPaisa,
        'transaction_date': _iso(row.transactionDate),
        'note': row.note,
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Future<Map<String, dynamic>> _vehicleLoan(
    VehicleLoan row,
    _SyncIdCache cache,
  ) async =>
      {
        'id': row.syncId,
        'vehicle_id': await cache.required('vehicles', row.vehicleId),
        'principal_paisa': row.principalPaisa,
        'annual_interest_rate_bps': row.annualInterestRateBps,
        'start_date': _iso(row.startDate),
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Future<Map<String, dynamic>> _loanInstallment(
    LoanInstallment row,
    _SyncIdCache cache,
  ) async =>
      {
        'id': row.syncId,
        'loan_id': await cache.required('vehicle_loans', row.loanId),
        'installment_date': _iso(row.installmentDate),
        'total_paid_paisa': row.totalPaidPaisa,
        'principal_portion_paisa': row.principalPortionPaisa,
        'interest_portion_paisa': row.interestPortionPaisa,
        'note': row.note,
        'created_at': _iso(row.createdAt),
        'updated_at': _iso(row.updatedAt),
        'deleted_at': _iso(row.deletedAt),
      };

  Map<String, dynamic> _appSetting(AppSetting row) => {
        'key': row.key,
        'value': row.value,
        'updated_at': _iso(row.updatedAt),
      };

  Map<String, dynamic> _auditLog(AuditLogData row, String? rowSyncId) => {
        'id': row.syncId,
        'target_table': row.targetTable,
        'row_sync_id': rowSyncId,
        'field_name': row.fieldName,
        'old_value': row.oldValue,
        'new_value': row.newValue,
        'action': row.action,
        'occurred_at': _iso(row.timestamp),
        'user_note': row.userNote,
        'updated_at': _iso(row.timestamp),
      };

  static String? _iso(DateTime? value) => value?.toUtc().toIso8601String();
}

/// Counts dirty rows without needing a remote connection.
class SyncPendingCounter {
  static Future<int> count(AppDatabase db) async {
    final businessTables = SyncEntity.pushOrder
        .where((entity) => entity != SyncEntity.appSettings)
        .map((entity) => 'SELECT COUNT(*) AS c FROM ${entity.table} '
            'WHERE dirty = 1')
        .join(' UNION ALL ');
    final business = await db
        .customSelect(
          'SELECT COALESCE(SUM(c), 0) AS c FROM ($businessTables)',
        )
        .getSingle();

    final keys = SyncPushService.syncedAppSettingKeys.toList();
    final placeholders = List.filled(keys.length, '?').join(', ');
    final settings = await db.customSelect(
      'SELECT COUNT(*) AS c FROM app_settings '
      'WHERE dirty = 1 AND key IN ($placeholders)',
      variables: [for (final key in keys) Variable<String>(key)],
    ).getSingle();

    return business.read<int>('c') + settings.read<int>('c');
  }
}

class _DirtyRow {
  final int? id;
  final String? key;
  final DateTime updatedAt;
  final String? syncId;
  final Map<String, dynamic> payload;

  const _DirtyRow({
    this.id,
    this.key,
    required this.updatedAt,
    this.syncId,
    required this.payload,
  });
}

class _SyncIdCache {
  final AppDatabase db;
  final Map<String, Map<int, String>> _cache = {};

  _SyncIdCache(this.db);

  Future<String> required(String table, int id) async {
    final syncId = await resolve(table, id);
    if (syncId == null) {
      throw SyncPushException('Missing sync_id for $table/$id');
    }
    return syncId;
  }

  Future<String?> resolve(String table, int id) async {
    final tableCache = _cache.putIfAbsent(table, () => {});
    final cached = tableCache[id];
    if (cached != null) return cached;

    final row = await db.customSelect(
      'SELECT sync_id FROM $table WHERE id = ?',
      variables: [Variable.withInt(id)],
    ).getSingleOrNull();
    final syncId = row?.read<String>('sync_id');
    if (syncId != null) tableCache[id] = syncId;
    return syncId;
  }
}
