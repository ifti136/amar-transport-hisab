import 'package:drift/drift.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/db/ledger_mapper.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';

/// One all-time snapshot used by the Vehicle P&L report.
///
/// This is deliberately report-specific: the working Cash Flow report keeps
/// its own loader until it is refactored in a later phase.
class LedgerReportData {
  final int openingCashPaisa;
  final List<Vehicle> vehicles;
  final List<TripRow> trips;
  final List<PaymentRow> payments;
  final List<ExpenseRow> expenses;
  final List<DriverTxnRow> driverTransactions;
  final List<LoanRow> loans;
  final List<InstallmentRow> installments;

  const LedgerReportData({
    required this.openingCashPaisa,
    required this.vehicles,
    required this.trips,
    required this.payments,
    required this.expenses,
    required this.driverTransactions,
    required this.loans,
    required this.installments,
  });
}

Future<LedgerReportData> loadLedgerReportData(AppDatabase db) async {
  final openingCashSetting = await (db.select(db.appSettings)
        ..where((t) => t.key.equals('opening_cash_paisa')))
      .getSingleOrNull();
  final openingCashPaisa = openingCashSetting == null
      ? 0
      : int.tryParse(openingCashSetting.value) ?? 0;

  final vehicles = await (db.select(db.vehicles)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.asc(t.regNo)]))
      .get();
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

  return LedgerReportData(
    openingCashPaisa: openingCashPaisa,
    vehicles: vehicles,
    trips: trips,
    payments: payments,
    expenses: expenses,
    driverTransactions: driverTransactions,
    loans: loans,
    installments: installments,
  );
}

class VehiclePnlRow {
  final int vehicleId;
  final String regNo;
  final String status;
  final VanProfitFigures figures;

  const VehiclePnlRow({
    required this.vehicleId,
    required this.regNo,
    required this.status,
    required this.figures,
  });
}

class VehiclePnlData {
  final DateTime from;
  final DateTime toExclusive;
  final List<VehiclePnlRow> rows;
  final VanProfitFigures totals;

  const VehiclePnlData({
    required this.from,
    required this.toExclusive,
    required this.rows,
    required this.totals,
  });
}

/// Build the per-van P&L table for [from, toExclusive).
///
/// Every non-deleted vehicle is considered, so sold/retired vans with activity
/// in range appear. A vehicle is omitted only when it had no trip, expense or
/// loan interest in the range.
VehiclePnlData buildVehiclePnl({
  required LedgerReportData data,
  required DateTime from,
  required DateTime toExclusive,
  int? vehicleId,
}) {
  final rows = <VehiclePnlRow>[];
  var tripCount = 0;
  var revenue = 0;
  var expense = 0;
  var operating = 0;
  var interest = 0;
  var net = 0;

  for (final vehicle in data.vehicles) {
    if (vehicleId != null && vehicle.id != vehicleId) continue;

    final figures = vanProfitFigures(
      vehicleId: vehicle.id,
      trips: data.trips,
      expenses: data.expenses,
      loans: data.loans,
      installments: data.installments,
      from: from,
      toExclusive: toExclusive,
    );

    final hasActivity = figures.tripCount > 0 ||
        figures.expensePaisa != 0 ||
        figures.loanInterestPaisa != 0;
    if (!hasActivity) continue;

    rows.add(VehiclePnlRow(
      vehicleId: vehicle.id,
      regNo: vehicle.regNo,
      status: vehicle.status,
      figures: figures,
    ));

    tripCount += figures.tripCount;
    revenue += figures.revenuePaisa;
    expense += figures.expensePaisa;
    operating += figures.operatingProfitPaisa;
    interest += figures.loanInterestPaisa;
    net += figures.netProfitPaisa;
  }

  return VehiclePnlData(
    from: from,
    toExclusive: toExclusive,
    rows: rows,
    totals: VanProfitFigures(
      tripCount: tripCount,
      revenuePaisa: revenue,
      expensePaisa: expense,
      operatingProfitPaisa: operating,
      loanInterestPaisa: interest,
      netProfitPaisa: net,
    ),
  );
}
