import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/driver_transactions.dart';
import '../tables/vehicle_loans.dart';
import '../tables/loan_installments.dart';
import '../ledger_mapper.dart';
import 'package:transport_hisab/domain/accounting/entry_deletion.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart' as ledger;
import 'base_dao.dart';

class DriverTransactionDao
    extends BaseDao<DriverTransactions, DriverTransactionsCompanion> {
  DriverTransactionDao(super.db, super.audit)
      : super(tableName: 'driver_transactions');

  @override
  TableInfo get table => db.driverTransactions;

  @override
  Map<String, dynamic> companionToMap(DriverTransactionsCompanion companion) {
    return {
      'driver_id': companion.driverId.valueOrNull,
      'type': companion.type.valueOrNull,
      'amount_paisa': companion.amountPaisa.valueOrNull,
      'transaction_date':
          companion.transactionDate.valueOrNull?.toIso8601String(),
      'note': companion.note.valueOrNull,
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
      'driver_id': row.driverId,
      'type': row.type,
      'amount_paisa': row.amountPaisa,
      'transaction_date': row.transactionDate.toIso8601String(),
      'note': row.note,
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  /// Soft-deletes a wrongly entered row. A salary payment and the advance
  /// deducted in the same save are removed together.
  Future<DeleteBlock> deleteEntry(int id) {
    return db.transaction(() async {
      final row = await getById(id) as DriverTransaction?;
      if (row == null) return DeleteBlock.notDeletable;

      final account = await getDriverAccount(row.driverId);
      final block = driverEntryDeleteBlock(
        type: row.type,
        amountPaisa: row.amountPaisa,
        advanceOutstandingPaisa: account.advanceOutstandingPaisa,
        loanOutstandingPaisa: account.loanOutstandingPaisa,
      );
      if (block != DeleteBlock.none) return block;

      final partner = await salaryPartner(row);
      await softDeleteWithAudit(row.id, userNote: 'Entry deleted');
      if (partner != null) {
        await softDeleteWithAudit(partner.id, userNote: 'Entry deleted');
      }
      return DeleteBlock.none;
    });
  }

  /// The other half of a salary save (cash paid / advance deducted), if any.
  Future<DriverTransaction?> salaryPartner(DriverTransaction row) async {
    final String otherType;
    if (row.type == 'salary_paid') {
      otherType = 'advance_deducted';
    } else if (row.type == 'advance_deducted') {
      otherType = 'salary_paid';
    } else {
      return null;
    }

    final candidates = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(row.driverId) &
              t.type.equals(otherType) &
              t.transactionDate.equals(row.transactionDate) &
              t.deletedAt.isNull()))
        .get();
    for (final other in candidates) {
      if (other.createdAt.difference(row.createdAt).inSeconds.abs() <= 2) {
        return other;
      }
    }
    return null;
  }

  // Get transactions for a driver
  Stream<List<DriverTransaction>> watchTransactionsForDriver(int driverId) {
    return (db.select(db.driverTransactions)
          ..where((t) => t.driverId.equals(driverId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.transactionDate),
            (t) => OrderingTerm.desc(t.id)
          ]))
        .watch();
  }

  Future<List<DriverTransaction>> getTransactionsForDriver(int driverId) async {
    return (db.select(db.driverTransactions)
          ..where((t) => t.driverId.equals(driverId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.transactionDate),
            (t) => OrderingTerm.desc(t.id)
          ]))
        .get();
  }

  // Get transactions for a driver in a date range
  Future<List<DriverTransaction>> getTransactionsForDriverInRange(
      int driverId, DateTime from, DateTime to) async {
    return (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.transactionDate.isBiggerOrEqualValue(from) &
              t.transactionDate.isSmallerOrEqualValue(to))
          ..orderBy([(t) => OrderingTerm.asc(t.transactionDate)]))
        .get();
  }

  /// Check if a salary_earned row exists for a driver in a month.
  ///
  /// Soft-deleted rows count: a user who deleted an accrual must not have it
  /// recreated on the next launch. The range is half-open `[month, nextMonth)`.
  Future<bool> hasSalaryEarnedForMonth(int driverId, DateTime month) async {
    final startOfMonth = DateTime(month.year, month.month, 1);
    final nextMonth = DateTime(month.year, month.month + 1, 1);

    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.type.equals('salary_earned') &
              t.transactionDate.isBiggerOrEqualValue(startOfMonth) &
              t.transactionDate.isSmallerThanValue(nextMonth)))
        .get();

    return result.isNotEmpty;
  }

  // Get total salary earned for a driver up to a date
  Future<int> getTotalSalaryEarned(int driverId, DateTime upTo) async {
    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals('salary_earned') &
              t.transactionDate.isSmallerOrEqualValue(upTo)))
        .get();
    return result.fold<int>(0, (sum, t) => sum + t.amountPaisa);
  }

  // Get total salary paid for a driver up to a date
  Future<int> getTotalSalaryPaid(int driverId, DateTime upTo) async {
    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals('salary_paid') &
              t.transactionDate.isSmallerOrEqualValue(upTo)))
        .get();
    return result.fold<int>(0, (sum, t) => sum + t.amountPaisa);
  }

  // Get total advances given for a driver up to a date
  Future<int> getTotalAdvancesGiven(int driverId, DateTime upTo) async {
    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals('advance_given') &
              t.transactionDate.isSmallerOrEqualValue(upTo)))
        .get();
    return result.fold<int>(0, (sum, t) => sum + t.amountPaisa);
  }

  // Get total advances deducted for a driver up to a date
  Future<int> getTotalAdvancesDeducted(int driverId, DateTime upTo) async {
    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals('advance_deducted') &
              t.transactionDate.isSmallerOrEqualValue(upTo)))
        .get();
    return result.fold<int>(0, (sum, t) => sum + t.amountPaisa);
  }

  // Get total loans given for a driver up to a date
  Future<int> getTotalLoansGiven(int driverId, DateTime upTo) async {
    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals('loan_given') &
              t.transactionDate.isSmallerOrEqualValue(upTo)))
        .get();
    return result.fold<int>(0, (sum, t) => sum + t.amountPaisa);
  }

  // Get total loans repaid for a driver up to a date
  Future<int> getTotalLoansRepaid(int driverId, DateTime upTo) async {
    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals('loan_repaid') &
              t.transactionDate.isSmallerOrEqualValue(upTo)))
        .get();
    return result.fold<int>(0, (sum, t) => sum + t.amountPaisa);
  }

  /// One canonical driver account. [before] is exclusive; callers that have
  /// an inclusive UI end date should pass the end of that day.
  Future<ledger.DriverAccount> getDriverAccount(
    int driverId, {
    DateTime? before,
  }) async {
    final txs = await (db.select(db.driverTransactions)
          ..where((t) => t.driverId.equals(driverId) & t.deletedAt.isNull()))
        .get();
    return ledger.driverAccount(
      driverId: driverId,
      transactions: txs.map((t) => t.toLedgerRow()).toList(),
      before: before,
    );
  }

  /// Ledger for a half-open range `[from, toExclusive)`.
  Future<ledger.DriverLedgerResult> getDriverLedger(
    int driverId,
    DateTime from,
    DateTime toExclusive,
  ) async {
    final txs = await (db.select(db.driverTransactions)
          ..where((t) => t.driverId.equals(driverId) & t.deletedAt.isNull()))
        .get();
    return ledger.driverLedger(
      driverId: driverId,
      transactions: txs.map((t) => t.toLedgerRow()).toList(),
      from: from,
      toExclusive: toExclusive,
    );
  }

  // Compatibility wrappers. Their end date is inclusive, so convert to the
  // exclusive boundary used by the domain.
  Future<int> getDriverBalance(int driverId, DateTime upTo) async {
    final account = await getDriverAccount(driverId, before: _afterDay(upTo));
    return account.balancePaisa;
  }

  Future<int> getOutstandingAdvance(int driverId, DateTime upTo) async {
    final account = await getDriverAccount(driverId, before: _afterDay(upTo));
    return account.advanceOutstandingPaisa;
  }

  DateTime _afterDay(DateTime value) =>
      DateTime(value.year, value.month, value.day + 1);
}

class VehicleLoanDao extends BaseDao<VehicleLoans, VehicleLoansCompanion> {
  VehicleLoanDao(super.db, super.audit) : super(tableName: 'vehicle_loans');

  @override
  TableInfo get table => db.vehicleLoans;

  @override
  Map<String, dynamic> companionToMap(VehicleLoansCompanion companion) {
    return {
      'vehicle_id': companion.vehicleId.valueOrNull,
      'principal_paisa': companion.principalPaisa.valueOrNull,
      'annual_interest_rate_bps': companion.annualInterestRateBps.valueOrNull,
      'start_date': companion.startDate.valueOrNull?.toIso8601String(),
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
      'principal_paisa': row.principalPaisa,
      'annual_interest_rate_bps': row.annualInterestRateBps,
      'start_date': row.startDate.toIso8601String(),
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  // Get loans for a vehicle
  Stream<List<VehicleLoan>> watchLoansForVehicle(int vehicleId) {
    return (db.select(db.vehicleLoans)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.startDate)]))
        .watch();
  }

  Future<List<VehicleLoan>> getLoansForVehicle(int vehicleId) async {
    return (db.select(db.vehicleLoans)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.startDate)]))
        .get();
  }

  // Get all active loans
  Stream<List<VehicleLoan>> watchActiveLoans() {
    return (db.select(db.vehicleLoans)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.startDate)]))
        .watch();
  }

  Future<List<VehicleLoan>> getActiveLoans() async {
    return (db.select(db.vehicleLoans)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.startDate)]))
        .get();
  }

  // Get loan outstanding principal
  Future<int> getLoanOutstanding(int loanId, DateTime upTo) async {
    final loan = await getById(loanId);
    if (loan == null) return 0;

    final installments = await (db.select(db.loanInstallments)
          ..where((t) =>
              t.loanId.equals(loanId) &
              t.deletedAt.isNull() &
              t.installmentDate.isSmallerOrEqualValue(upTo)))
        .get();

    final totalPrincipalPaid =
        installments.fold(0, (sum, i) => sum + i.principalPortionPaisa);
    final remaining = loan.principalPaisa - totalPrincipalPaid;
    return remaining < 0 ? 0 : remaining;
  }

  /// Latest non-deleted installment date on or before [upTo], if any.
  ///
  /// Used by the suggested-interest helper: interest accrues from the later of
  /// the loan start date and the last installment.
  Future<DateTime?> getLatestInstallmentDate(
    int loanId,
    DateTime upTo,
  ) async {
    final rows = await (db.select(db.loanInstallments)
          ..where((t) =>
              t.loanId.equals(loanId) &
              t.deletedAt.isNull() &
              t.installmentDate.isSmallerOrEqualValue(upTo))
          ..orderBy([(t) => OrderingTerm.desc(t.installmentDate)])
          ..limit(1))
        .get();
    return rows.isEmpty ? null : rows.first.installmentDate;
  }
}

class LoanInstallmentDao
    extends BaseDao<LoanInstallments, LoanInstallmentsCompanion> {
  LoanInstallmentDao(super.db, super.audit)
      : super(tableName: 'loan_installments');

  @override
  TableInfo get table => db.loanInstallments;

  @override
  Map<String, dynamic> companionToMap(LoanInstallmentsCompanion companion) {
    return {
      'loan_id': companion.loanId.valueOrNull,
      'installment_date':
          companion.installmentDate.valueOrNull?.toIso8601String(),
      'total_paid_paisa': companion.totalPaidPaisa.valueOrNull,
      'principal_portion_paisa': companion.principalPortionPaisa.valueOrNull,
      'interest_portion_paisa': companion.interestPortionPaisa.valueOrNull,
      'note': companion.note.valueOrNull,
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
      'loan_id': row.loanId,
      'installment_date': row.installmentDate.toIso8601String(),
      'total_paid_paisa': row.totalPaidPaisa,
      'principal_portion_paisa': row.principalPortionPaisa,
      'interest_portion_paisa': row.interestPortionPaisa,
      'note': row.note,
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  // Get installments for a loan
  Stream<List<LoanInstallment>> watchInstallmentsForLoan(int loanId) {
    return (db.select(db.loanInstallments)
          ..where((t) => t.loanId.equals(loanId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.installmentDate)]))
        .watch();
  }

  Future<List<LoanInstallment>> getInstallmentsForLoan(int loanId) async {
    return (db.select(db.loanInstallments)
          ..where((t) => t.loanId.equals(loanId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.installmentDate)]))
        .get();
  }

  // Get total interest paid for a loan up to a date
  Future<int> getTotalInterestPaid(int loanId, DateTime upTo) async {
    final installments = await (db.select(db.loanInstallments)
          ..where((t) =>
              t.loanId.equals(loanId) &
              t.deletedAt.isNull() &
              t.installmentDate.isSmallerOrEqualValue(upTo)))
        .get();
    return installments.fold<int>(0, (sum, i) => sum + i.interestPortionPaisa);
  }

  // Get total principal paid for a loan up to a date
  Future<int> getTotalPrincipalPaid(int loanId, DateTime upTo) async {
    final installments = await (db.select(db.loanInstallments)
          ..where((t) =>
              t.loanId.equals(loanId) &
              t.deletedAt.isNull() &
              t.installmentDate.isSmallerOrEqualValue(upTo)))
        .get();
    return installments.fold<int>(0, (sum, i) => sum + i.principalPortionPaisa);
  }

  // Get loan schedule for a vehicle
  Future<List<LoanScheduleEntry>> getLoanScheduleForVehicle(
      int vehicleId) async {
    final loans = await (db.select(db.vehicleLoans)
          ..where((t) => t.vehicleId.equals(vehicleId) & t.deletedAt.isNull()))
        .get();
    final entries = <LoanScheduleEntry>[];

    for (final loan in loans) {
      final installments = await getInstallmentsForLoan(loan.id);
      int outstanding = loan.principalPaisa;

      for (final inst in installments) {
        outstanding -= inst.principalPortionPaisa;
        if (outstanding < 0) outstanding = 0;
        entries.add(LoanScheduleEntry(
          loanId: loan.id,
          date: inst.installmentDate,
          totalPaid: inst.totalPaidPaisa,
          principal: inst.principalPortionPaisa,
          interest: inst.interestPortionPaisa,
          outstanding: outstanding,
        ));
      }

      // Add current outstanding if no installments yet
      if (installments.isEmpty) {
        entries.add(LoanScheduleEntry(
          loanId: loan.id,
          date: loan.startDate,
          totalPaid: 0,
          principal: 0,
          interest: 0,
          outstanding: loan.principalPaisa,
        ));
      }
    }

    entries.sort((a, b) => a.date.compareTo(b.date));
    return entries;
  }
}

class LoanScheduleEntry {
  final int loanId;
  final DateTime date;
  final int totalPaid;
  final int principal;
  final int interest;
  final int outstanding;

  LoanScheduleEntry({
    required this.loanId,
    required this.date,
    required this.totalPaid,
    required this.principal,
    required this.interest,
    required this.outstanding,
  });
}
