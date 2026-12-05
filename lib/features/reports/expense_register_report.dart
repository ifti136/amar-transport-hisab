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

class ExpenseRegisterReport extends ConsumerStatefulWidget {
  const ExpenseRegisterReport({super.key});

  @override
  ConsumerState<ExpenseRegisterReport> createState() =>
      _ExpenseRegisterReportState();
}

class _ExpenseRegisterReportState extends ConsumerState<ExpenseRegisterReport> {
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
    final filter = ExpenseFilter(
      from: bounds.from,
      to: bounds.to,
      vehicleId: _vehicleId,
    );
    await refreshApp(ref);
    ref.invalidate(expensesProvider(filter));
    try {
      await ref.read(expensesProvider(filter).future);
    } catch (_) {
      // Keep the localized error state; the pull must not throw.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bounds = inclusiveDateBounds(_dateRange.start, _dateRange.end);
    final expensesAsync = ref.watch(expensesProvider(ExpenseFilter(
      from: bounds.from,
      to: bounds.to,
      vehicleId: _vehicleId,
    )));
    final vehicles = ref.watch(allVehiclesProvider).asData?.value ?? [];

    return expensesAsync.when(
      data: (expenses) {
        final headers = [
          l10n.dateLabel,
          l10n.categoryLabel,
          l10n.vehicleLabel,
          l10n.amountLabel,
          l10n.noteLabel,
        ];

        int totalAmount = 0;
        final rows = <List<String>>[];

        for (final exp in expenses) {
          totalAmount += exp.amountPaisa;
          final vehicle =
              vehicles.firstWhereOrNull((v) => v.id == exp.vehicleId);

          rows.add([
            formatDate(exp.expenseDate, short: true, context: context),
            exp.category,
            vehicle?.regNo ??
                (exp.vehicleId != null
                    ? 'Vehicle #${exp.vehicleId}'
                    : '-'), // i18n-ignore
            formatMoney(Money.paisa(exp.amountPaisa), context: context),
            exp.note ?? '',
          ]);
        }

        final totals = [
          'Total: ${expenses.length}', // i18n-ignore
          '',
          '',
          formatMoney(Money.paisa(totalAmount), context: context),
          '',
        ];

        return ReportViewer(
          title: l10n.reportExpenseRegister,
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
            title: l10n.reportExpenseRegister,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
          onExportPdf: (range, vehicleId) =>
              ReportExportHelper.exportAndSharePdf(
            title: l10n.reportExpenseRegister,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(title: Text(l10n.reportExpenseRegister)),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => Scaffold(
        appBar: AppBar(title: Text(l10n.reportExpenseRegister)),
        body: RefreshableStateView(
          onRefresh: _reload,
          child: Text(l10n.errorLoadingReport),
        ),
      ),
    );
  }
}
