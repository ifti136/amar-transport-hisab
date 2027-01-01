import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/db/daos/driver_loan_dao.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart' as ledger;

/// Driver Transaction DAO provider
final driverTransactionDaoProvider = Provider<DriverTransactionDao>((ref) {
  final db = ref.watch(databaseProvider);
  final audit = ref.watch(auditServiceProvider);
  return DriverTransactionDao(db, audit);
});

/// Vehicle Loan DAO provider
final vehicleLoanDaoProvider = Provider<VehicleLoanDao>((ref) {
  final db = ref.watch(databaseProvider);
  final audit = ref.watch(auditServiceProvider);
  return VehicleLoanDao(db, audit);
});

/// Loan Installment DAO provider
final loanInstallmentDaoProvider = Provider<LoanInstallmentDao>((ref) {
  final db = ref.watch(databaseProvider);
  final audit = ref.watch(auditServiceProvider);
  return LoanInstallmentDao(db, audit);
});

/// Stream of driver transactions
final driverTransactionsProvider =
    StreamProvider.family<List<DriverTransaction>, int>((ref, driverId) {
  final dao = ref.watch(driverTransactionDaoProvider);
  return dao.watchTransactionsForDriver(driverId);
});

/// All-time driver account. The forward-looking breakdown is shared by the
/// ledger screen and pay-salary sheet.
final driverAccountProvider =
    FutureProvider.family<ledger.DriverAccount, int>((ref, driverId) async {
  final dao = ref.watch(driverTransactionDaoProvider);
  return dao.getDriverAccount(driverId);
});

/// Driver ledger for a half-open range. The UI converts its inclusive end date.
final driverLedgerProvider = FutureProvider.family<ledger.DriverLedgerResult,
    DriverLedgerFilter>((ref, filter) async {
  final dao = ref.watch(driverTransactionDaoProvider);
  final toExclusive =
      DateTime(filter.to.year, filter.to.month, filter.to.day + 1);
  return dao.getDriverLedger(filter.driverId, filter.from, toExclusive);
});

class DriverLedgerFilter {
  final int driverId;
  final DateTime from;
  final DateTime to;

  const DriverLedgerFilter({
    required this.driverId,
    required this.from,
    required this.to,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriverLedgerFilter &&
          runtimeType == other.runtimeType &&
          driverId == other.driverId &&
          from == other.from &&
          to == other.to;

  @override
  int get hashCode => Object.hash(driverId, from, to);
}

/// Provider for driver balance (inclusive end date)
final driverBalanceProvider =
    FutureProvider.family<int, DriverBalanceFilter>((ref, filter) async {
  final dao = ref.watch(driverTransactionDaoProvider);
  return dao.getDriverBalance(filter.driverId, filter.upTo);
});

class DriverBalanceFilter {
  final int driverId;
  final DateTime upTo;

  const DriverBalanceFilter({
    required this.driverId,
    required this.upTo,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriverBalanceFilter &&
          runtimeType == other.runtimeType &&
          driverId == other.driverId &&
          upTo == other.upTo;

  @override
  int get hashCode => Object.hash(driverId, upTo);
}

/// Provider for outstanding advance (inclusive end date)
final outstandingAdvanceProvider =
    FutureProvider.family<int, OutstandingAdvanceFilter>((ref, filter) async {
  final dao = ref.watch(driverTransactionDaoProvider);
  return dao.getOutstandingAdvance(filter.driverId, filter.upTo);
});

/// Provider for driver loan balance
final driverLoanBalanceProvider =
    FutureProvider.family<int, int>((ref, driverId) async {
  final account = await ref.watch(driverAccountProvider(driverId).future);
  return account.loanOutstandingPaisa;
});

class OutstandingAdvanceFilter {
  final int driverId;
  final DateTime upTo;

  const OutstandingAdvanceFilter({
    required this.driverId,
    required this.upTo,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutstandingAdvanceFilter &&
          runtimeType == other.runtimeType &&
          driverId == other.driverId &&
          upTo == other.upTo;

  @override
  int get hashCode => Object.hash(driverId, upTo);
}

/// Provider for loan schedule
final loanScheduleProvider =
    FutureProvider.family<List<LoanScheduleEntry>, int>((ref, vehicleId) async {
  final dao = ref.watch(loanInstallmentDaoProvider);
  return dao.getLoanScheduleForVehicle(vehicleId);
});

/// Provider for loan outstanding
final loanOutstandingProvider =
    FutureProvider.family<int, LoanOutstandingFilter>((ref, filter) async {
  final dao = ref.watch(vehicleLoanDaoProvider);
  return dao.getLoanOutstanding(filter.loanId, filter.upTo);
});

class LoanOutstandingFilter {
  final int loanId;
  final DateTime upTo;

  const LoanOutstandingFilter({
    required this.loanId,
    required this.upTo,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanOutstandingFilter &&
          other.loanId == loanId &&
          other.upTo == upTo;

  @override
  int get hashCode => Object.hash(loanId, upTo);
}
