import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';

TripRow trip({
  int id = 1,
  int vehicleId = 1,
  int? customerId,
  int fare = 0,
  int advance = 0,
  int refunded = 0,
  DateTime? refundDate,
  String status = 'completed',
  DateTime? date,
  DateTime? deletedAt,
}) {
  return TripRow(
    id: id,
    vehicleId: vehicleId,
    driverId: 1,
    customerId: customerId,
    tripDate: date ?? DateTime(2026, 1, 10),
    agreedFarePaisa: fare,
    advancePaisa: advance,
    refundedPaisa: refunded,
    refundDate: refundDate,
    status: status,
    deletedAt: deletedAt,
  );
}

PaymentRow payment({
  int id = 1,
  int tripId = 1,
  int? customerId,
  int amount = 0,
  DateTime? date,
  DateTime? deletedAt,
}) {
  return PaymentRow(
    id: id,
    tripId: tripId,
    customerId: customerId,
    amountPaisa: amount,
    paymentDate: date ?? DateTime(2026, 1, 15),
    deletedAt: deletedAt,
  );
}

ExpenseRow expense({
  int id = 1,
  int vehicleId = 1,
  int? tripId,
  int amount = 0,
  DateTime? date,
  DateTime? deletedAt,
}) {
  return ExpenseRow(
    id: id,
    vehicleId: vehicleId,
    tripId: tripId,
    category: 'toll',
    amountPaisa: amount,
    expenseDate: date ?? DateTime(2026, 1, 20),
    deletedAt: deletedAt,
  );
}

DriverTxnRow driverTxn({
  int id = 1,
  int driverId = 1,
  required String type,
  int amount = 0,
  DateTime? date,
  DateTime? deletedAt,
}) {
  return DriverTxnRow(
    id: id,
    driverId: driverId,
    type: type,
    amountPaisa: amount,
    transactionDate: date ?? DateTime(2026, 1, 5),
    deletedAt: deletedAt,
  );
}

LoanRow loan({
  int id = 1,
  int vehicleId = 1,
  int principal = 100000,
}) {
  return LoanRow(
    id: id,
    vehicleId: vehicleId,
    principalPaisa: principal,
    annualInterestRateBps: 0,
    startDate: DateTime(2026, 1, 1),
  );
}

InstallmentRow installment({
  int id = 1,
  int loanId = 1,
  int paid = 0,
  int principal = 0,
  int interest = 0,
  DateTime? date,
}) {
  return InstallmentRow(
    id: id,
    loanId: loanId,
    installmentDate: date ?? DateTime(2026, 1, 25),
    totalPaidPaisa: paid,
    principalPortionPaisa: principal,
    interestPortionPaisa: interest,
  );
}

CustomerRow customer({int id = 1, int opening = 0}) =>
    CustomerRow(id: id, name: 'Customer $id', openingBalancePaisa: opening);

DriverRow driver({int id = 1}) => DriverRow(
      id: id,
      name: 'Driver $id',
      monthlySalaryPaisa: 0,
      status: 'active',
    );

void main() {
  test('A1: cash and profit are different and both reconcile', () {
    final trips = [trip(id: 1, fare: 200000, advance: 50000)];
    final payments = [payment(amount: 100000)];
    final expenses = [expense(amount: 40000)];
    final driverTransactions = [
      driverTxn(
          id: 1,
          type: 'salary_earned',
          amount: 30000,
          date: DateTime(2026, 1, 31)),
      driverTxn(id: 2, type: 'salary_paid', amount: 20000),
      driverTxn(id: 3, type: 'advance_given', amount: 10000),
      driverTxn(id: 4, type: 'loan_given', amount: 5000),
      driverTxn(id: 5, type: 'loan_repaid', amount: 3000),
    ];
    final installmentRows = [
      installment(paid: 20000, principal: 15000, interest: 5000),
    ];

    final cash = cashFlowReport(
      openingCashPaisa: 100000,
      trips: trips,
      payments: payments,
      expenses: expenses,
      driverTransactions: driverTransactions,
      loans: [loan()],
      installments: installmentRows,
    );
    final profit = profitFigures(
      trips: trips,
      expenses: expenses,
      driverTransactions: driverTransactions,
      loans: [loan()],
      installments: installmentRows,
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(cash.totalReceiptsPaisa, 50000 + 100000 + 3000);
    expect(cash.totalPaymentsPaisa, 40000 + 20000 + 10000 + 5000 + 20000);
    expect(cash.netCashPaisa, 58000);
    expect(cash.closingCashPaisa, 158000);

    expect(profit.revenuePaisa, 200000);
    expect(profit.expensePaisa, 40000);
    expect(profit.operatingProfitPaisa, 160000);
    expect(profit.salaryExpensePaisa, 30000);
    expect(profit.loanInterestPaisa, 5000);
    expect(profit.netProfitPaisa, 125000);
    expect(profit.netProfitPaisa, isNot(cash.netCashPaisa));
  });

  test('A3/A20: deduction clears salary pending and advance together', () {
    final account = driverAccount(
      driverId: 1,
      transactions: [
        driverTxn(id: 1, type: 'salary_earned', amount: 200000),
        driverTxn(id: 2, type: 'advance_given', amount: 50000),
        driverTxn(id: 3, type: 'advance_deducted', amount: 50000),
        driverTxn(id: 4, type: 'salary_paid', amount: 150000),
      ],
    );

    expect(account.salaryPendingPaisa, 0);
    expect(account.advanceOutstandingPaisa, 0);
    expect(account.balancePaisa, 0);
  });

  test('A19: driver loan given is a driver receivable, not cash profit', () {
    final account = driverAccount(
      driverId: 1,
      transactions: [
        driverTxn(id: 1, type: 'loan_given', amount: 100000),
      ],
    );

    expect(account.loanOutstandingPaisa, 100000);
    expect(account.balancePaisa, -100000);
  });

  test('opening balance is included in every driver range', () {
    final transactions = [
      driverTxn(
          id: 1,
          type: 'opening_balance',
          amount: 25000,
          date: DateTime(2025, 12, 1)),
    ];
    final account = driverAccount(
      driverId: 1,
      transactions: transactions,
      before: DateTime(2026, 1, 1),
    );

    expect(account.openingBalancePaisa, 25000);
    expect(account.balancePaisa, 25000);
  });

  test('A4/A5: customer outstanding and overpayment credit are separate', () {
    final completed = customerAccount(
      customer: customer(),
      trips: [
        trip(id: 1, customerId: 1, fare: 1000000, advance: 300000),
        trip(
          id: 2,
          customerId: 1,
          fare: 50000,
          advance: 50000,
          status: 'pending',
        ),
      ],
      payments: [payment(tripId: 1, customerId: 1, amount: 200000)],
    );
    expect(completed.billablePaisa, 500000);
    expect(completed.outstandingPaisa, 500000);
    expect(completed.creditPaisa, 50000);

    final overpaid = customerAccount(
      customer: customer(),
      trips: [trip(id: 1, customerId: 1, fare: 100000, advance: 20000)],
      payments: [payment(tripId: 1, customerId: 1, amount: 100000)],
    );
    expect(overpaid.billablePaisa, -20000);
    expect(overpaid.outstandingPaisa, 0);
    expect(overpaid.creditPaisa, 20000);
  });

  test('A25: overpayment credit is visible and clamped', () {
    // Pay ৳12,000 on a ৳10,000 trip with no advance: ৳2,000 becomes credit.
    final overpaid = customerAccount(
      customer: customer(),
      trips: [trip(id: 1, customerId: 1, fare: 100000, advance: 0)],
      payments: [payment(tripId: 1, customerId: 1, amount: 120000)],
    );
    expect(overpaid.billablePaisa, -20000);
    expect(overpaid.outstandingPaisa, 0);
    expect(overpaid.creditPaisa, 20000);
  });

  test(
      'A10/A11: customer totals clamp per customer and ignore customerless trips',
      () {
    final totals = customerTotals(
      customers: [
        customer(id: 1, opening: 100000),
        customer(id: 2),
      ],
      trips: [
        trip(id: 1, customerId: 1, fare: 0),
        trip(id: 2, customerId: 2, fare: 100000, advance: 100000),
        trip(id: 3, customerId: null, fare: 900000),
      ],
      payments: [
        payment(id: 1, tripId: 2, customerId: 2, amount: 20000),
      ],
    );

    expect(totals.outstandingPaisa, 100000);
    expect(totals.creditPaisa, 20000);
  });

  test('A18: customer opening balance with no activity survives', () {
    final result = customerLedger(
      customer: customer(opening: 100000),
      trips: const [],
      payments: const [],
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(result.openingPaisa, 100000);
    expect(result.entries, hasLength(1));
    expect(result.entries.single.type, 'opening_balance');
    expect(result.entries.single.balancePaisa, 100000);
    expect(result.closingPaisa, 100000);
  });

  test('A21: ledger fare and advance reconcile to closing outstanding', () {
    final result = customerLedger(
      customer: customer(),
      trips: [trip(customerId: 1, fare: 1000000, advance: 300000)],
      payments: const [],
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(result.openingPaisa, 0);
    expect(result.entries, hasLength(2));
    expect(result.entries[0].type, 'trip_fare');
    expect(result.entries[0].amountPaisa, 1000000);
    expect(result.entries[0].balancePaisa, 1000000);
    expect(result.entries[1].type, 'trip_advance');
    expect(result.entries[1].amountPaisa, -300000);
    expect(result.entries[1].balancePaisa, 700000);
    expect(result.closingPaisa, 700000);
  });

  test('cash period opening excludes prior activity and uses date-only bounds',
      () {
    final report = cashFlowReport(
      openingCashPaisa: 100000,
      trips: [
        trip(id: 1, advance: 20000, date: DateTime(2025, 12, 31)),
        trip(id: 2, advance: 30000, date: DateTime(2026, 1, 1)),
        trip(id: 3, advance: 40000, date: DateTime(2026, 1, 31, 23, 59)),
        trip(id: 4, advance: 50000, date: DateTime(2026, 2, 1)),
      ],
      payments: const [],
      expenses: [
        expense(amount: 10000, date: DateTime(2025, 12, 31)),
      ],
      driverTransactions: const [],
      loans: const [],
      installments: const [],
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(report.openingCashPaisa, 110000); // 100000 + 20000 - 10000
    expect(report.tripAdvancesPaisa, 70000);
    expect(report.netCashPaisa, 70000);
    expect(report.closingCashPaisa, 180000);
  });

  test('van profit includes only its revenue, expenses and loan interest', () {
    final figures = vanProfitFigures(
      vehicleId: 1,
      trips: [
        trip(id: 1, vehicleId: 1, fare: 100000),
        trip(id: 2, vehicleId: 2, fare: 900000),
        trip(id: 3, vehicleId: 1, fare: 50000, status: 'pending'),
      ],
      expenses: [
        expense(id: 1, vehicleId: 1, amount: 30000),
        expense(id: 2, vehicleId: 2, amount: 300000),
      ],
      loans: [loan(id: 1, vehicleId: 1)],
      installments: [
        installment(loanId: 1, paid: 9000, principal: 4000, interest: 5000)
      ],
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(figures.tripCount, 1);
    expect(figures.operatingProfitPaisa, 70000);
    expect(figures.loanInterestPaisa, 5000);
    expect(figures.netProfitPaisa, 65000);
  });

  test('driver ledger closing matches the account on normal data', () {
    final transactions = [
      driverTxn(
          id: 1,
          type: 'salary_earned',
          amount: 200000,
          date: DateTime(2026, 1, 31)),
      driverTxn(id: 2, type: 'advance_given', amount: 50000),
      driverTxn(id: 3, type: 'loan_given', amount: 100000),
    ];
    final account = driverAccount(
      driverId: 1,
      transactions: transactions,
    );
    final ledger = driverLedger(
      driverId: 1,
      transactions: transactions,
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(ledger.closingPaisa, account.balancePaisa);
    expect(ledger.closingPaisa, 50000);
  });

  test('overpaid salary keeps a negative pending and matches the ledger', () {
    final transactions = [
      driverTxn(
          id: 1,
          type: 'salary_earned',
          amount: 100000,
          date: DateTime(2026, 1, 31)),
      driverTxn(
          id: 2,
          type: 'salary_paid',
          amount: 120000,
          date: DateTime(2026, 1, 31)),
    ];
    final account = driverAccount(
      driverId: 1,
      transactions: transactions,
    );
    final ledger = driverLedger(
      driverId: 1,
      transactions: transactions,
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(account.salaryPendingPaisa, -20000);
    expect(account.balancePaisa, -20000);
    expect(ledger.closingPaisa, account.balancePaisa);
  });

  test('over-deducted advance keeps a negative outstanding', () {
    final account = driverAccount(
      driverId: 1,
      transactions: [
        driverTxn(id: 1, type: 'advance_given', amount: 50000),
        driverTxn(id: 2, type: 'advance_deducted', amount: 70000),
      ],
    );

    expect(account.advanceOutstandingPaisa, -20000);
    // salaryPending = 0 − 0 − 70000 = −70000, so
    // balance = 0 + (−70000) − (−20000) − 0 = −50000. The raw balance still
    // matches the ledger's advance movements (−50000 given, deduction memo 0).
    expect(account.salaryPendingPaisa, -70000);
    expect(account.balancePaisa, -50000);
  });

  test('A22: a trip refund is cash out on its own date and never revenue', () {
    final report = cashFlowReport(
      openingCashPaisa: 0,
      trips: [
        trip(
          id: 1,
          fare: 100000,
          advance: 30000,
          refunded: 50000,
          refundDate: DateTime(2026, 1, 20),
          status: 'cancelled',
          date: DateTime(2026, 1, 5),
        ),
      ],
      payments: [
        payment(id: 1, tripId: 1, amount: 20000, date: DateTime(2026, 1, 6))
      ],
      expenses: const [],
      driverTransactions: const [],
      loans: const [],
      installments: const [],
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    expect(report.tripAdvancesPaisa, 30000);
    expect(report.customerCollectionsPaisa, 20000);
    expect(report.tripRefundsPaisa, 50000);
    expect(report.netCashPaisa, 0);
    expect(report.closingCashPaisa, 0);

    final profit = profitFigures(
      trips: [
        trip(
          id: 1,
          fare: 100000,
          advance: 30000,
          refunded: 50000,
          status: 'cancelled',
          date: DateTime(2026, 1, 5),
        ),
      ],
      expenses: const [],
      driverTransactions: const [],
      loans: const [],
      installments: const [],
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );
    expect(profit.revenuePaisa, 0); // cancelled trips are never billable
  });

  test('3.2a: refund due is received minus refunded on cancelled trips', () {
    expect(
      tripRefundDuePaisa(
        trips: [
          trip(id: 1, status: 'cancelled', advance: 30000, refunded: 20000),
          trip(id: 2, status: 'cancelled', advance: 10000, refunded: 10000),
          trip(id: 3, status: 'completed', advance: 90000),
        ],
        payments: [
          payment(id: 1, tripId: 1, amount: 20000, date: DateTime(2026, 1, 6)),
          payment(id: 2, tripId: 3, amount: 50000, date: DateTime(2026, 1, 6)),
        ],
      ),
      30000, // (30,000 + 20,000 - 20,000)
    );
  });
}
