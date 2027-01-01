import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:collection/collection.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/db/ledger_mapper.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';
import 'package:transport_hisab/features/reports/report_viewer.dart';
import 'package:transport_hisab/features/reports/report_export_helper.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';
import 'package:transport_hisab/features/trips/trip_provider.dart';
import 'package:transport_hisab/features/customers/customer_provider.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

class TripRegisterTotals {
  final int farePaisa;
  final int advancePaisa;

  const TripRegisterTotals({
    required this.farePaisa,
    required this.advancePaisa,
  });
}

/// Fare and advance totals count only billable (completed, non-deleted) trips.
/// Cancelled and pending rows stay visible in the table but out of the totals.
TripRegisterTotals tripRegisterTotals(Iterable<Trip> trips) {
  var fare = 0;
  var advance = 0;
  for (final trip in trips) {
    if (!isBillableTrip(trip.toLedgerRow())) continue;
    fare += trip.agreedFarePaisa;
    advance += trip.advancePaisa;
  }
  return TripRegisterTotals(farePaisa: fare, advancePaisa: advance);
}

class TripRegisterReport extends ConsumerStatefulWidget {
  const TripRegisterReport({super.key});

  @override
  ConsumerState<TripRegisterReport> createState() => _TripRegisterReportState();
}

class _TripRegisterReportState extends ConsumerState<TripRegisterReport> {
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
    final filter = TripFilter(
      from: bounds.from,
      to: bounds.to,
      vehicleId: _vehicleId,
    );
    await refreshApp(ref);
    ref.invalidate(tripsProvider(filter));
    try {
      await ref.read(tripsProvider(filter).future);
    } catch (_) {
      // Keep the localized error state; the pull must not throw.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bounds = inclusiveDateBounds(_dateRange.start, _dateRange.end);
    final tripsAsync = ref.watch(tripsProvider(TripFilter(
      from: bounds.from,
      to: bounds.to,
      vehicleId: _vehicleId,
    )));
    final customers = ref.watch(activeCustomersProvider).asData?.value ?? [];
    final vehicles = ref.watch(allVehiclesProvider).asData?.value ?? [];

    return tripsAsync.when(
      data: (trips) {
        final headers = [
          l10n.dateLabel,
          'Trip ID', // i18n-ignore
          l10n.customerLabel,
          l10n.vehicleLabel,
          l10n.fareLabel,
          l10n.advanceLabel,
          l10n.statusLabel,
        ];

        final totalsFigures = tripRegisterTotals(trips);
        final rows = <List<String>>[];

        for (final trip in trips) {
          final customer =
              customers.firstWhereOrNull((c) => c.id == trip.customerId);
          final vehicle =
              vehicles.firstWhereOrNull((v) => v.id == trip.vehicleId);

          rows.add([
            formatDate(trip.tripDate, short: true, context: context),
            'Trip #${trip.id}',
            customer?.name ??
                (trip.customCustomerName?.isNotEmpty == true
                    ? trip.customCustomerName!
                    : (trip.customerId != null
                        ? 'Customer #${trip.customerId}'
                        : '-')),
            vehicle?.regNo ?? 'Vehicle #${trip.vehicleId}',
            formatMoney(Money.paisa(trip.agreedFarePaisa), context: context),
            formatMoney(Money.paisa(trip.advancePaisa), context: context),
            trip.status,
          ]);
        }

        final totals = [
          'Total: ${trips.length}', // i18n-ignore
          '',
          '',
          '',
          formatMoney(Money.paisa(totalsFigures.farePaisa), context: context),
          formatMoney(Money.paisa(totalsFigures.advancePaisa),
              context: context),
          '',
        ];

        return ReportViewer(
          title: l10n.reportTripRegister,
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
            title: l10n.reportTripRegister,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
          onExportPdf: (range, vehicleId) =>
              ReportExportHelper.exportAndSharePdf(
            title: l10n.reportTripRegister,
            headers: headers,
            rows: rows,
            totals: totals,
            period: range,
          ),
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(title: Text(l10n.reportTripRegister)),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => Scaffold(
        appBar: AppBar(title: Text(l10n.reportTripRegister)),
        body: RefreshableStateView(
          onRefresh: _reload,
          child: Text(l10n.errorLoadingReport),
        ),
      ),
    );
  }
}
