import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/trips.dart';
import '../tables/expenses.dart';
import '../ledger_mapper.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart' as ledger;
import 'base_dao.dart';

class TripDao extends BaseDao<Trips, TripsCompanion> {
  TripDao(super.db, super.audit) : super(tableName: 'trips');

  @override
  TableInfo get table => db.trips;

  @override
  Map<String, dynamic> companionToMap(TripsCompanion companion) {
    return {
      'vehicle_id': companion.vehicleId.valueOrNull,
      'driver_id': companion.driverId.valueOrNull,
      'customer_id': companion.customerId.valueOrNull,
      'custom_customer_name': companion.customCustomerName.valueOrNull,
      'trip_date': companion.tripDate.valueOrNull?.toIso8601String(),
      'agreed_fare_paisa': companion.agreedFarePaisa.valueOrNull,
      'advance_paisa': companion.advancePaisa.valueOrNull,
      'refunded_paisa': companion.refundedPaisa.valueOrNull,
      'refund_date': companion.refundDate.valueOrNull?.toIso8601String(),
      'start_odo': companion.startOdo.valueOrNull,
      'end_odo': companion.endOdo.valueOrNull,
      'distance_km': companion.distanceKm.valueOrNull,
      'status': companion.status.valueOrNull,
      'created_at': companion.createdAt.valueOrNull?.toIso8601String(),
      'updated_at': companion.updatedAt.valueOrNull?.toIso8601String(),
      'sync_id': companion.syncId.valueOrNull,
      'deleted_at': companion.deletedAt.valueOrNull?.toIso8601String(),
    };
  }

  @override
  Map<String, dynamic> rowToMap(dynamic row) {
    return {
      'id': row.id,
      'vehicle_id': row.vehicleId,
      'driver_id': row.driverId,
      'customer_id': row.customerId,
      'custom_customer_name': row.customCustomerName,
      'trip_date': row.tripDate.toIso8601String(),
      'agreed_fare_paisa': row.agreedFarePaisa,
      'advance_paisa': row.advancePaisa,
      'refunded_paisa': row.refundedPaisa,
      'refund_date': row.refundDate?.toIso8601String(),
      'start_odo': row.startOdo,
      'end_odo': row.endOdo,
      'distance_km': row.distanceKm,
      'status': row.status,
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  /// Saves an edited trip and keeps the records that copy from it in step:
  /// payments follow the trip's customer, and trip expenses (with their fuel
  /// rows) follow the trip's vehicle.
  Future<void> updateTripWithLinks(
    TripsCompanion companion, {
    required int id,
    String? userNote,
  }) async {
    await db.transaction(() async {
      final before = await getById(id) as Trip?;
      if (before == null) return;
      await updateWithAudit(companion, id: id, userNote: userNote);
      final after = await getById(id) as Trip?;
      if (after == null) return;
      await _syncLinkedRecords(after, previousCustomerId: before.customerId);
    });
  }

  /// Fixes records left behind by earlier trip edits. Safe to run repeatedly.
  Future<void> repairTripLinks() async {
    await db.transaction(() async {
      final trips = await (db.select(db.trips)
            ..where((t) => t.deletedAt.isNull()))
          .get();
      for (final trip in trips) {
        await _syncLinkedRecords(trip, previousCustomerId: null);
      }
    });
  }

  Future<void> _syncLinkedRecords(
    Trip trip, {
    required int? previousCustomerId,
  }) async {
    const note = 'Updated to match trip';
    final now = DateTime.now();

    final payments = await (db.select(db.customerPayments)
          ..where((t) => t.tripId.equals(trip.id) & t.deletedAt.isNull()))
        .get();
    for (final payment in payments) {
      if (payment.customerId == trip.customerId) continue;
      // A trip without a saved customer only clears payments that still point
      // at the customer it had just before this edit.
      if (trip.customerId == null &&
          (previousCustomerId == null ||
              payment.customerId != previousCustomerId)) {
        continue;
      }
      await (db.update(db.customerPayments)
            ..where((t) => t.id.equals(payment.id)))
          .write(CustomerPaymentsCompanion(
        customerId: Value(trip.customerId),
        updatedAt: Value(now),
      ));
      await audit.logUpdate(
        tableName: 'customer_payments',
        rowId: payment.id,
        oldValues: {'customer_id': payment.customerId},
        newValues: {'customer_id': trip.customerId},
        userNote: note,
        rowSyncId: payment.syncId,
      );
    }

    final expenses = await (db.select(db.expenses)
          ..where((t) => t.tripId.equals(trip.id) & t.deletedAt.isNull()))
        .get();
    for (final expense in expenses) {
      if (expense.vehicleId != trip.vehicleId) {
        await (db.update(db.expenses)..where((t) => t.id.equals(expense.id)))
            .write(ExpensesCompanion(
          vehicleId: Value(trip.vehicleId),
          updatedAt: Value(now),
        ));
        await audit.logUpdate(
          tableName: 'expenses',
          rowId: expense.id,
          oldValues: {'vehicle_id': expense.vehicleId},
          newValues: {'vehicle_id': trip.vehicleId},
          userNote: note,
          rowSyncId: expense.syncId,
        );
      }

      final fuel = await (db.select(db.fuelRecords)
            ..where(
                (t) => t.expenseId.equals(expense.id) & t.deletedAt.isNull()))
          .get();
      for (final record in fuel) {
        if (record.vehicleId == trip.vehicleId) continue;
        await (db.update(db.fuelRecords)..where((t) => t.id.equals(record.id)))
            .write(FuelRecordsCompanion(
          vehicleId: Value(trip.vehicleId),
          updatedAt: Value(now),
        ));
        await audit.logUpdate(
          tableName: 'fuel_records',
          rowId: record.id,
          oldValues: {'vehicle_id': record.vehicleId},
          newValues: {'vehicle_id': trip.vehicleId},
          userNote: note,
          rowSyncId: record.syncId,
        );
      }
    }
  }

  // Get trips with filters
  Stream<List<Trip>> watchTrips({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
    int? customerId,
    int? driverId,
    String? status,
  }) {
    var query = db.select(db.trips)..where((t) => t.deletedAt.isNull());

    if (from != null) {
      query = query..where((t) => t.tripDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query = query..where((t) => t.tripDate.isSmallerOrEqualValue(to));
    }
    if (vehicleId != null) {
      query = query..where((t) => t.vehicleId.equals(vehicleId));
    }
    if (customerId != null) {
      query = query..where((t) => t.customerId.equals(customerId));
    }
    if (driverId != null) {
      query = query..where((t) => t.driverId.equals(driverId));
    }
    if (status != null) {
      query = query..where((t) => t.status.equals(status));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm.desc(t.tripDate),
        (t) => OrderingTerm.desc(t.id)
      ]);
    return query.watch();
  }

  Future<List<Trip>> getTrips({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
    int? customerId,
    int? driverId,
    String? status,
  }) async {
    var query = db.select(db.trips)..where((t) => t.deletedAt.isNull());

    if (from != null) {
      query = query..where((t) => t.tripDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query = query..where((t) => t.tripDate.isSmallerOrEqualValue(to));
    }
    if (vehicleId != null) {
      query = query..where((t) => t.vehicleId.equals(vehicleId));
    }
    if (customerId != null) {
      query = query..where((t) => t.customerId.equals(customerId));
    }
    if (driverId != null) {
      query = query..where((t) => t.driverId.equals(driverId));
    }
    if (status != null) {
      query = query..where((t) => t.status.equals(status));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm.desc(t.tripDate),
        (t) => OrderingTerm.desc(t.id)
      ]);
    return query.get();
  }

  // Get trip with outstanding
  Future<TripWithOutstanding?> getTripWithOutstanding(int tripId) async {
    final trip = await getById(tripId) as Trip?;
    if (trip == null) return null;

    final payments = await (db.select(db.customerPayments)
          ..where((t) => t.tripId.equals(tripId) & t.deletedAt.isNull()))
        .get();

    final balance = ledger.tripBalance(
      trip.toLedgerRow(),
      payments.map((p) => p.toLedgerRow()).toList(),
    );

    return TripWithOutstanding(
      trip: trip,
      totalPaid: balance.paidPaisa,
      outstanding: balance.outstandingPaisa,
    );
  }

  // Get trips with outstanding > 0 for a customer
  Future<List<TripWithOutstanding>> getTripsWithOutstandingForCustomer(
      int customerId) async {
    final trips = await (db.select(db.trips)
          ..where((t) =>
              t.customerId.equals(customerId) &
              t.deletedAt.isNull() &
              t.status.equals('completed')))
        .get();

    final result = <TripWithOutstanding>[];
    for (final trip in trips) {
      final payments = await (db.select(db.customerPayments)
            ..where((t) => t.tripId.equals(trip.id) & t.deletedAt.isNull()))
          .get();
      final balance = ledger.tripBalance(
        trip.toLedgerRow(),
        payments.map((p) => p.toLedgerRow()).toList(),
      );
      if (balance.outstandingPaisa > 0) {
        result.add(TripWithOutstanding(
          trip: trip,
          totalPaid: balance.paidPaisa,
          outstanding: balance.outstandingPaisa,
        ));
      }
    }
    return result;
  }

  /// Counts of financial children that a trip delete would remove.
  Future<TripDeleteImpact> getDeleteImpact(int tripId) async {
    final payments = await (db.select(db.customerPayments)
          ..where((t) => t.tripId.equals(tripId) & t.deletedAt.isNull()))
        .get();
    final expenses = await (db.select(db.expenses)
          ..where((t) => t.tripId.equals(tripId) & t.deletedAt.isNull()))
        .get();
    final expenseIds = expenses.map((e) => e.id).toList();
    final fuel = expenseIds.isEmpty
        ? const <FuelRecord>[]
        : await (db.select(db.fuelRecords)
              ..where(
                  (t) => t.expenseId.isIn(expenseIds) & t.deletedAt.isNull()))
            .get();

    return TripDeleteImpact(
      paymentCount: payments.length,
      expenseCount: expenses.length,
      fuelCount: fuel.length,
    );
  }

  /// Atomically soft-deletes a trip, its customer payments, its trip expenses,
  /// and any fuel rows linked to those expenses.
  Future<void> softDeleteCascade(int tripId, {String? userNote}) async {
    await db.transaction(() async {
      final trip = await getById(tripId);
      if (trip == null) return;

      final now = DateTime.now();
      final payments = await (db.select(db.customerPayments)
            ..where((t) => t.tripId.equals(tripId) & t.deletedAt.isNull()))
          .get();
      final expenses = await (db.select(db.expenses)
            ..where((t) => t.tripId.equals(tripId) & t.deletedAt.isNull()))
          .get();
      final expenseIds = expenses.map((e) => e.id).toList();
      final fuel = expenseIds.isEmpty
          ? const <FuelRecord>[]
          : await (db.select(db.fuelRecords)
                ..where(
                    (t) => t.expenseId.isIn(expenseIds) & t.deletedAt.isNull()))
              .get();

      for (final payment in payments) {
        await (db.update(db.customerPayments)
              ..where((t) => t.id.equals(payment.id)))
            .write(CustomerPaymentsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ));
        await audit.logSoftDelete(
          tableName: 'customer_payments',
          rowId: payment.id,
          userNote: userNote ?? 'Trip cascade delete',
          rowSyncId: payment.syncId,
        );
      }

      for (final fuelRecord in fuel) {
        await (db.update(db.fuelRecords)
              ..where((t) => t.id.equals(fuelRecord.id)))
            .write(FuelRecordsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ));
        await audit.logSoftDelete(
          tableName: 'fuel_records',
          rowId: fuelRecord.id,
          userNote: userNote ?? 'Trip cascade delete',
          rowSyncId: fuelRecord.syncId,
        );
      }

      for (final expense in expenses) {
        await (db.update(db.expenses)..where((t) => t.id.equals(expense.id)))
            .write(ExpensesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ));
        await audit.logSoftDelete(
          tableName: 'expenses',
          rowId: expense.id,
          userNote: userNote ?? 'Trip cascade delete',
          rowSyncId: expense.syncId,
        );
      }

      await (db.update(db.trips)
            ..where((t) => t.id.equals(tripId) & t.deletedAt.isNull()))
          .write(TripsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ));
      await audit.logSoftDelete(
        tableName: 'trips',
        rowId: tripId,
        userNote: userNote ?? 'Trip deleted',
        rowSyncId: (trip as dynamic).syncId as String?,
      );
    });
  }

  // Get trip profit (fare - expenses)
  Future<int> getTripProfit(int tripId) async {
    final trip = await getById(tripId);
    if (trip == null) return 0;

    final expenses = await (db.select(db.expenses)
          ..where((t) => t.tripId.equals(tripId) & t.deletedAt.isNull()))
        .get();

    final totalExpenses = expenses.fold(0, (sum, e) => sum + e.amountPaisa);
    return trip.agreedFarePaisa - totalExpenses;
  }
}

class TripWithOutstanding {
  final Trip trip;
  final int totalPaid;
  final int outstanding;

  TripWithOutstanding({
    required this.trip,
    required this.totalPaid,
    required this.outstanding,
  });
}

class TripDeleteImpact {
  final int paymentCount;
  final int expenseCount;
  final int fuelCount;

  const TripDeleteImpact({
    required this.paymentCount,
    required this.expenseCount,
    required this.fuelCount,
  });

  bool get hasChildren => paymentCount > 0 || expenseCount > 0 || fuelCount > 0;
}
