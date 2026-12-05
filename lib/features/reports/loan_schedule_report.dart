import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:collection/collection.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/features/reports/report_viewer.dart';
import 'package:transport_hisab/features/reports/report_export_helper.dart';
import 'package:transport_hisab/features/vehicles/vehicle_loan_provider.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

class LoanScheduleReport extends ConsumerWidget {
  const LoanScheduleReport({super.key});

  Future<void> _reload(WidgetRef ref) async {
    await refreshApp(ref);
    ref.invalidate(allLoansProvider);
    try {
      await ref.read(allLoansProvider.future);
    } catch (_) {
      // Keep the localized error state; the pull must not throw.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final loansAsync = ref.watch(allLoansProvider);
    final vehicles = ref.watch(allVehiclesProvider).asData?.value ?? [];

    return loansAsync.when(
      data: (loans) {
        final headers = [
          l10n.vehicleLabel,
          'Principal (মূলধন)', // i18n-ignore
          'Rate (সুদ হার)', // i18n-ignore
          l10n.startDateLabel,
        ];

        int totalPrincipal = 0;
        final rows = <List<String>>[];

        for (final loan in loans) {
          totalPrincipal += loan.principalPaisa;
          final vehicle =
              vehicles.firstWhereOrNull((v) => v.id == loan.vehicleId);

          rows.add([
            vehicle?.regNo ?? 'Vehicle #${loan.vehicleId}',
            formatMoney(Money.paisa(loan.principalPaisa), context: context),
            '${(loan.annualInterestRateBps / 100).toStringAsFixed(2)}%',
            formatDate(loan.startDate, context: context),
          ]);
        }

        final totals = [
          'Total Loans: ${loans.length}', // i18n-ignore
          formatMoney(Money.paisa(totalPrincipal), context: context),
          '',
          '',
        ];

        return ReportViewer(
          title: l10n.reportLoanSchedule,
          headers: headers,
          rows: rows,
          totals: totals,
          onRefresh: () => refreshApp(ref),
          onExportExcel: (range, vehicleId) =>
              ReportExportHelper.exportAndShareExcel(
            title: l10n.reportLoanSchedule,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
          onExportPdf: (range, vehicleId) =>
              ReportExportHelper.exportAndSharePdf(
            title: l10n.reportLoanSchedule,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => RefreshableStateView(
        onRefresh: () => _reload(ref),
        child: Text(l10n.errorLoadingReport),
      ),
    );
  }
}
