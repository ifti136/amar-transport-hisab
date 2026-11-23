import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';

/// Converts Drift rows into the pure accounting row types.
///
/// This file must never contain a formula, date-range decision or clamp.
extension TripLedgerMapper on Trip {
  TripRow toLedgerRow() => TripRow(
        id: id,
        vehicleId: vehicleId,
        driverId: driverId,
        customerId: customerId,
        tripDate: tripDate,
        agreedFarePaisa: agreedFarePaisa,
        advancePaisa: advancePaisa,
        refundedPaisa: refundedPaisa,
        refundDate: refundDate,
        status: status,
        deletedAt: deletedAt,
      );
}

extension PaymentLedgerMapper on CustomerPayment {
  PaymentRow toLedgerRow() => PaymentRow(
        id: id,
        tripId: tripId,
        customerId: customerId,
        amountPaisa: amountPaisa,
        paymentDate: paymentDate,
        deletedAt: deletedAt,
      );
}

extension ExpenseLedgerMapper on Expense {
  ExpenseRow toLedgerRow() => ExpenseRow(
        id: id,
        vehicleId: vehicleId,
        tripId: tripId,
        category: category,
        amountPaisa: amountPaisa,
        expenseDate: expenseDate,
        deletedAt: deletedAt,
      );
}

extension DriverTransactionLedgerMapper on DriverTransaction {
  DriverTxnRow toLedgerRow() => DriverTxnRow(
        id: id,
        driverId: driverId,
        type: type,
        amountPaisa: amountPaisa,
        transactionDate: transactionDate,
        deletedAt: deletedAt,
      );
}

extension VehicleLoanLedgerMapper on VehicleLoan {
  LoanRow toLedgerRow() => LoanRow(
        id: id,
        vehicleId: vehicleId,
        principalPaisa: principalPaisa,
        annualInterestRateBps: annualInterestRateBps,
        startDate: startDate,
        deletedAt: deletedAt,
      );
}

extension LoanInstallmentLedgerMapper on LoanInstallment {
  InstallmentRow toLedgerRow() => InstallmentRow(
        id: id,
        loanId: loanId,
        installmentDate: installmentDate,
        totalPaidPaisa: totalPaidPaisa,
        principalPortionPaisa: principalPortionPaisa,
        interestPortionPaisa: interestPortionPaisa,
        deletedAt: deletedAt,
      );
}

extension CustomerLedgerMapper on Customer {
  CustomerRow toLedgerRow() => CustomerRow(
        id: id,
        name: name,
        openingBalancePaisa: openingBalancePaisa,
        deletedAt: deletedAt,
      );
}

extension DriverLedgerMapper on Driver {
  DriverRow toLedgerRow() => DriverRow(
        id: id,
        name: name,
        monthlySalaryPaisa: monthlySalaryPaisa,
        status: status,
        deletedAt: deletedAt,
      );
}

extension VehicleLedgerMapper on Vehicle {
  VehicleRow toLedgerRow() => VehicleRow(
        id: id,
        regNo: regNo,
        type: type,
        status: status,
        deletedAt: deletedAt,
      );
}
