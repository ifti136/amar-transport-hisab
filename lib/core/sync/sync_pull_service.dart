import 'package:drift/drift.dart';

import '../db/database.dart';
import 'sync_meta_store.dart';
import 'sync_push_service.dart';
import 'sync_remote.dart';

/// Raised when a remote row cannot be written into the local schema.
class SyncPullException implements Exception {
  final String message;

  const SyncPullException(this.message);

  @override
  String toString() => 'SyncPullException: $message';
}

class SyncPullResult {
  final int applied;
  final int skipped;
  final int tombstones;

  const SyncPullResult({
    this.applied = 0,
    this.skipped = 0,
    this.tombstones = 0,
  });

  SyncPullResult operator +(SyncPullResult other) => SyncPullResult(
        applied: applied + other.applied,
        skipped: skipped + other.skipped,
        tombstones: tombstones + other.tombstones,
      );

  @override
  String toString() => 'SyncPullResult(applied: $applied, skipped: $skipped, '
      'tombstones: $tombstones)';
}

/// Pulls remote rows into the local database.
///
/// Normal pulls are last-write-wins by `updated_at`; a local dirty row with an
/// equal or newer timestamp is left for the push engine. First-connect
/// replacement uses [replaceLocalWithRemote], which deletes local business rows
/// first and then inserts the cloud copy inside one transaction.
class SyncPullService {
  static const int defaultLimit = 500;
  static const int defaultMaxPagesPerEntity = 20;

  final AppDatabase db;
  final SyncRemote remote;
  final SyncMetaStore meta;
  final int limit;
  final int maxPagesPerEntity;

  SyncPullService({
    required this.db,
    required this.remote,
    required this.meta,
    this.limit = defaultLimit,
    this.maxPagesPerEntity = defaultMaxPagesPerEntity,
  })  : assert(limit > 0 && limit <= 1000),
        assert(maxPagesPerEntity > 0);

  /// Pulls every entity, oldest first, and advances each entity's cursor.
  Future<SyncPullResult> pullAll() async {
    var total = const SyncPullResult();

    for (final entity in SyncEntity.pullOrder) {
      final cursor = await meta.readCursor(entity);
      final rows = await _fetchPages(entity, since: cursor);
      if (rows.isEmpty) continue;

      final cache = _LocalIdCache(db);
      final result = await db.transaction(
        () => _applyRows(entity, rows, cache, forceRemote: false),
      );
      total += result;

      final newest = _maxUpdated(rows);
      if (newest != null) await meta.writeCursor(entity, newest);
    }

    return total;
  }

  /// Replaces this device's business books with the cloud copy.
  ///
  /// The remote rows are fetched first, so a network failure leaves local data
  /// untouched. The delete-and-insert runs in one transaction. Device-local
  /// settings are kept; synced business settings are replaced with the cloud.
  Future<SyncPullResult> replaceLocalWithRemote() async {
    final fetched = <SyncEntity, List<Map<String, dynamic>>>{};
    for (final entity in SyncEntity.pullOrder) {
      fetched[entity] = await _fetchPages(entity, since: null);
    }

    final result = await db.transaction(() async {
      await _deleteLocalForReplacement();
      final cache = _LocalIdCache(db);
      var total = const SyncPullResult();
      for (final entity in SyncEntity.pullOrder) {
        total += await _applyRows(
          entity,
          fetched[entity]!,
          cache,
          forceRemote: true,
        );
      }
      return total;
    });

    for (final entity in SyncEntity.pullOrder) {
      await meta.writeCursor(entity, _maxUpdated(fetched[entity]!));
    }

    return result;
  }

  Future<List<Map<String, dynamic>>> _fetchPages(
    SyncEntity entity, {
    DateTime? since,
  }) async {
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};
    var cursor = since;
    var reachedEnd = false;

    for (var page = 0; page < maxPagesPerEntity; page++) {
      final rows = await remote.fetchUpdated(
        entity,
        since: cursor,
        limit: limit,
      );
      if (rows.isEmpty) {
        reachedEnd = true;
        break;
      }

      var added = 0;
      for (final row in rows) {
        if (seen.add(_rowIdentity(entity, row))) {
          out.add(row);
          added++;
        }
      }

      if (rows.length < limit) {
        reachedEnd = true;
        break;
      }
      final last = _cursorUpdatedAt(rows.last);
      if (last == null) {
        reachedEnd = true;
        break;
      }
      // An inclusive `since` returns the boundary row again. If a whole page
      // stays on that timestamp, more rows may share it and there is no
      // tie-breaker to page safely; abort instead of silently truncating.
      if (cursor != null && !last.isAfter(cursor)) {
        throw SyncPullException(
          'More than $limit ${entity.table} rows share cursor $cursor',
        );
      }
      cursor = last;
      if (added == 0) {
        reachedEnd = true;
        break;
      }
    }

    if (!reachedEnd) {
      throw SyncPullException(
        '${entity.table} pull exceeded ${maxPagesPerEntity * limit} rows',
      );
    }

    return out;
  }

  Future<SyncPullResult> _applyRows(
    SyncEntity entity,
    List<Map<String, dynamic>> rows,
    _LocalIdCache cache, {
    required bool forceRemote,
  }) async {
    var applied = 0;
    var skipped = 0;
    var tombstones = 0;

    for (final row in rows) {
      final changed = switch (entity) {
        SyncEntity.vehicles => await _applyVehicle(row, cache, forceRemote),
        SyncEntity.drivers => await _applyDriver(row, cache, forceRemote),
        SyncEntity.customers => await _applyCustomer(row, cache, forceRemote),
        SyncEntity.trips => await _applyTrip(row, cache, forceRemote),
        SyncEntity.customerPayments =>
          await _applyCustomerPayment(row, cache, forceRemote),
        SyncEntity.expenses => await _applyExpense(row, cache, forceRemote),
        SyncEntity.fuelRecords => await _applyFuel(row, cache, forceRemote),
        SyncEntity.driverTransactions =>
          await _applyDriverTransaction(row, cache, forceRemote),
        SyncEntity.vehicleLoans => await _applyLoan(row, cache, forceRemote),
        SyncEntity.loanInstallments =>
          await _applyInstallment(row, cache, forceRemote),
        SyncEntity.appSettings => await _applySetting(row, forceRemote),
        SyncEntity.auditLog => await _applyAudit(row, cache),
      };

      if (changed) {
        applied++;
        if (entity != SyncEntity.appSettings &&
            entity != SyncEntity.auditLog &&
            row['deleted_at'] != null) {
          tombstones++;
        }
      } else {
        skipped++;
      }
    }

    return SyncPullResult(
      applied: applied,
      skipped: skipped,
      tombstones: tombstones,
    );
  }

  Future<void> _deleteLocalForReplacement() async {
    // Children first. Audit has no FK but is replaced with the cloud history.
    await db.delete(db.auditLog).go();
    await db.delete(db.loanInstallments).go();
    await db.delete(db.vehicleLoans).go();
    await db.delete(db.fuelRecords).go();
    await db.delete(db.expenses).go();
    await db.delete(db.customerPayments).go();
    await db.delete(db.trips).go();
    await db.delete(db.driverTransactions).go();
    await db.delete(db.customers).go();
    await db.delete(db.drivers).go();
    await db.delete(db.vehicles).go();
    await (db.delete(db.appSettings)
          ..where((t) => t.key.isIn(SyncPushService.syncedAppSettingKeys)))
        .go();
  }

  Future<bool> _applyVehicle(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.vehicles)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('vehicles', syncId, existing.id);
      return false;
    }

    final companion = VehiclesCompanion(
      regNo: Value(_string(row['reg_no'])),
      type: Value(_string(row['type'], fallback: 'Covered Van')),
      insuranceExpiry: Value(_dateOrNull(row['insurance_expiry'])),
      fitnessExpiry: Value(_dateOrNull(row['fitness_expiry'])),
      taxExpiry: Value(_dateOrNull(row['tax_expiry'])),
      status: Value(_string(row['status'], fallback: 'active')),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.vehicles).insert(companion);
      cache.put('vehicles', syncId, id);
    } else {
      await (db.update(db.vehicles)..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('vehicles', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyDriver(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.drivers)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('drivers', syncId, existing.id);
      return false;
    }

    final companion = DriversCompanion(
      name: Value(_string(row['name'])),
      phone: Value(_stringOrNull(row['phone'])),
      monthlySalaryPaisa: Value(_int(row['monthly_salary_paisa'])),
      status: Value(_string(row['status'], fallback: 'active')),
      joinedDate: Value(_date(row['joined_date'], fallback: updatedAt)),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.drivers).insert(companion);
      cache.put('drivers', syncId, id);
    } else {
      await (db.update(db.drivers)..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('drivers', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyCustomer(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.customers)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('customers', syncId, existing.id);
      return false;
    }

    final companion = CustomersCompanion(
      name: Value(_string(row['name'])),
      phone: Value(_stringOrNull(row['phone'])),
      openingBalancePaisa: Value(_int(row['opening_balance_paisa'])),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.customers).insert(companion);
      cache.put('customers', syncId, id);
    } else {
      await (db.update(db.customers)..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('customers', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyTrip(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.trips)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('trips', syncId, existing.id);
      return false;
    }

    final companion = TripsCompanion(
      vehicleId: Value(
        await cache.required('vehicles', _requiredString(row, 'vehicle_id')),
      ),
      driverId: Value(
        await cache.required('drivers', _requiredString(row, 'driver_id')),
      ),
      customerId: Value(
        await cache.optional('customers', _stringOrNull(row['customer_id'])),
      ),
      customCustomerName: Value(_stringOrNull(row['custom_customer_name'])),
      tripDate: Value(_date(row['trip_date'], fallback: updatedAt)),
      agreedFarePaisa: Value(_int(row['agreed_fare_paisa'])),
      advancePaisa: Value(_int(row['advance_paisa'])),
      refundedPaisa: Value(_int(row['refunded_paisa'])),
      refundDate: Value(_dateOrNull(row['refund_date'])),
      startOdo: Value(_intOrNull(row['start_odo'])),
      endOdo: Value(_intOrNull(row['end_odo'])),
      distanceKm: Value(_intOrNull(row['distance_km'])),
      status: Value(_string(row['status'], fallback: 'pending')),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.trips).insert(companion);
      cache.put('trips', syncId, id);
    } else {
      await (db.update(db.trips)..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('trips', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyCustomerPayment(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.customerPayments)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('customer_payments', syncId, existing.id);
      return false;
    }

    final companion = CustomerPaymentsCompanion(
      tripId: Value(
        await cache.required('trips', _requiredString(row, 'trip_id')),
      ),
      customerId: Value(
        await cache.optional('customers', _stringOrNull(row['customer_id'])),
      ),
      amountPaisa: Value(_int(row['amount_paisa'])),
      paymentDate: Value(_date(row['payment_date'], fallback: updatedAt)),
      note: Value(_stringOrNull(row['note'])),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.customerPayments).insert(companion);
      cache.put('customer_payments', syncId, id);
    } else {
      await (db.update(db.customerPayments)
            ..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('customer_payments', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyExpense(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.expenses)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('expenses', syncId, existing.id);
      return false;
    }

    final objectPath = _stringOrNull(row['photo_object_path']);
    final keepLocalPhotoPath =
        existing != null && existing.photoObjectPath == objectPath;
    final companion = ExpensesCompanion(
      vehicleId: Value(
        await cache.required('vehicles', _requiredString(row, 'vehicle_id')),
      ),
      tripId: Value(
        await cache.optional('trips', _stringOrNull(row['trip_id'])),
      ),
      category: Value(_string(row['category'])),
      amountPaisa: Value(_int(row['amount_paisa'])),
      expenseDate: Value(_date(row['expense_date'], fallback: updatedAt)),
      note: Value(_stringOrNull(row['note'])),
      photoPath: Value(keepLocalPhotoPath ? existing.photoPath : null),
      photoObjectPath: Value(objectPath),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.expenses).insert(companion);
      cache.put('expenses', syncId, id);
    } else {
      await (db.update(db.expenses)..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('expenses', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyFuel(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.fuelRecords)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('fuel_records', syncId, existing.id);
      return false;
    }

    final companion = FuelRecordsCompanion(
      vehicleId: Value(
        await cache.required('vehicles', _requiredString(row, 'vehicle_id')),
      ),
      expenseId: Value(
        await cache.required('expenses', _requiredString(row, 'expense_id')),
      ),
      litresCenti: Value(_int(row['litres_centi'])),
      ratePerLitrePaisa: Value(_int(row['rate_per_litre_paisa'])),
      odometer: Value(_intOrNull(row['odometer'])),
      fuelDate: Value(_date(row['fuel_date'], fallback: updatedAt)),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.fuelRecords).insert(companion);
      cache.put('fuel_records', syncId, id);
    } else {
      await (db.update(db.fuelRecords)..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('fuel_records', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyDriverTransaction(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.driverTransactions)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('driver_transactions', syncId, existing.id);
      return false;
    }

    final companion = DriverTransactionsCompanion(
      driverId: Value(
        await cache.required('drivers', _requiredString(row, 'driver_id')),
      ),
      type: Value(_string(row['type'])),
      amountPaisa: Value(_int(row['amount_paisa'])),
      transactionDate: Value(
        _date(row['transaction_date'], fallback: updatedAt),
      ),
      note: Value(_stringOrNull(row['note'])),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.driverTransactions).insert(companion);
      cache.put('driver_transactions', syncId, id);
    } else {
      await (db.update(db.driverTransactions)
            ..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('driver_transactions', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyLoan(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.vehicleLoans)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('vehicle_loans', syncId, existing.id);
      return false;
    }

    final companion = VehicleLoansCompanion(
      vehicleId: Value(
        await cache.required('vehicles', _requiredString(row, 'vehicle_id')),
      ),
      principalPaisa: Value(_int(row['principal_paisa'])),
      annualInterestRateBps: Value(_int(row['annual_interest_rate_bps'])),
      startDate: Value(_date(row['start_date'], fallback: updatedAt)),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.vehicleLoans).insert(companion);
      cache.put('vehicle_loans', syncId, id);
    } else {
      await (db.update(db.vehicleLoans)..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('vehicle_loans', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applyInstallment(
    Map<String, dynamic> row,
    _LocalIdCache cache,
    bool forceRemote,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.loanInstallments)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    final updatedAt = _updatedAt(row) ?? _now();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      cache.put('loan_installments', syncId, existing.id);
      return false;
    }

    final companion = LoanInstallmentsCompanion(
      loanId: Value(
        await cache.required('vehicle_loans', _requiredString(row, 'loan_id')),
      ),
      installmentDate: Value(
        _date(row['installment_date'], fallback: updatedAt),
      ),
      totalPaidPaisa: Value(_int(row['total_paid_paisa'])),
      principalPortionPaisa: Value(_int(row['principal_portion_paisa'])),
      interestPortionPaisa: Value(_int(row['interest_portion_paisa'])),
      note: Value(_stringOrNull(row['note'])),
      createdAt: Value(_dateOrNull(row['created_at']) ?? updatedAt),
      updatedAt: Value(updatedAt),
      deletedAt: Value(_dateOrNull(row['deleted_at'])),
      syncId: Value(syncId),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      final id = await db.into(db.loanInstallments).insert(companion);
      cache.put('loan_installments', syncId, id);
    } else {
      await (db.update(db.loanInstallments)
            ..where((t) => t.id.equals(existing.id)))
          .write(companion);
      cache.put('loan_installments', syncId, existing.id);
    }
    return true;
  }

  Future<bool> _applySetting(
    Map<String, dynamic> row,
    bool forceRemote,
  ) async {
    final key = _string(row['key']);
    if (!SyncPushService.syncedAppSettingKeys.contains(key)) return false;
    final updatedAt = _updatedAt(row) ?? _now();
    final existing = await (db.select(db.appSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    if (existing != null &&
        !_shouldApply(
          localUpdatedAt: existing.updatedAt,
          localDirty: existing.dirty,
          remoteUpdatedAt: updatedAt,
          forceRemote: forceRemote,
        )) {
      return false;
    }

    final companion = AppSettingsCompanion(
      value: Value(_string(row['value'])),
      updatedAt: Value(updatedAt),
      dirty: const Value(false),
      syncedAt: Value(_syncedAt(existing?.syncedAt)),
    );

    if (existing == null) {
      await db.into(db.appSettings).insert(
            companion.copyWith(key: Value(key)),
          );
    } else {
      await (db.update(db.appSettings)..where((t) => t.key.equals(key)))
          .write(companion);
    }
    return true;
  }

  Future<bool> _applyAudit(
    Map<String, dynamic> row,
    _LocalIdCache cache,
  ) async {
    final syncId = _requiredString(row, 'id');
    final existing = await (db.select(db.auditLog)
          ..where((t) => t.syncId.equals(syncId)))
        .getSingleOrNull();
    if (existing != null) return false;

    final targetTable = _string(row['target_table']);
    final rowSyncId = _stringOrNull(row['row_sync_id']);
    final localRowId = rowSyncId == null
        ? 0
        : await cache.resolve(targetTable, rowSyncId) ?? 0;

    await db.into(db.auditLog).insert(
          AuditLogCompanion.insert(
            targetTable: targetTable,
            rowId: localRowId,
            fieldName: _string(row['field_name']),
            oldValue: Value(_stringOrNull(row['old_value'])),
            newValue: Value(_stringOrNull(row['new_value'])),
            action: _string(row['action']),
            timestamp: Value(
              _date(
                row['occurred_at'],
                fallback: _updatedAt(row) ?? _now(),
              ),
            ),
            userNote: Value(_stringOrNull(row['user_note'])),
            syncId: Value(syncId),
            rowSyncId: Value(rowSyncId),
            dirty: const Value(false),
            syncedAt: Value(_syncedAt(null)),
          ),
        );
    return true;
  }

  bool _shouldApply({
    required DateTime localUpdatedAt,
    required bool localDirty,
    required DateTime remoteUpdatedAt,
    required bool forceRemote,
  }) {
    if (forceRemote) return true;
    final compared = remoteUpdatedAt.compareTo(localUpdatedAt);
    if (compared > 0) return true;
    // Equal timestamps: an unsynced local edit wins, otherwise accept the
    // remote copy so two devices converge even when their clocks match.
    return compared == 0 && !localDirty;
  }

  static String _rowIdentity(SyncEntity entity, Map<String, dynamic> row) {
    return entity == SyncEntity.appSettings
        ? _string(row['key'])
        : _string(row['id']);
  }

  static DateTime? _maxUpdated(List<Map<String, dynamic>> rows) {
    DateTime? newest;
    for (final row in rows) {
      final value = _cursorUpdatedAt(row);
      if (value != null && (newest == null || value.isAfter(newest))) {
        newest = value;
      }
    }
    return newest;
  }

  static DateTime? _updatedAt(Map<String, dynamic> row) =>
      _dateOrNull(row['updated_at']);

  /// Cursors keep the remote sub-second precision even though local row
  /// timestamps are stored to the second.
  ///
  /// The cursor follows the server's receive time, so a row edited offline long
  /// ago is still picked up when it is finally uploaded. Conflicts are still
  /// decided by `updated_at`.
  static DateTime? _cursorUpdatedAt(Map<String, dynamic> row) => _dateOrNull(
      row['server_updated_at'] ?? row['updated_at'],
      truncate: false);

  static DateTime _now() => _seconds(DateTime.now());

  static DateTime _syncedAt(DateTime? previous) {
    final now = _now();
    if (previous == null || now.isAfter(previous)) return now;
    return previous.add(const Duration(seconds: 1));
  }

  static DateTime _seconds(DateTime value) {
    final utc = value.toUtc();
    return DateTime.fromMillisecondsSinceEpoch(
      utc.millisecondsSinceEpoch ~/ 1000 * 1000,
      isUtc: true,
    ).toLocal();
  }

  static DateTime _date(Object? value, {required DateTime fallback}) =>
      _dateOrNull(value) ?? fallback;

  static DateTime? _dateOrNull(Object? value, {bool truncate = true}) {
    if (value == null) return null;
    final parsed = switch (value) {
      DateTime v => v,
      String v => DateTime.tryParse(v),
      _ => null,
    };
    if (parsed == null) return null;
    return truncate ? _seconds(parsed) : parsed;
  }

  static String _requiredString(Map<String, dynamic> row, String key) {
    final value = _stringOrNull(row[key]);
    if (value == null || value.isEmpty) {
      throw SyncPullException('Missing required remote value "$key"');
    }
    return value;
  }

  static String _string(Object? value, {String fallback = ''}) =>
      _stringOrNull(value) ?? fallback;

  static String? _stringOrNull(Object? value) {
    if (value == null) return null;
    final string = value.toString();
    return string.isEmpty ? null : string;
  }

  static int _int(Object? value, {int fallback = 0}) =>
      _intOrNull(value) ?? fallback;

  static int? _intOrNull(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}

class _LocalIdCache {
  static const Set<String> _tables = {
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

  final AppDatabase db;
  final Map<String, Map<String, int>> _cache = {};

  _LocalIdCache(this.db);

  void put(String table, String syncId, int id) {
    _cache.putIfAbsent(table, () => {})[syncId] = id;
  }

  Future<int> required(String table, String syncId) async {
    final id = await resolve(table, syncId);
    if (id == null) {
      throw SyncPullException('Missing local parent for $table/$syncId');
    }
    return id;
  }

  Future<int?> optional(String table, String? syncId) async {
    if (syncId == null) return null;
    final id = await resolve(table, syncId);
    if (id == null) return null;
    return id;
  }

  Future<int?> resolve(String table, String syncId) async {
    if (!_tables.contains(table)) return null;
    final cached = _cache[table]?[syncId];
    if (cached != null) return cached;

    final row = await db.customSelect(
      'SELECT id FROM $table WHERE sync_id = ?',
      variables: [Variable<String>(syncId)],
    ).getSingleOrNull();
    final id = row?.read<int>('id');
    if (id != null) put(table, syncId, id);
    return id;
  }
}
