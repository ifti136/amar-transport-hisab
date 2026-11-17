import 'package:drift/drift.dart';
import '../db/database.dart';
import '../db/tables/driver_transactions.dart';
import '../db/daos/driver_dao.dart';
import '../db/daos/driver_loan_dao.dart';

/// Service to handle monthly salary accrual for drivers
/// Called on app start and when date changes to ensure salaries are accrued
class SalaryAccrualService {
  final AppDatabase db;
  final DriverDao driverDao;
  final DriverTransactionDao transactionDao;

  SalaryAccrualService(this.db, this.driverDao, this.transactionDao);

  /// Ensure monthly salary is accrued for all active drivers
  /// Called on app start and when date changes
  Future<void> ensureMonthlySalaryAccrued() async {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);

    // Get all active drivers
    final drivers = await driverDao.getActiveDrivers();

    for (final driver in drivers) {
      // Check if driver joined before or during current month
      final joinedMonth = DateTime(driver.joinedDate.year, driver.joinedDate.month);
      if (joinedMonth.isAfter(currentMonth)) {
        // Driver joins in future month, skip
        continue;
      }

      await _accrueIfMissing(driver, currentMonth);
    }
  }

  /// Accrue salary only when the month has no salary_earned row.
  ///
  /// The check and insert run in one transaction so two concurrent triggers
  /// (startup + resume) cannot both insert.
  Future<void> _accrueIfMissing(Driver driver, DateTime month) async {
    await db.transaction(() async {
      final exists =
          await transactionDao.hasSalaryEarnedForMonth(driver.id, month);
      if (exists) return;

      await transactionDao.insertWithAudit(
        DriverTransactionsCompanion.insert(
          driverId: driver.id,
          type: 'salary_earned',
          amountPaisa: driver.monthlySalaryPaisa,
          transactionDate: month,
          note: Value('Monthly salary accrual for ${month.year}-${month.month.toString().padLeft(2, '0')}'),
        ),
        userNote: 'Monthly salary accrual',
      );
    });
  }

  /// Accrue salary for a specific driver and month (manual trigger)
  Future<void> accrueSalaryForMonth(int driverId, DateTime month) async {
    final driver = await driverDao.getById(driverId);
    if (driver == null) return;

    await _accrueIfMissing(driver, month);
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