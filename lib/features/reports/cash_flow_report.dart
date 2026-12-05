import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/db/ledger_mapper.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart' as ledger;
import 'package:transport_hisab/features/reports/report_viewer.dart';
import 'package:transport_hisab/features/reports/report_export_helper.dart';

class CashFlowReport extends ConsumerStatefulWidget {
  const CashFlowReport({super.key});

  @override
  ConsumerState<CashFlowReport> createState() => _CashFlowReportState();
}

class _CashFlowReportState extends ConsumerState<CashFlowReport> {
  late DateTimeRange _range;
  int? _vehicleId;
  late Future<CashFlowReportData> _future;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: DateTime(now.year, now.month + 1, 0),
    );
    _future = _load(_range, _vehicleId);
  }

  Future<CashFlowReportData> _load(DateTimeRange range, int? vehicleId) async {
    final db = ref.read(databaseProvider);

    final openingCashSetting = await (db.select(db.appSettings)
          ..where((t) => t.key.equals('opening_cash_paisa')))
        .getSingleOrNull();
    final openingCashPaisa = openingCashSetting == null
        ? 0
        : int.tryParse(openingCashSetting.value) ?? 0;

    final trips =
        (await (db.select(db.trips)..where((t) => t.deletedAt.isNull())).get())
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

    final toExclusive =
        DateTime(range.end.year, range.end.month, range.end.day + 1);
    return CashFlowReportData(
      range: range,
      report: ledger.cashFlowReport(
        openingCashPaisa: openingCashPaisa,
        trips: trips,
        payments: payments,
        expenses: expenses,
        driverTransactions: driverTransactions,
        loans: loans,
        installments: installments,
        from: range.start,
        toExclusive: toExclusive,
        vehicleId: vehicleId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return FutureBuilder<CashFlowReportData>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          if (snapshot.hasError) {
            return Scaffold(
              appBar: AppBar(title: Text(l10n.reportCashFlow)),
              body: Center(child: Text(l10n.errorLoadingReport)),
            );
          }
          return Scaffold(
            appBar: AppBar(title: Text(l10n.reportCashFlow)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final data = snapshot.data!;
        final report = data.report;
        final headers = [
          l10n.descriptionLabel,
          l10n.inflowLabel,
          l10n.outflowLabel,
          l10n.netLabel,
        ];

        String money(int paisa) =>
            formatMoney(Money.paisa(paisa), context: context);

        final rows = <List<String>>[
          [
            l10n.cashFlowOpeningCashLabel,
            '-',
            '-',
            money(report.openingCashPaisa),
          ],
          [
            l10n.cashFlowCustomerCollectionsLabel,
            money(report.customerCollectionsPaisa),
            '-',
            money(report.customerCollectionsPaisa),
          ],
          [
            l10n.cashFlowTripAdvancesLabel,
            money(report.tripAdvancesPaisa),
            '-',
            money(report.tripAdvancesPaisa),
          ],
          [
            l10n.cashFlowTripRefundsLabel,
            '-',
            money(report.tripRefundsPaisa),
            money(-report.tripRefundsPaisa),
          ],
          [
            l10n.cashFlowDriverLoanRepaymentsLabel,
            money(report.driverLoanRepaymentsPaisa),
            '-',
            money(report.driverLoanRepaymentsPaisa),
          ],
          [
            l10n.cashFlowOperatingExpensesLabel,
            '-',
            money(report.operatingExpensesPaisa),
            money(-report.operatingExpensesPaisa),
          ],
          [
            l10n.cashFlowDriverSalaryPaidLabel,
            '-',
            money(report.driverSalaryPaidPaisa),
            money(-report.driverSalaryPaidPaisa),
          ],
          [
            l10n.cashFlowDriverAdvancesLabel,
            '-',
            money(report.driverAdvancesGivenPaisa),
            money(-report.driverAdvancesGivenPaisa),
          ],
          [
            l10n.cashFlowDriverLoansLabel,
            '-',
            money(report.driverLoansGivenPaisa),
            money(-report.driverLoansGivenPaisa),
          ],
          [
            l10n.cashFlowVehicleLoanInstallmentsLabel,
            '-',
            money(report.vehicleLoanInstallmentsPaisa),
            money(-report.vehicleLoanInstallmentsPaisa),
          ],
          [
            l10n.cashFlowNetCashBalanceLabel,
            '-',
            '-',
            money(report.netCashPaisa),
          ],
          [
            l10n.closingBalanceLabel,
            '-',
            '-',
            money(report.closingCashPaisa),
          ],
        ];

        final totals = [
          l10n.netLabel,
          money(report.totalReceiptsPaisa),
          money(report.totalPaymentsPaisa),
          money(report.netCashPaisa),
        ];

        return ReportViewer(
          title: l10n.reportCashFlow,
          headers: headers,
          rows: rows,
          totals: totals,
          initialDateRange: _range,
          onDateRangeChanged: (range) {
            setState(() {
              _range = range;
              _future = _load(range, _vehicleId);
            });
          },
          onVehicleChanged: (vehicleId) {
            setState(() {
              _vehicleId = vehicleId;
              _future = _load(_range, _vehicleId);
            });
          },
          onRefresh: () async {
            final future = _load(_range, _vehicleId);
            setState(() => _future = future);
            await future;
          },
          onExportExcel: (range, vehicleId) =>
              ReportExportHelper.exportAndShareExcel(
            title: l10n.reportCashFlow,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
          onExportPdf: (range, vehicleId) =>
              ReportExportHelper.exportAndSharePdf(
            title: l10n.reportCashFlow,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
        );
      },
    );
  }
}

class CashFlowReportData {
  final DateTimeRange range;
  final ledger.CashFlowReport report;

  const CashFlowReportData({required this.range, required this.report});
}
