import 'dart:math' as math;

// Plain row types and the single source of truth for every money formula.
//
// This library is pure Dart: no Drift, no Flutter. Callers map database rows
// to these types and pass them in; the UI only formats the results.

// ---------------------------------------------------------------------------
// Date helpers
// ---------------------------------------------------------------------------

/// Business dates are calendar dates. Time-of-day is ignored everywhere.
DateTime businessDate(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Calendar-day difference between an expiry date and today.
///
/// Both sides are reduced to their date parts and normalised to UTC before
/// subtraction, so a 23/25-hour DST day cannot truncate the result. Positive
/// means days remain, `0` means the document is valid through today, and a
/// negative value means it has expired.
int daysUntil(DateTime expiry, DateTime today) {
  final expiryDay = DateTime.utc(expiry.year, expiry.month, expiry.day);
  final todayDay = DateTime.utc(today.year, today.month, today.day);
  return expiryDay.difference(todayDay).inDays;
}

bool _inRange(DateTime value, DateTime? from, DateTime? toExclusive) {
  final day = businessDate(value);
  if (from != null && day.isBefore(businessDate(from))) return false;
  if (toExclusive != null && !day.isBefore(businessDate(toExclusive))) {
    return false;
  }
  return true;
}

bool _before(DateTime value, DateTime? before) {
  if (before == null) return true;
  return businessDate(value).isBefore(businessDate(before));
}

// ---------------------------------------------------------------------------
// Row types
// ---------------------------------------------------------------------------

class TripRow {
  final int id;
  final int vehicleId;
  final int driverId;
  final int? customerId;
  final DateTime tripDate;
  final int agreedFarePaisa;
  final int advancePaisa;
  final int refundedPaisa;
  final DateTime? refundDate;
  final String status;
  final DateTime? deletedAt;

  const TripRow({
    required this.id,
    required this.vehicleId,
    required this.driverId,
    required this.customerId,
    required this.tripDate,
    required this.agreedFarePaisa,
    required this.advancePaisa,
    required this.status,
    this.refundedPaisa = 0,
    this.refundDate,
    this.deletedAt,
  });
}

class PaymentRow {
  final int id;
  final int tripId;
  final int? customerId;
  final int amountPaisa;
  final DateTime paymentDate;
  final DateTime? deletedAt;

  const PaymentRow({
    required this.id,
    required this.tripId,
    required this.customerId,
    required this.amountPaisa,
    required this.paymentDate,
    this.deletedAt,
  });
}

class ExpenseRow {
  final int id;
  final int vehicleId;
  final int? tripId;
  final String category;
  final int amountPaisa;
  final DateTime expenseDate;
  final DateTime? deletedAt;

  const ExpenseRow({
    required this.id,
    required this.vehicleId,
    this.tripId,
    required this.category,
    required this.amountPaisa,
    required this.expenseDate,
    this.deletedAt,
  });
}

class DriverTxnRow {
  final int id;
  final int driverId;
  final String type;
  final int amountPaisa;
  final DateTime transactionDate;
  final DateTime? deletedAt;

  const DriverTxnRow({
    required this.id,
    required this.driverId,
    required this.type,
    required this.amountPaisa,
    required this.transactionDate,
    this.deletedAt,
  });
}

class LoanRow {
  final int id;
  final int vehicleId;
  final int principalPaisa;
  final int annualInterestRateBps;
  final DateTime startDate;
  final DateTime? deletedAt;

  const LoanRow({
    required this.id,
    required this.vehicleId,
    required this.principalPaisa,
    required this.annualInterestRateBps,
    required this.startDate,
    this.deletedAt,
  });
}

class InstallmentRow {
  final int id;
  final int loanId;
  final DateTime installmentDate;
  final int totalPaidPaisa;
  final int principalPortionPaisa;
  final int interestPortionPaisa;
  final DateTime? deletedAt;

  const InstallmentRow({
    required this.id,
    required this.loanId,
    required this.installmentDate,
    required this.totalPaidPaisa,
    required this.principalPortionPaisa,
    required this.interestPortionPaisa,
    this.deletedAt,
  });
}

class CustomerRow {
  final int id;
  final String name;
  final int openingBalancePaisa;
  final DateTime? deletedAt;

  const CustomerRow({
    required this.id,
    required this.name,
    required this.openingBalancePaisa,
    this.deletedAt,
  });
}

class DriverRow {
  final int id;
  final String name;
  final int monthlySalaryPaisa;
  final String status;
  final DateTime? deletedAt;

  const DriverRow({
    required this.id,
    required this.name,
    required this.monthlySalaryPaisa,
    required this.status,
    this.deletedAt,
  });
}

class VehicleRow {
  final int id;
  final String regNo;
  final String type;
  final String status;
  final DateTime? deletedAt;

  const VehicleRow({
    required this.id,
    required this.regNo,
    required this.type,
    required this.status,
    this.deletedAt,
  });
}

// ---------------------------------------------------------------------------
// Result types
// ---------------------------------------------------------------------------

class TripBalance {
  final bool isBillable;
  final int paidPaisa;
  final int outstandingPaisa;

  const TripBalance({
    required this.isBillable,
    required this.paidPaisa,
    required this.outstandingPaisa,
  });
}

class CustomerAccount {
  final int customerId;
  final int openingBalancePaisa;
  final int billablePaisa;
  final int nonBillableAdvancesPaisa;
  final int nonBillablePaymentsPaisa;
  final int outstandingPaisa;
  final int creditPaisa;

  const CustomerAccount({
    required this.customerId,
    required this.openingBalancePaisa,
    required this.billablePaisa,
    required this.nonBillableAdvancesPaisa,
    required this.nonBillablePaymentsPaisa,
    required this.outstandingPaisa,
    required this.creditPaisa,
  });

  int get balancePaisa => billablePaisa;
}

class CustomerTotals {
  final int outstandingPaisa;
  final int creditPaisa;

  const CustomerTotals({
    required this.outstandingPaisa,
    required this.creditPaisa,
  });
}

class CustomerLedgerEntry {
  final DateTime date;
  final String type;
  final int amountPaisa;
  final int balancePaisa;
  final int? referenceId;

  const CustomerLedgerEntry({
    required this.date,
    required this.type,
    required this.amountPaisa,
    required this.balancePaisa,
    this.referenceId,
  });
}

class CustomerLedgerResult {
  final int customerId;
  final DateTime from;
  final DateTime toExclusive;
  final int openingPaisa;
  final List<CustomerLedgerEntry> entries;
  final int closingPaisa;

  const CustomerLedgerResult({
    required this.customerId,
    required this.from,
    required this.toExclusive,
    required this.openingPaisa,
    required this.entries,
    required this.closingPaisa,
  });
}

class DriverAccount {
  final int driverId;
  final int openingBalancePaisa;
  final int salaryEarnedPaisa;
  final int salaryPaidPaisa;
  final int advanceGivenPaisa;
  final int advanceDeductedPaisa;
  final int loanGivenPaisa;
  final int loanRepaidPaisa;
  final int salaryPendingPaisa;
  final int advanceOutstandingPaisa;
  final int loanOutstandingPaisa;
  final int balancePaisa;

  const DriverAccount({
    required this.driverId,
    required this.openingBalancePaisa,
    required this.salaryEarnedPaisa,
    required this.salaryPaidPaisa,
    required this.advanceGivenPaisa,
    required this.advanceDeductedPaisa,
    required this.loanGivenPaisa,
    required this.loanRepaidPaisa,
    required this.salaryPendingPaisa,
    required this.advanceOutstandingPaisa,
    required this.loanOutstandingPaisa,
    required this.balancePaisa,
  });
}

class DriverLedgerEntry {
  final DateTime date;
  final String type;
  final int amountPaisa;
  final int balancePaisa;
  final int? referenceId;

  /// The original transaction amount. It differs from [amountPaisa] only for
  /// `advance_deducted`, which is a memo row with zero net balance movement.
  final int memoAmountPaisa;

  const DriverLedgerEntry({
    required this.date,
    required this.type,
    required this.amountPaisa,
    required this.balancePaisa,
    this.referenceId,
    int? memoAmountPaisa,
  }) : memoAmountPaisa = memoAmountPaisa ?? amountPaisa;
}

class DriverLedgerResult {
  final int driverId;
  final DateTime from;
  final DateTime toExclusive;
  final int openingPaisa;
  final List<DriverLedgerEntry> entries;
  final int closingPaisa;

  const DriverLedgerResult({
    required this.driverId,
    required this.from,
    required this.toExclusive,
    required this.openingPaisa,
    required this.entries,
    required this.closingPaisa,
  });
}

class CashFlowReport {
  final int openingCashPaisa;
  final int customerCollectionsPaisa;
  final int tripAdvancesPaisa;
  final int tripRefundsPaisa;
  final int driverLoanRepaymentsPaisa;
  final int operatingExpensesPaisa;
  final int driverSalaryPaidPaisa;
  final int driverAdvancesGivenPaisa;
  final int driverLoansGivenPaisa;
  final int vehicleLoanInstallmentsPaisa;
  final int totalReceiptsPaisa;
  final int totalPaymentsPaisa;
  final int netCashPaisa;
  final int closingCashPaisa;

  const CashFlowReport({
    required this.openingCashPaisa,
    required this.customerCollectionsPaisa,
    required this.tripAdvancesPaisa,
    required this.tripRefundsPaisa,
    required this.driverLoanRepaymentsPaisa,
    required this.operatingExpensesPaisa,
    required this.driverSalaryPaidPaisa,
    required this.driverAdvancesGivenPaisa,
    required this.driverLoansGivenPaisa,
    required this.vehicleLoanInstallmentsPaisa,
    required this.totalReceiptsPaisa,
    required this.totalPaymentsPaisa,
    required this.netCashPaisa,
    required this.closingCashPaisa,
  });

  int get openingPaisa => openingCashPaisa;
  int get closingPaisa => closingCashPaisa;
}

class ProfitFigures {
  final int revenuePaisa;
  final int expensePaisa;
  final int operatingProfitPaisa;
  final int salaryExpensePaisa;
  final int loanInterestPaisa;
  final int netProfitPaisa;

  const ProfitFigures({
    required this.revenuePaisa,
    required this.expensePaisa,
    required this.operatingProfitPaisa,
    required this.salaryExpensePaisa,
    required this.loanInterestPaisa,
    required this.netProfitPaisa,
  });
}

class VanProfitFigures {
  final int tripCount;
  final int revenuePaisa;
  final int expensePaisa;
  final int operatingProfitPaisa;
  final int loanInterestPaisa;
  final int netProfitPaisa;

  const VanProfitFigures({
    required this.tripCount,
    required this.revenuePaisa,
    required this.expensePaisa,
    required this.operatingProfitPaisa,
    required this.loanInterestPaisa,
    required this.netProfitPaisa,
  });
}

// ---------------------------------------------------------------------------
// Trip helpers
// ---------------------------------------------------------------------------

bool isBillableTrip(TripRow trip) =>
    trip.deletedAt == null && trip.status == 'completed';

int tripPaidPaisa(int tripId, Iterable<PaymentRow> payments) {
  return payments
      .where((p) => p.deletedAt == null && p.tripId == tripId)
      .fold<int>(0, (sum, p) => sum + p.amountPaisa);
}

TripBalance tripBalance(TripRow trip, Iterable<PaymentRow> payments) {
  final paid = tripPaidPaisa(trip.id, payments);
  return TripBalance(
    isBillable: isBillableTrip(trip),
    paidPaisa: paid,
    // Keep the sign: an overpayment is shown as a negative balance.
    outstandingPaisa: trip.agreedFarePaisa - trip.advancePaisa - paid,
  );
}

// ---------------------------------------------------------------------------
// Customer
// ---------------------------------------------------------------------------

int? _effectiveCustomerId(PaymentRow payment, Map<int, TripRow> tripsById) {
  if (payment.customerId != null) return payment.customerId;
  return tripsById[payment.tripId]?.customerId;
}

CustomerAccount customerAccount({
  required CustomerRow customer,
  required List<TripRow> trips,
  required List<PaymentRow> payments,
}) {
  final tripsById = {for (final trip in trips) trip.id: trip};

  var billableFare = 0;
  var billableAdvance = 0;
  var billablePayments = 0;
  var nonBillableAdvances = 0;
  var nonBillablePayments = 0;
  var refunded = 0;

  for (final trip in trips) {
    if (trip.deletedAt != null || trip.customerId != customer.id) continue;
    if (isBillableTrip(trip)) {
      billableFare += trip.agreedFarePaisa;
      billableAdvance += trip.advancePaisa;
    } else {
      nonBillableAdvances += trip.advancePaisa;
      if (trip.status == 'cancelled' && trip.refundedPaisa > 0) {
        refunded += trip.refundedPaisa;
      }
    }
  }

  for (final payment in payments) {
    if (payment.deletedAt != null) continue;
    if (_effectiveCustomerId(payment, tripsById) != customer.id) continue;
    final trip = tripsById[payment.tripId];
    // A payment on a missing or soft-deleted trip is cash, but it cannot be
    // attached to a receivable until the cascade rules land in Part 2.
    if (trip == null || trip.deletedAt != null) continue;
    if (isBillableTrip(trip)) {
      billablePayments += payment.amountPaisa;
    } else {
      nonBillablePayments += payment.amountPaisa;
    }
  }

  final billable = customer.openingBalancePaisa +
      billableFare -
      billableAdvance -
      billablePayments;
  final outstanding = math.max(0, billable);
  final credit = math.max(
    0,
    math.max(0, -billable) + nonBillableAdvances + nonBillablePayments - refunded,
  );

  return CustomerAccount(
    customerId: customer.id,
    openingBalancePaisa: customer.openingBalancePaisa,
    billablePaisa: billable,
    nonBillableAdvancesPaisa: nonBillableAdvances,
    nonBillablePaymentsPaisa: nonBillablePayments,
    outstandingPaisa: outstanding,
    creditPaisa: credit,
  );
}

CustomerTotals customerTotals({
  required List<CustomerRow> customers,
  required List<TripRow> trips,
  required List<PaymentRow> payments,
}) {
  var outstanding = 0;
  var credit = 0;
  for (final customer in customers) {
    if (customer.deletedAt != null) continue;
    final account = customerAccount(
      customer: customer,
      trips: trips,
      payments: payments,
    );
    outstanding += account.outstandingPaisa;
    credit += account.creditPaisa;
  }
  return CustomerTotals(outstandingPaisa: outstanding, creditPaisa: credit);
}

/// Money still owed back to customers on cancelled trips.
///
/// A cancelled trip returns its advance plus any payments received, less
/// refunds already recorded. Non-positive rows are settled.
int tripRefundDuePaisa({
  required List<TripRow> trips,
  required List<PaymentRow> payments,
}) {
  final paidByTrip = <int, int>{};
  for (final payment in payments) {
    if (payment.deletedAt != null) continue;
    paidByTrip[payment.tripId] =
        (paidByTrip[payment.tripId] ?? 0) + payment.amountPaisa;
  }

  var total = 0;
  for (final trip in trips) {
    if (trip.deletedAt != null || trip.status != 'cancelled') continue;
    final received = trip.advancePaisa + (paidByTrip[trip.id] ?? 0);
    final due = received - trip.refundedPaisa;
    if (due > 0) total += due;
  }
  return total;
}

CustomerLedgerResult customerLedger({
  required CustomerRow customer,
  required List<TripRow> trips,
  required List<PaymentRow> payments,
  required DateTime from,
  required DateTime toExclusive,
}) {
  final tripsById = {for (final trip in trips) trip.id: trip};
  final fromDay = businessDate(from);

  var opening = customer.openingBalancePaisa;

  // Net of every activity before the range starts. This is the only place the
  // customer's opening balance is counted.
  for (final trip in trips) {
    if (trip.deletedAt != null || trip.customerId != customer.id) continue;
    if (_before(trip.tripDate, fromDay)) {
      if (isBillableTrip(trip)) {
        opening += trip.agreedFarePaisa - trip.advancePaisa;
      } else {
        opening -= trip.advancePaisa;
      }
    }
    if (trip.status == 'cancelled' &&
        trip.refundedPaisa > 0 &&
        _before(trip.refundDate ?? trip.tripDate, fromDay)) {
      opening += trip.refundedPaisa;
    }
  }
  for (final payment in payments) {
    if (payment.deletedAt != null) continue;
    if (_effectiveCustomerId(payment, tripsById) != customer.id) continue;
    final trip = tripsById[payment.tripId];
    if (trip == null || trip.deletedAt != null) continue;
    if (_before(payment.paymentDate, fromDay)) {
      opening -= payment.amountPaisa;
    }
  }

  final lines = <CustomerLedgerEntry>[];

  for (final trip in trips) {
    if (trip.deletedAt != null || trip.customerId != customer.id) continue;
    if (_inRange(trip.tripDate, fromDay, toExclusive)) {
      final day = businessDate(trip.tripDate);
      if (isBillableTrip(trip)) {
        lines.add(CustomerLedgerEntry(
          date: day,
          type: 'trip_fare',
          amountPaisa: trip.agreedFarePaisa,
          balancePaisa: 0,
          referenceId: trip.id,
        ));
      }
      if (trip.advancePaisa != 0) {
        lines.add(CustomerLedgerEntry(
          date: day,
          type: 'trip_advance',
          amountPaisa: -trip.advancePaisa,
          balancePaisa: 0,
          referenceId: trip.id,
        ));
      }
    }
    if (trip.status == 'cancelled' && trip.refundedPaisa > 0) {
      final refundDay = trip.refundDate ?? trip.tripDate;
      if (_inRange(refundDay, fromDay, toExclusive)) {
        lines.add(CustomerLedgerEntry(
          date: businessDate(refundDay),
          type: 'trip_refund',
          amountPaisa: trip.refundedPaisa,
          balancePaisa: 0,
          referenceId: trip.id,
        ));
      }
    }
  }

  for (final payment in payments) {
    if (payment.deletedAt != null) continue;
    if (_effectiveCustomerId(payment, tripsById) != customer.id) continue;
    final trip = tripsById[payment.tripId];
    if (trip == null || trip.deletedAt != null) continue;
    if (!_inRange(payment.paymentDate, fromDay, toExclusive)) continue;
    lines.add(CustomerLedgerEntry(
      date: businessDate(payment.paymentDate),
      type: 'payment',
      amountPaisa: -payment.amountPaisa,
      balancePaisa: 0,
      referenceId: payment.id,
    ));
  }

  const order = {
    'trip_fare': 0,
    'trip_advance': 1,
    'payment': 2,
    'trip_refund': 3,
  };
  lines.sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) return byDate;
    final byType = (order[a.type] ?? 9).compareTo(order[b.type] ?? 9);
    if (byType != 0) return byType;
    return (a.referenceId ?? 0).compareTo(b.referenceId ?? 0);
  });

  final entries = <CustomerLedgerEntry>[];
  var running = opening;
  if (opening != 0) {
    entries.add(CustomerLedgerEntry(
      date: fromDay,
      type: 'opening_balance',
      amountPaisa: opening,
      balancePaisa: opening,
    ));
  }
  for (final line in lines) {
    running += line.amountPaisa;
    entries.add(CustomerLedgerEntry(
      date: line.date,
      type: line.type,
      amountPaisa: line.amountPaisa,
      balancePaisa: running,
      referenceId: line.referenceId,
    ));
  }

  return CustomerLedgerResult(
    customerId: customer.id,
    from: fromDay,
    toExclusive: businessDate(toExclusive),
    openingPaisa: opening,
    entries: entries,
    closingPaisa: running,
  );
}

// ---------------------------------------------------------------------------
// Driver
// ---------------------------------------------------------------------------

/// Signed balance movement of a driver transaction.
///
/// Positive = the company owes the driver more.
/// `advance_deducted` is a memo row: it reduces both salary pending and the
/// outstanding advance, so its net effect on the displayed balance is zero.
int driverTransactionDelta(DriverTxnRow txn) {
  switch (txn.type) {
    case 'salary_earned':
      return txn.amountPaisa;
    case 'salary_paid':
      return -txn.amountPaisa;
    case 'advance_given':
      return -txn.amountPaisa;
    case 'advance_deducted':
      return 0;
    case 'loan_given':
      return -txn.amountPaisa;
    case 'loan_repaid':
      return txn.amountPaisa;
    case 'opening_balance':
      return txn.amountPaisa;
    default:
      return 0;
  }
}

DriverAccount driverAccount({
  required int driverId,
  required List<DriverTxnRow> transactions,
  DateTime? before,
}) {
  var opening = 0;
  var earned = 0;
  var paid = 0;
  var advanceGiven = 0;
  var advanceDeducted = 0;
  var loanGiven = 0;
  var loanRepaid = 0;

  for (final txn in transactions) {
    if (txn.deletedAt != null || txn.driverId != driverId) continue;
    // Opening balances are included in every range until A26 fixes their date.
    if (txn.type != 'opening_balance' &&
        !_before(txn.transactionDate, before)) {
      continue;
    }
    switch (txn.type) {
      case 'opening_balance':
        opening += txn.amountPaisa;
        break;
      case 'salary_earned':
        earned += txn.amountPaisa;
        break;
      case 'salary_paid':
        paid += txn.amountPaisa;
        break;
      case 'advance_given':
        advanceGiven += txn.amountPaisa;
        break;
      case 'advance_deducted':
        advanceDeducted += txn.amountPaisa;
        break;
      case 'loan_given':
        loanGiven += txn.amountPaisa;
        break;
      case 'loan_repaid':
        loanRepaid += txn.amountPaisa;
        break;
    }
  }

  // Raw canonical formulas (docs/AGENT_REPORT.md §3.4): no clamping, so an
  // overpaid salary or an over-deduction stays visible as a negative figure
  // and the balance matches the driver ledger.
  final salaryPending = earned - paid - advanceDeducted;
  final advanceOutstanding = advanceGiven - advanceDeducted;
  final loanOutstanding = loanGiven - loanRepaid;
  final balance =
      opening + salaryPending - advanceOutstanding - loanOutstanding;

  return DriverAccount(
    driverId: driverId,
    openingBalancePaisa: opening,
    salaryEarnedPaisa: earned,
    salaryPaidPaisa: paid,
    advanceGivenPaisa: advanceGiven,
    advanceDeductedPaisa: advanceDeducted,
    loanGivenPaisa: loanGiven,
    loanRepaidPaisa: loanRepaid,
    salaryPendingPaisa: salaryPending,
    advanceOutstandingPaisa: advanceOutstanding,
    loanOutstandingPaisa: loanOutstanding,
    balancePaisa: balance,
  );
}

DriverLedgerResult driverLedger({
  required int driverId,
  required List<DriverTxnRow> transactions,
  required DateTime from,
  required DateTime toExclusive,
}) {
  final fromDay = businessDate(from);

  var opening = 0;
  for (final txn in transactions) {
    if (txn.deletedAt != null || txn.driverId != driverId) continue;
    if (txn.type == 'opening_balance') {
      opening += txn.amountPaisa;
    } else if (_before(txn.transactionDate, fromDay)) {
      opening += driverTransactionDelta(txn);
    }
  }

  final period = transactions
      .where((txn) =>
          txnIsVisible(txn, driverId) &&
          txn.type != 'opening_balance' &&
          _inRange(txn.transactionDate, fromDay, toExclusive))
      .toList()
    ..sort((a, b) {
      final byDate = businessDate(a.transactionDate)
          .compareTo(businessDate(b.transactionDate));
      if (byDate != 0) return byDate;
      final byType = a.type.compareTo(b.type);
      if (byType != 0) return byType;
      return a.id.compareTo(b.id);
    });

  final entries = <DriverLedgerEntry>[];
  var running = opening;
  if (opening != 0) {
    entries.add(DriverLedgerEntry(
      date: fromDay,
      type: 'opening_balance',
      amountPaisa: opening,
      balancePaisa: opening,
    ));
  }
  for (final txn in period) {
    final delta = driverTransactionDelta(txn);
    running += delta;
    entries.add(DriverLedgerEntry(
      date: businessDate(txn.transactionDate),
      type: txn.type,
      amountPaisa: delta,
      balancePaisa: running,
      referenceId: txn.id,
      memoAmountPaisa: txn.amountPaisa,
    ));
  }

  return DriverLedgerResult(
    driverId: driverId,
    from: fromDay,
    toExclusive: businessDate(toExclusive),
    openingPaisa: opening,
    entries: entries,
    closingPaisa: running,
  );
}

bool txnIsVisible(DriverTxnRow txn, int driverId) =>
    txn.deletedAt == null && txn.driverId == driverId;

int totalDriverBalance({
  required List<DriverRow> drivers,
  required List<DriverTxnRow> transactions,
}) {
  var total = 0;
  for (final driver in drivers) {
    if (driver.deletedAt != null) continue;
    total += driverAccount(
      driverId: driver.id,
      transactions: transactions,
    ).balancePaisa;
  }
  return total;
}

// ---------------------------------------------------------------------------
// Loans
// ---------------------------------------------------------------------------

int totalLoanOutstanding({
  required List<LoanRow> loans,
  required List<InstallmentRow> installments,
}) {
  final activeLoans = loans.where((l) => l.deletedAt == null).toList();
  final loanIds = activeLoans.map((l) => l.id).toSet();
  final principal =
      activeLoans.fold<int>(0, (sum, l) => sum + l.principalPaisa);
  final principalPaid = installments
      .where((i) => i.deletedAt == null && loanIds.contains(i.loanId))
      .fold<int>(0, (sum, i) => sum + i.principalPortionPaisa);
  return math.max(0, principal - principalPaid);
}

// ---------------------------------------------------------------------------
// Cash
// ---------------------------------------------------------------------------

class _CashParts {
  int customerCollections = 0;
  int tripAdvances = 0;
  int tripRefunds = 0;
  int driverLoanRepayments = 0;
  int operatingExpenses = 0;
  int driverSalaryPaid = 0;
  int driverAdvancesGiven = 0;
  int driverLoansGiven = 0;
  int vehicleLoanInstallments = 0;

  int get receipts => customerCollections + tripAdvances + driverLoanRepayments;
  int get payments =>
      operatingExpenses +
      tripRefunds +
      driverSalaryPaid +
      driverAdvancesGiven +
      driverLoansGiven +
      vehicleLoanInstallments;
  int get net => receipts - payments;
}

_CashParts _cashParts({
  required List<TripRow> trips,
  required List<PaymentRow> payments,
  required List<ExpenseRow> expenses,
  required List<DriverTxnRow> driverTransactions,
  required List<LoanRow> loans,
  required List<InstallmentRow> installments,
  DateTime? from,
  DateTime? toExclusive,
  int? vehicleId,
}) {
  final activeTrips = trips
      .where((t) =>
          t.deletedAt == null &&
          (vehicleId == null || t.vehicleId == vehicleId))
      .toList();
  final tripIds = activeTrips.map((t) => t.id).toSet();

  final activeLoans = loans
      .where((l) =>
          l.deletedAt == null &&
          (vehicleId == null || l.vehicleId == vehicleId))
      .toList();
  final loanIds = activeLoans.map((l) => l.id).toSet();

  final parts = _CashParts();

  for (final trip in activeTrips) {
    if (_inRange(trip.tripDate, from, toExclusive)) {
      parts.tripAdvances += trip.advancePaisa;
    }
    if (trip.refundedPaisa > 0 &&
        _inRange(trip.refundDate ?? trip.tripDate, from, toExclusive)) {
      parts.tripRefunds += trip.refundedPaisa;
    }
  }

  for (final payment in payments) {
    if (payment.deletedAt != null) continue;
    if (vehicleId != null && !tripIds.contains(payment.tripId)) continue;
    if (_inRange(payment.paymentDate, from, toExclusive)) {
      parts.customerCollections += payment.amountPaisa;
    }
  }

  for (final expense in expenses) {
    if (expense.deletedAt != null) continue;
    if (vehicleId != null && expense.vehicleId != vehicleId) continue;
    if (_inRange(expense.expenseDate, from, toExclusive)) {
      parts.operatingExpenses += expense.amountPaisa;
    }
  }

  // Driver transactions carry no vehicle, so they are global only.
  if (vehicleId == null) {
    for (final txn in driverTransactions) {
      if (txn.deletedAt != null) continue;
      if (!_inRange(txn.transactionDate, from, toExclusive)) continue;
      switch (txn.type) {
        case 'loan_repaid':
          parts.driverLoanRepayments += txn.amountPaisa;
          break;
        case 'salary_paid':
          parts.driverSalaryPaid += txn.amountPaisa;
          break;
        case 'advance_given':
          parts.driverAdvancesGiven += txn.amountPaisa;
          break;
        case 'loan_given':
          parts.driverLoansGiven += txn.amountPaisa;
          break;
      }
    }
  }

  for (final installment in installments) {
    if (installment.deletedAt != null) continue;
    if (!loanIds.contains(installment.loanId)) continue;
    if (_inRange(installment.installmentDate, from, toExclusive)) {
      parts.vehicleLoanInstallments += installment.totalPaidPaisa;
    }
  }

  return parts;
}

CashFlowReport cashFlowReport({
  required int openingCashPaisa,
  required List<TripRow> trips,
  required List<PaymentRow> payments,
  required List<ExpenseRow> expenses,
  required List<DriverTxnRow> driverTransactions,
  required List<LoanRow> loans,
  required List<InstallmentRow> installments,
  DateTime? from,
  DateTime? toExclusive,
  int? vehicleId,
}) {
  final opening = from == null
      ? openingCashPaisa
      : openingCashPaisa +
          _cashParts(
            trips: trips,
            payments: payments,
            expenses: expenses,
            driverTransactions: driverTransactions,
            loans: loans,
            installments: installments,
            toExclusive: from,
            vehicleId: vehicleId,
          ).net;

  final period = _cashParts(
    trips: trips,
    payments: payments,
    expenses: expenses,
    driverTransactions: driverTransactions,
    loans: loans,
    installments: installments,
    from: from,
    toExclusive: toExclusive,
    vehicleId: vehicleId,
  );

  return CashFlowReport(
    openingCashPaisa: opening,
    customerCollectionsPaisa: period.customerCollections,
    tripAdvancesPaisa: period.tripAdvances,
    tripRefundsPaisa: period.tripRefunds,
    driverLoanRepaymentsPaisa: period.driverLoanRepayments,
    operatingExpensesPaisa: period.operatingExpenses,
    driverSalaryPaidPaisa: period.driverSalaryPaid,
    driverAdvancesGivenPaisa: period.driverAdvancesGiven,
    driverLoansGivenPaisa: period.driverLoansGiven,
    vehicleLoanInstallmentsPaisa: period.vehicleLoanInstallments,
    totalReceiptsPaisa: period.receipts,
    totalPaymentsPaisa: period.payments,
    netCashPaisa: period.net,
    closingCashPaisa: opening + period.net,
  );
}

// ---------------------------------------------------------------------------
// Profit
// ---------------------------------------------------------------------------

ProfitFigures profitFigures({
  required List<TripRow> trips,
  required List<ExpenseRow> expenses,
  required List<DriverTxnRow> driverTransactions,
  required List<LoanRow> loans,
  required List<InstallmentRow> installments,
  DateTime? from,
  DateTime? toExclusive,
}) {
  var revenue = 0;
  for (final trip in trips) {
    if (!isBillableTrip(trip)) continue;
    if (!_inRange(trip.tripDate, from, toExclusive)) continue;
    revenue += trip.agreedFarePaisa;
  }

  var expenseTotal = 0;
  for (final expense in expenses) {
    if (expense.deletedAt != null) continue;
    if (!_inRange(expense.expenseDate, from, toExclusive)) continue;
    expenseTotal += expense.amountPaisa;
  }

  var salaryExpense = 0;
  for (final txn in driverTransactions) {
    if (txn.deletedAt != null || txn.type != 'salary_earned') continue;
    if (!_inRange(txn.transactionDate, from, toExclusive)) continue;
    salaryExpense += txn.amountPaisa;
  }

  final activeLoanIds =
      loans.where((l) => l.deletedAt == null).map((l) => l.id).toSet();
  var interest = 0;
  for (final installment in installments) {
    if (installment.deletedAt != null) continue;
    if (!activeLoanIds.contains(installment.loanId)) continue;
    if (!_inRange(installment.installmentDate, from, toExclusive)) continue;
    interest += installment.interestPortionPaisa;
  }

  final operating = revenue - expenseTotal;
  return ProfitFigures(
    revenuePaisa: revenue,
    expensePaisa: expenseTotal,
    operatingProfitPaisa: operating,
    salaryExpensePaisa: salaryExpense,
    loanInterestPaisa: interest,
    netProfitPaisa: operating - salaryExpense - interest,
  );
}

VanProfitFigures vanProfitFigures({
  required int vehicleId,
  required List<TripRow> trips,
  required List<ExpenseRow> expenses,
  required List<LoanRow> loans,
  required List<InstallmentRow> installments,
  DateTime? from,
  DateTime? toExclusive,
}) {
  var tripCount = 0;
  var revenue = 0;
  for (final trip in trips) {
    if (!isBillableTrip(trip) || trip.vehicleId != vehicleId) continue;
    if (!_inRange(trip.tripDate, from, toExclusive)) continue;
    tripCount++;
    revenue += trip.agreedFarePaisa;
  }

  var expenseTotal = 0;
  for (final expense in expenses) {
    if (expense.deletedAt != null || expense.vehicleId != vehicleId) continue;
    if (!_inRange(expense.expenseDate, from, toExclusive)) continue;
    expenseTotal += expense.amountPaisa;
  }

  final loanIds = loans
      .where((l) => l.deletedAt == null && l.vehicleId == vehicleId)
      .map((l) => l.id)
      .toSet();
  var interest = 0;
  for (final installment in installments) {
    if (installment.deletedAt != null) continue;
    if (!loanIds.contains(installment.loanId)) continue;
    if (!_inRange(installment.installmentDate, from, toExclusive)) continue;
    interest += installment.interestPortionPaisa;
  }

  final operating = revenue - expenseTotal;
  return VanProfitFigures(
    tripCount: tripCount,
    revenuePaisa: revenue,
    expensePaisa: expenseTotal,
    operatingProfitPaisa: operating,
    loanInterestPaisa: interest,
    netProfitPaisa: operating - interest,
  );
}
