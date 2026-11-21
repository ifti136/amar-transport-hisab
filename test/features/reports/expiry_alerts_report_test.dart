import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/reports/expiry_alerts_report.dart';

void main() {
  testWidgets('expiry report headers and document names are localised',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'EXP-REPORT-1',
            insuranceExpiry: Value(
              DateTime(now.year, now.month, now.day + 5),
            ),
          ),
        );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ExpiryAlertsReport(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    try {
      expect(find.text('Document'), findsOneWidget);
      expect(find.text('Expiry Date'), findsOneWidget);
      expect(find.text('Days Left'), findsOneWidget);
      expect(find.text('Insurance'), findsOneWidget);
      expect(find.text('EXP-REPORT-1'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await db.close();
    }
  });
}
