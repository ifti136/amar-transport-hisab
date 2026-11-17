import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';
import 'package:transport_hisab/domain/accounting/van_metrics.dart';

TripRow trip({
  required int id,
  required int vehicleId,
  int fare = 0,
  int advance = 0,
  String status = 'completed',
  DateTime? deletedAt,
}) {
  final now = DateTime(2026, 1, 1);
  return TripRow(
    id: id,
    vehicleId: vehicleId,
    driverId: 1,
    customerId: null,
    tripDate: now,
    agreedFarePaisa: fare,
    advancePaisa: advance,
    status: status,
    deletedAt: deletedAt,
  );
}

PaymentRow payment({
  required int id,
  required int tripId,
  required int amount,
  DateTime? deletedAt,
}) {
  final now = DateTime(2026, 1, 2);
  return PaymentRow(
    id: id,
    tripId: tripId,
    customerId: null,
    amountPaisa: amount,
    paymentDate: now,
    deletedAt: deletedAt,
  );
}

ExpenseRow expense({
  required int id,
  required int vehicleId,
  required int amount,
  DateTime? deletedAt,
}) {
  final now = DateTime(2026, 1, 3);
  return ExpenseRow(
    id: id,
    vehicleId: vehicleId,
    category: 'toll',
    amountPaisa: amount,
    expenseDate: now,
    deletedAt: deletedAt,
  );
}

LoanRow loan({required int id, required int vehicleId, DateTime? deletedAt}) {
  final now = DateTime(2026, 1, 1);
  return LoanRow(
    id: id,
    vehicleId: vehicleId,
    principalPaisa: 100000,
    annualInterestRateBps: 0,
    startDate: now,
    deletedAt: deletedAt,
  );
}

InstallmentRow installment({
  required int id,
  required int loanId,
  required int paid,
  DateTime? deletedAt,
}) {
  final now = DateTime(2026, 1, 5);
  return InstallmentRow(
    id: id,
    loanId: loanId,
    installmentDate: now,
    totalPaidPaisa: paid,
    principalPortionPaisa: paid,
    interestPortionPaisa: 0,
    deletedAt: deletedAt,
  );
}

void main() {
  test('advances, payments, expenses and installments feed both metrics', () {
    final metrics = computeVanMetrics(
      vehicleId: 1,
      trips: [trip(id: 1, vehicleId: 1, fare: 100000, advance: 20000)],
      payments: [payment(id: 1, tripId: 1, amount: 30000)],
      expenses: [expense(id: 1, vehicleId: 1, amount: 15000)],
      loans: [loan(id: 1, vehicleId: 1)],
      installments: [installment(id: 1, loanId: 1, paid: 5000)],
    );

    expect(metrics.tripOutstandingPaisa, 50000);
    expect(metrics.netCashPaisa, 30000); // 20k + 30k - 15k - 5k
  });

  test('soft-deleted rows of every kind are ignored', () {
    final deleted = DateTime(2026, 2, 1);
    final metrics = computeVanMetrics(
      vehicleId: 1,
      trips: [
        trip(id: 1, vehicleId: 1, fare: 100000, advance: 20000),
        trip(id: 2, vehicleId: 1, fare: 90000, advance: 9000, deletedAt: deleted),
      ],
      payments: [
        payment(id: 1, tripId: 1, amount: 30000),
        payment(id: 2, tripId: 1, amount: 10000, deletedAt: deleted),
      ],
      expenses: [
        expense(id: 1, vehicleId: 1, amount: 15000),
        expense(id: 2, vehicleId: 1, amount: 5000, deletedAt: deleted),
      ],
      loans: [loan(id: 1, vehicleId: 1)],
      installments: [
        installment(id: 1, loanId: 1, paid: 5000),
        installment(id: 2, loanId: 1, paid: 7000, deletedAt: deleted),
      ],
    );

    expect(metrics.tripOutstandingPaisa, 50000);
    expect(metrics.netCashPaisa, 30000);
  });

  test('installments are filtered by the vehicle loan ids', () {
    final metrics = computeVanMetrics(
      vehicleId: 1,
      trips: const [],
      payments: const [],
      expenses: const [],
      loans: [loan(id: 1, vehicleId: 1), loan(id: 2, vehicleId: 2)],
      installments: [
        installment(id: 1, loanId: 1, paid: 5000),
        installment(id: 2, loanId: 2, paid: 8000),
      ],
    );

    expect(metrics.netCashPaisa, -5000);
  });

  test('overpayment clamps outstanding to zero and cancelled trips stay out', () {
    final metrics = computeVanMetrics(
      vehicleId: 1,
      trips: [
        trip(id: 1, vehicleId: 1, fare: 100000, advance: 20000),
        trip(id: 2, vehicleId: 1, fare: 50000, advance: 7000, status: 'cancelled'),
      ],
      payments: [
        payment(id: 1, tripId: 1, amount: 90000),
        payment(id: 2, tripId: 2, amount: 10000),
      ],
      expenses: const [],
      loans: const [],
      installments: const [],
    );

    expect(metrics.tripOutstandingPaisa, 0);
    expect(metrics.netCashPaisa, 20000 + 7000 + 90000 + 10000);
  });
}
