import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/expenses.dart';
import '../tables/fuel_records.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'base_dao.dart';

class ExpenseDao extends BaseDao<Expenses, ExpensesCompanion> {
  ExpenseDao(super.db, super.audit) : super(tableName: 'expenses');

  @override
  TableInfo get table => db.expenses;

  @override
  Map<String, dynamic> companionToMap(ExpensesCompanion companion) {
    return {
      'vehicle_id': companion.vehicleId.valueOrNull,
      'trip_id': companion.tripId.valueOrNull,
      'category': companion.category.valueOrNull,
      'amount_paisa': companion.amountPaisa.valueOrNull,
      'expense_date': companion.expenseDate.valueOrNull?.toIso8601String(),
      'note': companion.note.valueOrNull,
      'photo_path': companion.photoPath.valueOrNull,
      'photo_object_path': companion.photoObjectPath.valueOrNull,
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
      'trip_id': row.tripId,
      'category': row.category,
      'amount_paisa': row.amountPaisa,
      'expense_date': row.expenseDate.toIso8601String(),
      'note': row.note,
      'photo_path': row.photoPath,
      'photo_object_path': row.photoObjectPath,
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  @override
  Future<Expense?> getById(int id) async {
    return (db.select(db.expenses)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  // Get expenses with filters
  Stream<List<Expense>> watchExpenses({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
    int? tripId,
    String? category,
  }) {
    var query = db.select(db.expenses)..where((t) => t.deletedAt.isNull());

    if (from != null) {
      query = query..where((t) => t.expenseDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query = query..where((t) => t.expenseDate.isSmallerOrEqualValue(to));
    }
    if (vehicleId != null) {
      query = query..where((t) => t.vehicleId.equals(vehicleId));
    }
    if (tripId != null) {
      query = query..where((t) => t.tripId.equals(tripId));
    }
    if (category != null) {
      query = query..where((t) => t.category.equals(category));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm.desc(t.expenseDate),
        (t) => OrderingTerm.desc(t.id)
      ]);
    return query.watch();
  }

  Future<List<Expense>> getExpenses({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
    int? tripId,
    String? category,
  }) async {
    var query = db.select(db.expenses)..where((t) => t.deletedAt.isNull());

    if (from != null) {
      query = query..where((t) => t.expenseDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query = query..where((t) => t.expenseDate.isSmallerOrEqualValue(to));
    }
    if (vehicleId != null) {
      query = query..where((t) => t.vehicleId.equals(vehicleId));
    }
    if (tripId != null) {
      query = query..where((t) => t.tripId.equals(tripId));
    }
    if (category != null) {
      query = query..where((t) => t.category.equals(category));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm.desc(t.expenseDate),
        (t) => OrderingTerm.desc(t.id)
      ]);
    return query.get();
  }

  // Get expenses for a trip
  Future<List<Expense>> getExpensesForTrip(int tripId) async {
    return (db.select(db.expenses)
          ..where((t) => t.tripId.equals(tripId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.expenseDate)]))
        .get();
  }

  // Get total expenses for a vehicle in a period
  Future<int> getTotalExpensesForVehicle(
      int vehicleId, DateTime from, DateTime to) async {
    final expenses = await (db.select(db.expenses)
          ..where((t) =>
              t.vehicleId.equals(vehicleId) &
              t.deletedAt.isNull() &
              t.expenseDate.isBiggerOrEqualValue(from) &
              t.expenseDate.isSmallerOrEqualValue(to)))
        .get();
    return expenses.fold<int>(0, (sum, e) => sum + e.amountPaisa);
  }

  // Get expenses by category for a vehicle in a period
  Future<Map<String, int>> getExpensesByCategory(
      int vehicleId, DateTime from, DateTime to) async {
    final expenses = await (db.select(db.expenses)
          ..where((t) =>
              t.vehicleId.equals(vehicleId) &
              t.deletedAt.isNull() &
              t.expenseDate.isBiggerOrEqualValue(from) &
              t.expenseDate.isSmallerOrEqualValue(to)))
        .get();

    final result = <String, int>{};
    for (final e in expenses) {
      result[e.category] = (result[e.category] ?? 0) + e.amountPaisa;
    }
    return result;
  }
}

class FuelDao extends BaseDao<FuelRecords, FuelRecordsCompanion> {
  FuelDao(super.db, super.audit) : super(tableName: 'fuel_records');

  @override
  TableInfo get table => db.fuelRecords;

  @override
  Map<String, dynamic> companionToMap(FuelRecordsCompanion companion) {
    return {
      'vehicle_id': companion.vehicleId.valueOrNull,
      'expense_id': companion.expenseId.valueOrNull,
      'litres_centi': companion.litresCenti.valueOrNull,
      'rate_per_litre_paisa': companion.ratePerLitrePaisa.valueOrNull,
      'odometer': companion.odometer.valueOrNull,
      'fuel_date': companion.fuelDate.valueOrNull?.toIso8601String(),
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
      'expense_id': row.expenseId,
      'litres_centi': row.litresCenti,
      'rate_per_litre_paisa': row.ratePerLitrePaisa,
      'odometer': row.odometer,
      'fuel_date': row.fuelDate.toIso8601String(),
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  // Get fuel records with filters
  Stream<List<FuelRecord>> watchFuelRecords({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
  }) {
    var query = db.select(db.fuelRecords)..where((t) => t.deletedAt.isNull());

    if (from != null) {
      query = query..where((t) => t.fuelDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query = query..where((t) => t.fuelDate.isSmallerOrEqualValue(to));
    }
    if (vehicleId != null) {
      query = query..where((t) => t.vehicleId.equals(vehicleId));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm.desc(t.fuelDate),
        (t) => OrderingTerm.desc(t.id)
      ]);
    return query.watch();
  }

  Future<List<FuelRecord>> getFuelRecords({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
  }) async {
    var query = db.select(db.fuelRecords)..where((t) => t.deletedAt.isNull());

    if (from != null) {
      query = query..where((t) => t.fuelDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query = query..where((t) => t.fuelDate.isSmallerOrEqualValue(to));
    }
    if (vehicleId != null) {
      query = query..where((t) => t.vehicleId.equals(vehicleId));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm.desc(t.fuelDate),
        (t) => OrderingTerm.desc(t.id)
      ]);
    return query.get();
  }

  // Get last fuel record for a vehicle (for odometer)
  Future<FuelRecord?> getLastFuelRecord(int vehicleId) async {
    return (db.select(db.fuelRecords)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.fuelDate),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  // Get fuel record for an expense
  Future<FuelRecord?> getFuelRecordByExpenseId(int expenseId) async {
    return (db.select(db.fuelRecords)
          ..where((t) => t.expenseId.equals(expenseId) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
  }

  /// Fuel records joined to their linked diesel expense in one query.
  ///
  /// The expense amount is authoritative (A28/D2). The stored rate is only a
  /// fallback for genuinely orphaned fuel rows.
  Future<List<FuelRecordWithAmount>> getFuelRecordsWithAmounts({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
  }) async {
    final query = _fuelAmountsQuery(from: from, to: to, vehicleId: vehicleId);
    final rows = await query.get();
    return rows.map(_fuelRow).toList();
  }

  Stream<List<FuelRecordWithAmount>> watchFuelRecordsWithAmounts({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
  }) {
    final query = _fuelAmountsQuery(from: from, to: to, vehicleId: vehicleId);
    return query.watch().map((rows) => rows.map(_fuelRow).toList());
  }

  /// One shared map of `fuel record id -> linked expense amount`.
  Stream<Map<int, int>> watchFuelAmounts() {
    return watchFuelRecordsWithAmounts().map(
      (records) => {
        for (final record in records) record.record.id: record.amountPaisa,
      },
    );
  }

  JoinedSelectStatement<HasResultSet, dynamic> _fuelAmountsQuery({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
  }) {
    final query = db.select(db.fuelRecords).join([
      leftOuterJoin(
        db.expenses,
        db.expenses.id.equalsExp(db.fuelRecords.expenseId) &
            db.expenses.deletedAt.isNull(),
      ),
    ]);
    query.where(db.fuelRecords.deletedAt.isNull());
    if (from != null) {
      query.where(db.fuelRecords.fuelDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query.where(db.fuelRecords.fuelDate.isSmallerOrEqualValue(to));
    }
    if (vehicleId != null) {
      query.where(db.fuelRecords.vehicleId.equals(vehicleId));
    }
    query.orderBy([
      OrderingTerm.desc(db.fuelRecords.fuelDate),
      OrderingTerm.desc(db.fuelRecords.id),
    ]);
    return query;
  }

  FuelRecordWithAmount _fuelRow(TypedResult row) {
    final fuel = row.readTable(db.fuelRecords);
    final expense = row.readTableOrNull(db.expenses);
    return FuelRecordWithAmount(
      record: fuel,
      amountPaisa: expense?.amountPaisa ??
          (fuel.ratePerLitrePaisa * fuel.litresCenti / 100).round(),
    );
  }

  // Get fuel consumption for a vehicle in a period
  Future<FuelConsumption?> getFuelConsumption(
      int vehicleId, DateTime from, DateTime to) async {
    final records = await getFuelRecordsWithAmounts(
      vehicleId: vehicleId,
      from: from,
      to: to,
    );

    if (records.length < 2) return null;

    double totalLitres = 0;
    int totalKm = 0;
    int totalCostPaisa = 0;

    final amountById = {
      for (final record in records) record.record.id: record.amountPaisa,
    };
    final ordered = records.map((r) => r.record).toList()
      ..sort((a, b) {
        final byDate = a.fuelDate.compareTo(b.fuelDate);
        if (byDate != 0) return byDate;
        final aOdo = a.odometer;
        final bOdo = b.odometer;
        if (aOdo != null && bOdo != null) {
          final byOdo = aOdo.compareTo(bOdo);
          if (byOdo != 0) return byOdo;
        }
        return a.id.compareTo(b.id);
      });

    for (int i = 1; i < ordered.length; i++) {
      final prev = ordered[i - 1];
      final curr = ordered[i];
      final prevOdo = prev.odometer;
      final currOdo = curr.odometer;
      if (prevOdo == null || currOdo == null) continue;
      final km = currOdo - prevOdo;
      if (km > 0) {
        totalKm += km;
        totalLitres += curr.litresCenti / 100;
        totalCostPaisa += amountById[curr.id] ?? 0;
      }
    }

    if (totalLitres == 0 || totalKm == 0) return null;

    return FuelConsumption(
      totalLitres: totalLitres,
      totalKm: totalKm,
      totalCostPaisa: totalCostPaisa,
      kmPerLitre: totalKm / totalLitres,
      costPerKm: totalCostPaisa / totalKm,
    );
  }
}

/// A fuel row paired with the amount of its linked diesel expense.
class FuelRecordWithAmount {
  final FuelRecord record;
  final int amountPaisa;

  const FuelRecordWithAmount({
    required this.record,
    required this.amountPaisa,
  });

  /// Rate derived from the authoritative total so a stale stored rate can
  /// never disagree with the expense.
  int get ratePerLitrePaisa => record.litresCenti > 0
      ? (amountPaisa * 100 / record.litresCenti).round()
      : 0;
}

class FuelConsumption {
  final double totalLitres;
  final int totalKm;
  final int totalCostPaisa;
  final double kmPerLitre;
  final double costPerKm;

  FuelConsumption({
    required this.totalLitres,
    required this.totalKm,
    required this.totalCostPaisa,
    required this.kmPerLitre,
    required this.costPerKm,
  });
}
