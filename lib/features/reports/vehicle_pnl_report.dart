import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/features/reports/ledger_report_data.dart';
import 'package:transport_hisab/features/reports/report_viewer.dart';
import 'package:transport_hisab/features/reports/report_export_helper.dart';

class VehiclePnLReport extends ConsumerStatefulWidget {
  const VehiclePnLReport({super.key});

  @override
  ConsumerState<VehiclePnLReport> createState() => _VehiclePnLReportState();
}

class _VehiclePnLReportState extends ConsumerState<VehiclePnLReport> {
  late DateTimeRange _range;
  int? _vehicleId;
  late Future<VehiclePnlData> _future;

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

  Future<VehiclePnlData> _load(DateTimeRange range, int? vehicleId) async {
    final data = await loadLedgerReportData(ref.read(databaseProvider));
    final toExclusive =
        DateTime(range.end.year, range.end.month, range.end.day + 1);
    return buildVehiclePnl(
      data: data,
      from: range.start,
      toExclusive: toExclusive,
      vehicleId: vehicleId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return FutureBuilder<VehiclePnlData>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          if (snapshot.hasError) {
            return Scaffold(
              appBar: AppBar(title: Text(l10n.reportVehiclePL)),
              body: Center(child: Text(l10n.errorLoadingReport)),
            );
          }
          return Scaffold(
            appBar: AppBar(title: Text(l10n.reportVehiclePL)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final data = snapshot.data!;
        final headers = [
          l10n.vehicleLabel,
          l10n.tripsTab,
          l10n.revenueLabel,
          l10n.expensesLabel,
          l10n.profitOperatingLabel,
          l10n.loanInterestLabel,
          l10n.netProfitLabel,
        ];

        String money(int paisa) =>
            formatMoney(Money.paisa(paisa), context: context);

        final rows = data.rows
            .map((row) => <String>[
                  row.regNo,
                  '${row.figures.tripCount}',
                  money(row.figures.revenuePaisa),
                  money(row.figures.expensePaisa),
                  money(row.figures.operatingProfitPaisa),
                  money(row.figures.loanInterestPaisa),
                  money(row.figures.netProfitPaisa),
                ])
            .toList();

        final totals = [
          '${l10n.totalLabel}: ${data.rows.length}',
          '${data.totals.tripCount}',
          money(data.totals.revenuePaisa),
          money(data.totals.expensePaisa),
          money(data.totals.operatingProfitPaisa),
          money(data.totals.loanInterestPaisa),
          money(data.totals.netProfitPaisa),
        ];

        return ReportViewer(
          title: l10n.reportVehiclePL,
          headers: headers,
          rows: rows,
          totals: totals,
          initialDateRange: _range,
          selectedVehicleId: _vehicleId,
          onDateRangeChanged: (range) {
            setState(() {
              _range = range;
              _future = _load(range, _vehicleId);
            });
          },
          onVehicleChanged: (id) {
            setState(() {
              _vehicleId = id;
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
            title: l10n.reportVehiclePL,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
          onExportPdf: (range, vehicleId) =>
              ReportExportHelper.exportAndSharePdf(
            title: l10n.reportVehiclePL,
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
