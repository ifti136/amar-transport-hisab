import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/money/expense_form.dart';

import '../../support/fake_receipt_remote.dart';

void main() {
  const objectPath =
      '${FakeReceiptRemote.defaultOwner}/expenses/'
      '${FakeReceiptRemote.expenseId}/123.jpg';

  Future<AppDatabase> setupDatabase() async {
    final db = AppDatabase(NativeDatabase.memory());
    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-1'),
        );
    await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            vehicleId: vehicleId,
            category: 'maintenance',
            amountPaisa: 10000,
            expenseDate: DateTime(2026, 1, 10),
            photoObjectPath: const Value(objectPath),
          ),
        );
    return db;
  }

  Future<void> pumpForm(WidgetTester tester, AppDatabase db) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;

    final expense = await db.select(db.expenses).getSingle();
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
          home: Scaffold(body: ExpenseForm(expense: expense)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('removing a remote-only receipt clears the object path',
      (tester) async {
    final db = await setupDatabase();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    addTearDown(db.close);

    await pumpForm(tester, db);
    expect(find.text('Receipt is stored in your private cloud.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byTooltip('Remove receipt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove receipt'));
    await tester.pumpAndSettle();
    expect(find.text('Receipt is stored in your private cloud.'), findsNothing);
    expect(find.byIcon(Icons.camera_alt), findsOneWidget);

    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = await db.select(db.expenses).getSingle();
    expect(saved.photoPath, isNull);
    expect(saved.photoObjectPath, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('editing without touching the photo preserves the object path',
      (tester) async {
    final db = await setupDatabase();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    addTearDown(db.close);

    await pumpForm(tester, db);
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = await db.select(db.expenses).getSingle();
    expect(saved.photoPath, isNull);
    expect(saved.photoObjectPath, objectPath);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
