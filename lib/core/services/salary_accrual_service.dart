import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../db/database.dart';
import '../db/tables/driver_transactions.dart';
import '../db/daos/driver_dao.dart';
import '../db/daos/driver_loan_dao.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';
import 'package:transport_hisab/domain/accounting/salary_schedule.dart';

/// Service to handle monthly salary accrual for drivers
/// Called on app start and when date changes to ensure salaries are accrued
class SalaryAccrualService {
  final AppDatabase db;
  final DriverDao driverDao;
  final DriverTransactionDao transactionDao;

  SalaryAccrualService(this.db, this.driverDao, this.transactionDao);

  // The standard URL namespace for name-based UUIDs.
  static const String _uuidNamespace = '6ba7b811-9dad-11d1-80b4-00c04fd430c8';

  /// Every device derives the same id for one driver's month, so sync merges
  /// the two accruals into one row instead of keeping both.
  static String accrualSyncId(String driverSyncId, DateTime month) =>
      const Uuid().v5(
        _uuidNamespace,
        'salary_earned:$driverSyncId:${month.year}-${month.month}',
      );

  /// Ensure every month from each active driver's joining month up to [asOf]
  /// has exactly one salary_earned row.
  ///
  /// The joining month is prorated. Months the user already has (including a
  /// soft-deleted accrual) are skipped, so catch-up is idempotent.
  Future<void> ensureMonthlySalaryAccrued({DateTime? asOf}) async {
    final today = businessDate(asOf ?? DateTime.now());
    final currentMonth = DateTime(today.year, today.month);

    await removeDuplicateAccruals();

    // Only active drivers accrue. An inactive driver has no left-date column,
    // so backfilling them would be a guess; that limitation is documented.
    final drivers = await driverDao.getActiveDrivers();

    for (final driver in drivers) {
      final joined = businessDate(driver.joinedDate);
      if (joined.isAfter(today)) continue;

      var month = DateTime(joined.year, joined.month);
      while (!month.isAfter(currentMonth)) {
        await _accrueIfMissing(driver, month, today);
        month = DateTime(month.year, month.month + 1);
      }
    }
  }

  /// Soft-deletes extra salary_earned rows for the same driver and month,
  /// which two devices could create before they synced.
  Future<void> removeDuplicateAccruals() async {
    await db.transaction(() async {
      final rows = await (db.select(db.driverTransactions)
            ..where(
                (t) => t.type.equals('salary_earned') & t.deletedAt.isNull()))
          .get();
      final byMonth = <String, List<DriverTransaction>>{};
      for (final row in rows) {
        final day = businessDate(row.transactionDate);
        byMonth
            .putIfAbsent('${row.driverId}:${day.year}-${day.month}', () => [])
            .add(row);
      }
      for (final group in byMonth.values) {
        if (group.length < 2) continue;
        // Every device must keep the same row.
        group.sort((a, b) => a.syncId.compareTo(b.syncId));
        final driver =
            await driverDao.getById(group.first.driverId) as Driver?;
        final month = businessDate(group.first.transactionDate);
        final preferred =
            driver == null ? null : accrualSyncId(driver.syncId, month);
        final keep = group.firstWhere(
          (row) => row.syncId == preferred,
          orElse: () => group.first,
        );
        for (final row in group) {
          if (row.id == keep.id) continue;
          await transactionDao.softDeleteWithAudit(row.id,
              userNote: 'Duplicate salary accrual removed');
        }
      }
    });
  }

  /// Accrue salary only when the month has no salary_earned row.
  ///
  /// The check and insert run in one transaction so two concurrent triggers
  /// (startup + resume) cannot both insert.
  Future<void> _accrueIfMissing(
    Driver driver,
    DateTime month,
    DateTime today,
  ) async {
    final joined = businessDate(driver.joinedDate);
    if (joined.isAfter(today)) return;

    final monthEnd = DateTime(month.year, month.month + 1, 0);
    if (joined.isAfter(monthEnd)) return;

    final amount = salaryForMonth(
      monthlySalaryPaisa: driver.monthlySalaryPaisa,
      month: month,
      joinedDate: joined,
    );

    await db.transaction(() async {
      final exists =
          await transactionDao.hasSalaryEarnedForMonth(driver.id, month);
      if (exists) return;

      final joinedMonth = DateTime(joined.year, joined.month);
      final targetMonth = DateTime(month.year, month.month);
      final transactionDate = joinedMonth == targetMonth
          ? joined
          : DateTime(month.year, month.month, 1);

      await transactionDao.insertWithAudit(
        DriverTransactionsCompanion.insert(
          driverId: driver.id,
          syncId: Value(accrualSyncId(driver.syncId, month)),
          type: 'salary_earned',
          amountPaisa: amount,
          transactionDate: transactionDate,
          note: Value(
            'Monthly salary accrual for '
            '${month.year}-${month.month.toString().padLeft(2, '0')}',
          ),
        ),
        userNote: 'Monthly salary accrual',
      );
    });
  }

  /// Accrue salary for a specific driver and month (manual trigger).
  Future<void> accrueSalaryForMonth(int driverId, DateTime month) async {
    final today = businessDate(DateTime.now());
    final isFutureMonth = month.year > today.year ||
        (month.year == today.year && month.month > today.month);
    if (isFutureMonth) return;

    final driver = await driverDao.getById(driverId);
    if (driver == null) return;

    await _accrueIfMissing(driver, month, today);
  }

  /// Compatibility delegates. The canonical formulas live in the domain and
  /// in [DriverTransactionDao.getDriverAccount].
  Future<int> getTotalSalaryEarned(int driverId, DateTime upTo) =>
      transactionDao.getTotalSalaryEarned(driverId, upTo);

  Future<int> getTotalSalaryPaid(int driverId, DateTime upTo) =>
      transactionDao.getTotalSalaryPaid(driverId, upTo);

  Future<int> getTotalAdvancesGiven(int driverId, DateTime upTo) =>
      transactionDao.getTotalAdvancesGiven(driverId, upTo);

  Future<int> getTotalAdvancesDeducted(int driverId, DateTime upTo) =>
      transactionDao.getTotalAdvancesDeducted(driverId, upTo);

  Future<int> getDriverBalance(int driverId, DateTime upTo) =>
      transactionDao.getDriverBalance(driverId, upTo);

  Future<int> getOutstandingAdvance(int driverId, DateTime upTo) =>
      transactionDao.getOutstandingAdvance(driverId, upTo);
}
