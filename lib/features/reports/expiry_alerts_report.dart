import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/features/reports/report_viewer.dart';
import 'package:transport_hisab/features/reports/report_export_helper.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/services/expiry_alert_service.dart';

class ExpiryAlertsReport extends ConsumerWidget {
  const ExpiryAlertsReport({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final alerts = ref.watch(vehicleExpiryAlertsListProvider);

    final headers = [
      l10n.vehicleLabel,
      l10n.documentLabel,
      l10n.expiryDateLabel,
      l10n.daysLeftLabel,
      l10n.statusLabel,
    ];

    final rows = alerts.map((item) {
      return [
        item.regNo,
        expiryDocumentLabel(l10n, item.documentType),
        item.expiryDate,
        '${item.daysRemaining}',
        item.isExpired ? l10n.expiryExpired : l10n.statusActive,
      ];
    }).toList();

    final totals = [
      l10n.totalAlertsLabel(alerts.length),
      '',
      '',
      '',
      '',
    ];

    return ReportViewer(
      title: l10n.reportExpiryAlerts,
      headers: headers,
      rows: rows,
      totals: totals,
      onRefresh: () => refreshApp(ref),
      onExportExcel: (range, vehicleId) =>
          ReportExportHelper.exportAndShareExcel(
        title: l10n.reportExpiryAlerts,
        headers: headers,
        rows: rows,
        totals: totals,
        period: range,
      ),
      onExportPdf: (range, vehicleId) => ReportExportHelper.exportAndSharePdf(
        title: l10n.reportExpiryAlerts,
        headers: headers,
        rows: rows,
        totals: totals,
        period: range,
      ),
    );
  }
}
