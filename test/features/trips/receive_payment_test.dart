import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/trip_dao.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/theme/app_theme.dart';
import 'package:transport_hisab/features/customers/customer_provider.dart';
import 'package:transport_hisab/features/trips/receive_payment.dart';

void main() {
  testWidgets('trip entry opens for a pending customer-less trip and saves',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'TEST-1'),
        );
    final driverId = await db.into(db.drivers).insert(
          DriversCompanion.insert(
            name: 'Driver 1',
            monthlySalaryPaisa: 100000,
            joinedDate: DateTime(2026, 1, 1),
          ),
        );
    final tripId = await db.into(db.trips).insert(
          TripsCompanion.insert(
            vehicleId: vehicleId,
            driverId: driverId,
            tripDate: DateTime(2026, 2, 1),
            agreedFarePaisa: 100000,
            startOdo: const Value(0),
          ),
        );

    final tripData =
        await TripDao(db, AuditService(db)).getTripWithOutstanding(tripId);
    expect(tripData, isNotNull);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        activeCustomersProvider
            .overrideWith((ref) => Stream.value(const <Customer>[])),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        theme: lightTheme(false),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReceivePaymentSheet(tripData: tripData),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Trip #$tripId'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '500');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    final payments = await db.select(db.customerPayments).get();
    expect(payments, hasLength(1));
    expect(payments.single.amountPaisa, 50000);
  });
}
