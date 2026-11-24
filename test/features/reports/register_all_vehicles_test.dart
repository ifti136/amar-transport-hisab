import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/reports/expense_register_report.dart';
import 'package:transport_hisab/features/reports/fuel_register_report.dart';

Widget _app(Widget home, AppDatabase db) {
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );
}

Future<void> _unmountAndClose(WidgetTester tester, AppDatabase db) async {
  // Unmount the ProviderScope and drain Drift stream timers before closing the
  // database, otherwise the test bed reports a pending timer.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
  await db.close();
}

void main() {
  testWidgets(
      'fuel and expense registers show sold-van reg nos and include the end day',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    // Last calendar day of the current month, late in the day. The register's
    // inclusive end-day range must still pick it up.
    final lateOnLastDay = DateTime(now.year, now.month + 1, 0, 18, 30);

    final soldId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'SOLD-REG-9',
            status: const Value('sold'),
          ),
        );
    final expenseId = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: soldId,
            category: 'maintenance',
            amountPaisa: 45000,
            expenseDate: lateOnLastDay,
          ),
        );
    await db.into(db.fuelRecords).insert(
          FuelRecordsCompanion.insert(
            vehicleId: soldId,
            expenseId: expenseId,
            litresCenti: 1000,
            ratePerLitrePaisa: 4500,
            odometer: const Value(0),
            fuelDate: lateOnLastDay,
          ),
        );

    await tester.pumpWidget(_app(const ExpenseRegisterReport(), db));
    await tester.pumpAndSettle();

    expect(find.text('SOLD-REG-9'), findsOneWidget);
    expect(find.text('maintenance'), findsOneWidget);

    await _unmountAndClose(tester, db);

    // Reuse a fresh database for the fuel register so the test is independent.
    final fuelDb = AppDatabase(NativeDatabase.memory());
    final fuelVehicleId = await fuelDb.into(fuelDb.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'SOLD-FUEL-9',
            status: const Value('sold'),
          ),
        );
    final fuelExpenseId = await fuelDb.into(fuelDb.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: fuelVehicleId,
            category: 'diesel',
            amountPaisa: 45000,
            expenseDate: lateOnLastDay,
          ),
        );
    await fuelDb.into(fuelDb.fuelRecords).insert(
          FuelRecordsCompanion.insert(
            vehicleId: fuelVehicleId,
            expenseId: fuelExpenseId,
            litresCenti: 1000,
            ratePerLitrePaisa: 4500,
            odometer: const Value(0),
            fuelDate: lateOnLastDay,
          ),
        );

    await tester.pumpWidget(_app(const FuelRegisterReport(), fuelDb));
    await tester.pumpAndSettle();

    expect(find.text('SOLD-FUEL-9'), findsOneWidget);

    await _unmountAndClose(tester, fuelDb);
  });
}
