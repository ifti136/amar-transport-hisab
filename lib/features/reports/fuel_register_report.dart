import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:collection/collection.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/features/reports/report_viewer.dart';
import 'package:transport_hisab/features/reports/report_export_helper.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';
import 'package:transport_hisab/features/money/money_provider.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

class FuelRegisterReport extends ConsumerStatefulWidget {
  const FuelRegisterReport({super.key});

  @override
  ConsumerState<FuelRegisterReport> createState() => _FuelRegisterReportState();
}

class _FuelRegisterReportState extends ConsumerState<FuelRegisterReport> {
  late DateTimeRange _dateRange;
  int? _vehicleId;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dateRange = DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: endOfDay(DateTime(now.year, now.month + 1, 0)),
    );
  }

  Future<void> _reload() async {
    final bounds = inclusiveDateBounds(_dateRange.start, _dateRange.end);
    final filter = FuelFilter(
      from: bounds.from,
      to: bounds.to,
      vehicleId: _vehicleId,
    );
    await refreshApp(ref);
    ref.invalidate(fuelRecordsWithAmountsProvider(filter));
    try {
      await ref.read(fuelRecordsWithAmountsProvider(filter).future);
    } catch (_) {
      // Keep the localized error state; the pull must not throw.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bounds = inclusiveDateBounds(_dateRange.start, _dateRange.end);
    final fuelAsync = ref.watch(fuelRecordsWithAmountsProvider(FuelFilter(
      from: bounds.from,
      to: bounds.to,
      vehicleId: _vehicleId,
    )));
    final vehicles = ref.watch(allVehiclesProvider).asData?.value ?? [];

    return fuelAsync.when(
      data: (records) {
        final headers = [
          l10n.dateLabel,
          l10n.vehicleLabel,
          l10n.litresLabel,
          l10n.rateLabel,
          l10n.amountLabel,
        ];

        double totalLitres = 0;
        int totalCost = 0;
        final rows = <List<String>>[];

        for (final r in records) {
          final record = r.record;
          totalLitres += record.litresCenti / 100;
          final cost = r.amountPaisa;
          totalCost += cost;
          final vehicle =
              vehicles.firstWhereOrNull((v) => v.id == record.vehicleId);

          rows.add([
            formatDate(record.fuelDate, short: true, context: context),
            vehicle?.regNo ?? 'Vehicle #${record.vehicleId}', // i18n-ignore
            formatLitresCenti(record.litresCenti, context: context),
            formatMoney(Money.paisa(r.ratePerLitrePaisa), context: context),
            formatMoney(Money.paisa(cost), context: context),
          ]);
        }

        final totals = [
          'Total: ${records.length}', // i18n-ignore
          '',
          formatLitres(totalLitres, context: context),
          '',
          formatMoney(Money.paisa(totalCost), context: context),
        ];

        return ReportViewer(
          title: l10n.reportFuelRegister,
          headers: headers,
          rows: rows,
          totals: totals,
          initialDateRange: _dateRange,
          selectedVehicleId: _vehicleId,
          onDateRangeChanged: (range) => setState(() => _dateRange = range),
          onVehicleChanged: (id) => setState(() => _vehicleId = id),
          onRefresh: () => refreshApp(ref),
          onExportExcel: (range, vehicleId) =>
              ReportExportHelper.exportAndShareExcel(
            title: l10n.reportFuelRegister,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
          onExportPdf: (range, vehicleId) =>
              ReportExportHelper.exportAndSharePdf(
            title: l10n.reportFuelRegister,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(title: Text(l10n.reportFuelRegister)),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => Scaffold(
        appBar: AppBar(title: Text(l10n.reportFuelRegister)),
        body: RefreshableStateView(
          onRefresh: _reload,
          child: Text(l10n.errorLoadingReport),
        ),
      ),
    );
  }
}
