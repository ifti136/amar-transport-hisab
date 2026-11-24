import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/money/expense_form.dart';
import 'package:transport_hisab/features/money/fuel_form.dart';

void main() {
  testWidgets('editing a diesel expense twice never duplicates the fuel row',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-1'),
        );
    final expenseId = await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            category: 'diesel',
            amountPaisa: 100000,
            expenseDate: DateTime(2026, 1, 10),
            note: const Value('Original note'),
          ),
        );
    await db.into(db.fuelRecords).insert(
          FuelRecordsCompanion.insert(
            vehicleId: vehicleId,
            expenseId: expenseId,
            litresCenti: 1000,
            ratePerLitrePaisa: 50000,
            odometer: const Value(123),
            fuelDate: DateTime(2026, 1, 10),
          ),
        );

    Future<void> openForm() async {
      final expense = await (db.select(db.expenses)
            ..where((t) => t.id.equals(expenseId)))
          .getSingle();
      final fuel = await (db.select(db.fuelRecords)
            ..where((t) => t.expenseId.equals(expenseId)))
          .getSingle();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => ExpenseForm(expense: expense, fuel: fuel),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> save() async {
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pumpAndSettle();
    }

    await openForm();
    await save();
    expect(await db.select(db.expenses).get(), hasLength(1));
    expect(await db.select(db.fuelRecords).get(), hasLength(1));

    await openForm();
    await save();
    expect(await db.select(db.expenses).get(), hasLength(1));
    expect(await db.select(db.fuelRecords).get(), hasLength(1));

    final expense = await db.select(db.expenses).getSingle();
    final fuel = await db.select(db.fuelRecords).getSingle();
    expect(expense.amountPaisa, 100000);
    expect(expense.note, 'Original note');
    expect(fuel.litresCenti, 1000);
    expect(fuel.odometer, 123);
    expect(fuel.expenseId, expenseId);

    // Unmount the ProviderScope so Drift's stream-close microtask/timer runs
    // before the test binding checks for pending timers.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('fuel form fits 360x640 at 1.3x and derives rate from total',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-LONG-REG-1'),
        );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const Scaffold(body: FuelForm()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '10');
    await tester.enterText(fields.at(2), '1000');
    await tester.pump();
    expect(find.text('100.00'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
