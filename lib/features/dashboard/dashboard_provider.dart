import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/db/ledger_mapper.dart';
import 'package:transport_hisab/domain/accounting/accounting.dart';
import 'package:transport_hisab/domain/accounting/van_metrics.dart';

/// Dashboard data model
class DashboardData {
  final int totalRevenuePaisa;
  final int totalExpensePaisa;
  final int operatingProfitPaisa;
  final int salaryExpensePaisa;
  final int loanInterestPaisa;
  final int profitPaisa;
  final int cashReceivedPaisa;
  final int cashPaidPaisa;
  final int cashBalancePaisa;
  final int cashOpeningBalancePaisa;
  final int cashClosingBalancePaisa;
  final int totalOutstandingPaisa;
  final int totalCreditPaisa;
  final int loanOutstandingPaisa;
  final int driverBalancePaisa;
  final List<VanSummaryData> vanSummaries;
  final List<ExpiryAlert> expiryAlerts;

  DashboardData({
    required this.totalRevenuePaisa,
    required this.totalExpensePaisa,
    required this.operatingProfitPaisa,
    required this.salaryExpensePaisa,
    required this.loanInterestPaisa,
    required this.profitPaisa,
    required this.cashReceivedPaisa,
    required this.cashPaidPaisa,
    required this.cashBalancePaisa,
    required this.cashOpeningBalancePaisa,
    required this.cashClosingBalancePaisa,
    required this.totalOutstandingPaisa,
    required this.totalCreditPaisa,
    required this.loanOutstandingPaisa,
    required this.driverBalancePaisa,
    required this.vanSummaries,
    required this.expiryAlerts,
  });
}

class VanSummaryData {
  final int vehicleId;
  final String regNo;
  final String type;
  final int tripCount;
  final int profitPaisa;
  final int cashBalancePaisa;
  final int outstandingPaisa;

  VanSummaryData({
    required this.vehicleId,
    required this.regNo,
    required this.type,
    required this.tripCount,
    required this.profitPaisa,
    required this.cashBalancePaisa,
    required this.outstandingPaisa,
  });
}

/// Dashboard provider
final dashboardProvider = FutureProvider<DashboardData>((ref) async {
  final db = ref.watch(databaseProvider);

  final now = DateTime.now();
  final startOfMonth = DateTime(now.year, now.month, 1);
  final nextMonth = DateTime(now.year, now.month + 1, 1);

  final vehicles = await (db.select(db.vehicles)
        ..where((t) => t.deletedAt.isNull() & t.status.equals('active')))
      .get();

  final openingCashSetting = await (db.select(db.appSettings)
        ..where((t) => t.key.equals('opening_cash_paisa')))
      .getSingleOrNull();
  final openingCashPaisa = openingCashSetting == null
      ? 0
      : int.tryParse(openingCashSetting.value) ?? 0;

  // One all-time snapshot. The domain functions decide the periods.
  final trips = (await (db.select(db.trips)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((t) => t.toLedgerRow())
      .toList();
  final payments = (await (db.select(db.customerPayments)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((p) => p.toLedgerRow())
      .toList();
  final expenses = (await (db.select(db.expenses)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((e) => e.toLedgerRow())
      .toList();
  final driverTransactions = (await (db.select(db.driverTransactions)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((t) => t.toLedgerRow())
      .toList();
  final loans = (await (db.select(db.vehicleLoans)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((l) => l.toLedgerRow())
      .toList();
  final installments = (await (db.select(db.loanInstallments)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((i) => i.toLedgerRow())
      .toList();
  final customers = (await (db.select(db.customers)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((c) => c.toLedgerRow())
      .toList();
  final drivers = (await (db.select(db.drivers)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((d) => d.toLedgerRow())
      .toList();

  final allTimeCash = cashFlowReport(
    openingCashPaisa: openingCashPaisa,
    trips: trips,
    payments: payments,
    expenses: expenses,
    driverTransactions: driverTransactions,
    loans: loans,
    installments: installments,
  );
  final monthCash = cashFlowReport(
    openingCashPaisa: openingCashPaisa,
    trips: trips,
    payments: payments,
    expenses: expenses,
    driverTransactions: driverTransactions,
    loans: loans,
    installments: installments,
    from: startOfMonth,
    toExclusive: nextMonth,
  );

  final monthProfit = profitFigures(
    trips: trips,
    expenses: expenses,
    driverTransactions: driverTransactions,
    loans: loans,
    installments: installments,
    from: startOfMonth,
    toExclusive: nextMonth,
  );

  final customerTotalsResult = customerTotals(
    customers: customers,
    trips: trips,
    payments: payments,
  );

  final vanSummaries = <VanSummaryData>[];
  for (final vehicle in vehicles) {
    final vehicleProfit = vanProfitFigures(
      vehicleId: vehicle.id,
      trips: trips,
      expenses: expenses,
      loans: loans,
      installments: installments,
      from: startOfMonth,
      toExclusive: nextMonth,
    );
    final metrics = computeVanMetrics(
      vehicleId: vehicle.id,
      trips: trips,
      payments: payments,
      expenses: expenses,
      loans: loans,
      installments: installments,
    );

    vanSummaries.add(VanSummaryData(
      vehicleId: vehicle.id,
      regNo: vehicle.regNo,
      type: vehicle.type,
      tripCount: vehicleProfit.tripCount,
      profitPaisa: vehicleProfit.netProfitPaisa,
      cashBalancePaisa: metrics.netCashPaisa,
      outstandingPaisa: metrics.tripOutstandingPaisa,
    ));
  }

  // Expiry alerts
  final expiryAlerts = <ExpiryAlert>[];
  final alertNow = DateTime.now();
  for (final vehicle in vehicles) {
    if (vehicle.insuranceExpiry != null) {
      final days = vehicle.insuranceExpiry!.difference(alertNow).inDays;
      if (days <= 30) {
        expiryAlerts.add(ExpiryAlert(
          vehicleId: vehicle.id,
          vehicleRegNo: vehicle.regNo,
          type: 'insurance',
          expiryDate: vehicle.insuranceExpiry!,
          daysLeft: days,
        ));
      }
    }
    if (vehicle.fitnessExpiry != null) {
      final days = vehicle.fitnessExpiry!.difference(alertNow).inDays;
      if (days <= 30) {
        expiryAlerts.add(ExpiryAlert(
          vehicleId: vehicle.id,
          vehicleRegNo: vehicle.regNo,
          type: 'fitness',
          expiryDate: vehicle.fitnessExpiry!,
          daysLeft: days,
        ));
      }
    }
    if (vehicle.taxExpiry != null) {
      final days = vehicle.taxExpiry!.difference(alertNow).inDays;
      if (days <= 30) {
        expiryAlerts.add(ExpiryAlert(
          vehicleId: vehicle.id,
          vehicleRegNo: vehicle.regNo,
          type: 'tax',
          expiryDate: vehicle.taxExpiry!,
          daysLeft: days,
        ));
      }
    }
  }

  return DashboardData(
    totalRevenuePaisa: monthProfit.revenuePaisa,
    totalExpensePaisa: monthProfit.expensePaisa,
    operatingProfitPaisa: monthProfit.operatingProfitPaisa,
    salaryExpensePaisa: monthProfit.salaryExpensePaisa,
    loanInterestPaisa: monthProfit.loanInterestPaisa,
    profitPaisa: monthProfit.netProfitPaisa,
    cashReceivedPaisa: allTimeCash.totalReceiptsPaisa,
    cashPaidPaisa: allTimeCash.totalPaymentsPaisa,
    cashBalancePaisa: allTimeCash.closingCashPaisa,
    cashOpeningBalancePaisa: monthCash.openingCashPaisa,
    cashClosingBalancePaisa: monthCash.closingCashPaisa,
    totalOutstandingPaisa: customerTotalsResult.outstandingPaisa,
    totalCreditPaisa: customerTotalsResult.creditPaisa,
    loanOutstandingPaisa: totalLoanOutstanding(
      loans: loans,
      installments: installments,
    ),
    driverBalancePaisa: totalDriverBalance(
      drivers: drivers,
      transactions: driverTransactions,
    ),
    vanSummaries: vanSummaries,
    expiryAlerts: expiryAlerts,
  );
});
