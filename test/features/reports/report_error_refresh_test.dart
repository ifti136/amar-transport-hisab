import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/cloud/cloud_controller.dart';
import 'package:transport_hisab/features/cloud/cloud_store.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/money/money_provider.dart';
import 'package:transport_hisab/features/reports/expense_register_report.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

void main() {
  testWidgets('expense report error state is localized and reloads itself',
      (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    var attempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cloudControllerProvider.overrideWith(
            (ref) => CloudController(store: MemoryCloudStore()),
          ),
          dashboardProvider.overrideWith(
            (ref) => Future<DashboardData>.error(Exception('refresh failed')),
          ),
          allVehiclesProvider.overrideWith(
            (ref) => Stream.value(const <Vehicle>[]),
          ),
          expensesProvider.overrideWith((ref, filter) {
            attempts++;
            return Stream<List<Expense>>.error(
              Exception('secret report failure'),
            );
          }),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ExpenseRegisterReport(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(attempts, 1);
    expect(find.text(l10n.errorLoadingReport), findsOneWidget);
    expect(find.textContaining('secret report failure'), findsNothing);

    await tester.drag(
      find.text(l10n.errorLoadingReport),
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(tester.takeException(), isNull);
  });
}
