import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/db/ledger_mapper.dart';
import 'package:transport_hisab/core/services/expiry_alert_service.dart';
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
  final int vanNetCashTotalPaisa;
  final int unallocatedCashPaisa;
  final int totalOutstandingPaisa;
  final int refundDuePaisa;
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
    required this.vanNetCashTotalPaisa,
    required this.unallocatedCashPaisa,
    required this.totalOutstandingPaisa,
    required this.refundDuePaisa,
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
  final String status;
  final int tripCount;
  final int profitPaisa;
  final int cashBalancePaisa;
  final int outstandingPaisa;

  VanSummaryData({
    required this.vehicleId,
    required this.regNo,
    required this.type,
    required this.status,
    required this.tripCount,
    required this.profitPaisa,
    required this.cashBalancePaisa,
    required this.outstandingPaisa,
  });
}

/// Dashboard provider
final dashboardProvider = FutureProvider<DashboardData>((ref) async {
  final db = ref.watch(databaseProvider);
  final expiryAlertsEnabled = ref.watch(expiryAlertsEnabledProvider);

  final now = DateTime.now();
  final startOfMonth = DateTime(now.year, now.month, 1);
  final nextMonth = DateTime(now.year, now.month + 1, 1);

  final vehicles = await (db.select(db.vehicles)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.asc(t.regNo)]))
      .get();

  final openingCashSetting = await (db.select(db.appSettings)
        ..where((t) => t.key.equals('opening_cash_paisa')))
      .getSingleOrNull();
  final openingCashPaisa = openingCashSetting == null
      ? 0
      : int.tryParse(openingCashSetting.value) ?? 0;

  // One all-time snapshot. The domain functions decide the periods.
  final trips =
      (await (db.select(db.trips)..where((t) => t.deletedAt.isNull())).get())
          .map((t) => t.toLedgerRow())
          .toList();
  final payments = (await (db.select(db.customerPayments)
            ..where((t) => t.deletedAt.isNull()))
          .get())
      .map((p) => p.toLedgerRow())
      .toList();
  final expenses =
      (await (db.select(db.expenses)..where((t) => t.deletedAt.isNull())).get())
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
  final drivers =
      (await (db.select(db.drivers)..where((t) => t.deletedAt.isNull())).get())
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

  final refundDuePaisa = tripRefundDuePaisa(trips: trips, payments: payments);

  final customerTotalsResult = customerTotals(
    customers: customers,
    trips: trips,
    payments: payments,
  );

  final vanSummaries = <VanSummaryData>[];
  var vanNetCashTotalPaisa = 0;
  for (final vehicle in vehicles) {
    final hasActivity = vanHasActivity(
      vehicleId: vehicle.id,
      trips: trips,
      expenses: expenses,
      loans: loans,
      installments: installments,
    );
    if (vehicle.status != 'active' && !hasActivity) continue;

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

    vanNetCashTotalPaisa += metrics.netCashPaisa;
    vanSummaries.add(VanSummaryData(
      vehicleId: vehicle.id,
      regNo: vehicle.regNo,
      type: vehicle.type,
      status: vehicle.status,
      tripCount: vehicleProfit.tripCount,
      profitPaisa: vehicleProfit.netProfitPaisa,
      cashBalancePaisa: metrics.netCashPaisa,
      outstandingPaisa: metrics.tripOutstandingPaisa,
    ));
  }

  // Every non-deleted vehicle is either in vanSummaries or wholly excluded
  // (soft-deleted, or sold/retired with no activity). The remainder is cash the
  // van cards cannot explain: opening cash, driver flows and excluded vehicles.
  final unallocatedCashPaisa =
      allTimeCash.closingCashPaisa - vanNetCashTotalPaisa;

  // Expiry alerts are for vans in service, and the settings toggle must be
  // able to remove the dashboard strip without a restart.
  final expiryAlerts = <ExpiryAlert>[];
  final alertNow = DateTime.now();
  if (expiryAlertsEnabled) {
    for (final vehicle in vehicles) {
      if (vehicle.status != 'active') continue;
      if (vehicle.insuranceExpiry != null) {
        final days = daysUntil(vehicle.insuranceExpiry!, alertNow);
        if (days <= 30) {
          expiryAlerts.add(ExpiryAlert(
            vehicleId: vehicle.id,
            vehicleRegNo: vehicle.regNo,
            type: kExpiryDocumentInsurance,
            expiryDate: vehicle.insuranceExpiry!,
            daysLeft: days,
          ));
        }
      }
      if (vehicle.fitnessExpiry != null) {
        final days = daysUntil(vehicle.fitnessExpiry!, alertNow);
        if (days <= 30) {
          expiryAlerts.add(ExpiryAlert(
            vehicleId: vehicle.id,
            vehicleRegNo: vehicle.regNo,
            type: kExpiryDocumentFitness,
            expiryDate: vehicle.fitnessExpiry!,
            daysLeft: days,
          ));
        }
      }
      if (vehicle.taxExpiry != null) {
        final days = daysUntil(vehicle.taxExpiry!, alertNow);
        if (days <= 30) {
          expiryAlerts.add(ExpiryAlert(
            vehicleId: vehicle.id,
            vehicleRegNo: vehicle.regNo,
            type: kExpiryDocumentTaxToken,
            expiryDate: vehicle.taxExpiry!,
            daysLeft: days,
          ));
        }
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
    vanNetCashTotalPaisa: vanNetCashTotalPaisa,
    unallocatedCashPaisa: unallocatedCashPaisa,
    totalOutstandingPaisa: customerTotalsResult.outstandingPaisa,
    refundDuePaisa: refundDuePaisa,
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
