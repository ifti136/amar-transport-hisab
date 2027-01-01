import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/vehicles.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';
import 'base_dao.dart';

class VehicleDao extends BaseDao<Vehicles, VehiclesCompanion> {
  VehicleDao(super.db, super.audit) : super(tableName: 'vehicles');

  @override
  TableInfo get table => db.vehicles;

  @override
  Map<String, dynamic> companionToMap(VehiclesCompanion companion) {
    return {
      'reg_no': companion.regNo.valueOrNull,
      'type': companion.type.valueOrNull,
      'insurance_expiry':
          companion.insuranceExpiry.valueOrNull?.toIso8601String(),
      'fitness_expiry': companion.fitnessExpiry.valueOrNull?.toIso8601String(),
      'tax_expiry': companion.taxExpiry.valueOrNull?.toIso8601String(),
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
      'reg_no': row.regNo,
      'type': row.type,
      'insurance_expiry': row.insuranceExpiry?.toIso8601String(),
      'fitness_expiry': row.fitnessExpiry?.toIso8601String(),
      'tax_expiry': row.taxExpiry?.toIso8601String(),
      'status': row.status,
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  /// F4: registration numbers are unique among active vehicles,
  /// case-insensitively. The partial unique index is the hard guard; this
  /// method lets the form show a friendly message before writing.
  Future<bool> isRegNoTaken(String regNo, {int? excludeId}) async {
    final normalized = regNo.trim().toLowerCase();
    final rows = await (db.select(db.vehicles)
          ..where((t) {
            var predicate =
                t.deletedAt.isNull() & t.regNo.lower().equals(normalized);
            if (excludeId != null) {
              predicate = predicate & t.id.equals(excludeId).not();
            }
            return predicate;
          })
          ..limit(1))
        .get();
    return rows.isNotEmpty;
  }

  // Get active vehicles (not soft deleted)
  Stream<List<Vehicle>> watchActiveVehicles() {
    return (db.select(db.vehicles)
          ..where((t) => t.deletedAt.isNull() & t.status.equals('active'))
          ..orderBy([(t) => OrderingTerm.asc(t.regNo)]))
        .watch();
  }

  Future<List<Vehicle>> getActiveVehicles() async {
    return (db.select(db.vehicles)
          ..where((t) => t.deletedAt.isNull() & t.status.equals('active'))
          ..orderBy([(t) => OrderingTerm.asc(t.regNo)]))
        .get();
  }

  // Get all vehicles including inactive
  Stream<List<Vehicle>> watchAllVehicles() {
    return (db.select(db.vehicles)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.regNo)]))
        .watch();
  }

  /// True when the vehicle owns any financial history. Deleting such a
  /// vehicle would orphan money rows, so the UI asks the owner to mark it
  /// sold/retired instead.
  Future<bool> hasHistory(int vehicleId) async {
    final trips = await (db.select(db.trips)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull())
          ..limit(1))
        .get();
    if (trips.isNotEmpty) return true;

    final expenses = await (db.select(db.expenses)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull())
          ..limit(1))
        .get();
    if (expenses.isNotEmpty) return true;

    final fuel = await (db.select(db.fuelRecords)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull())
          ..limit(1))
        .get();
    if (fuel.isNotEmpty) return true;

    final loans = await (db.select(db.vehicleLoans)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull()))
        .get();
    if (loans.isNotEmpty) {
      final loanIds = loans.map((l) => l.id).toList();
      final installments = await (db.select(db.loanInstallments)
            ..where((t) => t.loanId.isIn(loanIds) & t.deletedAt.isNull())
            ..limit(1))
          .get();
      if (installments.isNotEmpty) return true;
      // The loan row itself is historical even before the first installment.
      return true;
    }

    return false;
  }

  @override
  Future<bool> softDeleteWithAudit(int id, {String? userNote}) async {
    if (await hasHistory(id)) return false;
    return super.softDeleteWithAudit(id, userNote: userNote);
  }

  // Get last odometer reading for a vehicle
  Future<int?> getLastOdometer(int vehicleId) async {
    final tripOdo = await (db.select(db.trips)
          ..where((t) =>
              t.vehicleId.equals(vehicleId) &
              t.deletedAt.isNull() &
              t.endOdo.isNotNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.tripDate),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(1))
        .getSingleOrNull();

    final fuelOdo = await (db.select(db.fuelRecords)
          ..where((t) =>
              t.vehicleId.equals(vehicleId) &
              t.deletedAt.isNull() &
              t.odometer.isNotNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.fuelDate),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(1))
        .getSingleOrNull();

    if (tripOdo?.endOdo == null) return fuelOdo?.odometer;
    if (fuelOdo?.odometer == null) return tripOdo?.endOdo;
    return fuelOdo!.fuelDate.isAfter(tripOdo!.tripDate)
        ? fuelOdo.odometer
        : tripOdo.endOdo;
  }

  // Get expiry status for a vehicle
  Future<Map<String, int?>> getExpiryDays(int vehicleId) async {
    final vehicle = await getById(vehicleId);
    if (vehicle == null) return {};

    final today = DateTime.now();
    return {
      'insurance': vehicle.insuranceExpiry != null
          ? daysUntil(vehicle.insuranceExpiry as DateTime, today)
          : null,
      'fitness': vehicle.fitnessExpiry != null
          ? daysUntil(vehicle.fitnessExpiry as DateTime, today)
          : null,
      'tax': vehicle.taxExpiry != null
          ? daysUntil(vehicle.taxExpiry as DateTime, today)
          : null,
    };
  }

  // Get vehicles with expiring documents (≤30 days), date-only.
  Future<List<Vehicle>> getVehiclesWithExpiringDocs() async {
    final today = businessDate(DateTime.now());
    final cutoff = DateTime(today.year, today.month, today.day + 31);

    return (db.select(db.vehicles)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.status.equals('active') &
              ((t.insuranceExpiry.isNotNull() &
                      t.insuranceExpiry.isSmallerThanValue(cutoff)) |
                  (t.fitnessExpiry.isNotNull() &
                      t.fitnessExpiry.isSmallerThanValue(cutoff)) |
                  (t.taxExpiry.isNotNull() &
                      t.taxExpiry.isSmallerThanValue(cutoff)))))
        .get();
  }
}
