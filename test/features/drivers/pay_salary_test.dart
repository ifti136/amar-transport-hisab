import 'package:drift/drift.dart' hide Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/theme/app_theme.dart';
import 'package:transport_hisab/features/drivers/pay_salary.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  testWidgets(
      'salary sheet prefills Taka, parses Bengali digits, clamps advance and rejects overpayment',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final now = DateTime.now();
    final driverId = await db.into(db.drivers).insert(DriversCompanion.insert(
          name: 'Karim',
          monthlySalaryPaisa: 1200000,
          joinedDate: DateTime(now.year, now.month, 1),
        ));
    await db.into(db.driverTransactions).insert(DriverTransactionsCompanion.insert(
          driverId: driverId,
          type: 'advance_given',
          amountPaisa: 300000,
          transactionDate: DateTime(now.year, now.month, 2),
        ));
    final driver = await (db.select(db.drivers)
          ..where((d) => d.id.equals(driverId)))
        .getSingle();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: lightTheme(false),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: PaySalarySheet(driver: driver)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final amountField = find.byKey(const Key('salary_amount_field'));
    final deductionField = find.byKey(const Key('salary_deduction_field'));
    expect(tester.widget<TextFormField>(amountField).controller!.text, '9000');
    expect(tester.widget<TextFormField>(deductionField).controller!.text, '3000');

    // Entering more than the net payable shows validation, writes nothing.
    await tester.enterText(amountField, '১০০০০');
    final saveButton = find.byKey(const Key('salary_save_button'));
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(find.text('Amount exceeds payable salary'), findsOneWidget);

    // Bengali digits are parsed as Taka and the advance deduction is clamped
    // to the outstanding amount, not the typed deduction.
    await tester.enterText(deductionField, '৫০০০');
    await tester.enterText(amountField, '৫০০০');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    final transactions =
        await (db.select(db.driverTransactions)..where((t) => t.driverId.equals(driverId))).get();
    final paid = transactions.where((t) => t.type == 'salary_paid').toList();
    final deducted =
        transactions.where((t) => t.type == 'advance_deducted').toList();
    expect(paid, hasLength(1));
    expect(paid.single.amountPaisa, 500000);
    expect(deducted, hasLength(1));
    expect(deducted.single.amountPaisa, 300000);
  });
}
