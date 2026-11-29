import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/reports/trip_register_report.dart';

Trip trip({
  int id = 1,
  int vehicleId = 1,
  int fare = 0,
  int advance = 0,
  String status = 'completed',
  DateTime? deletedAt,
}) {
  final day = DateTime(2026, 1, 10);
  return Trip(
    id: id,
    vehicleId: vehicleId,
    driverId: 1,
    tripDate: day,
    agreedFarePaisa: fare,
    advancePaisa: advance,
    refundedPaisa: 0,
    startOdo: 0,
    status: status,
    createdAt: day,
    updatedAt: day,
    deletedAt: deletedAt,
    syncId: 'test-sync-$id',
    dirty: true,
  );
}

void main() {
  test('fare and advance totals count only completed non-deleted trips', () {
    final totals = tripRegisterTotals([
      trip(id: 1, fare: 100000, advance: 10000),
      trip(id: 2, fare: 50000, advance: 5000, status: 'pending'),
      trip(id: 3, fare: 70000, advance: 7000, status: 'cancelled'),
      trip(
        id: 4,
        fare: 30000,
        advance: 3000,
        deletedAt: DateTime(2026, 2, 1),
      ),
    ]);

    expect(totals.farePaisa, 100000);
    expect(totals.advancePaisa, 10000);
  });

  testWidgets('end-day trips and sold-van reg nos appear in the register',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final endOfMonth = DateTime(now.year, now.month + 1, 0, 23);

    final driverId = await db.into(db.drivers).insert(DriversCompanion.insert(
          name: 'Driver',
          monthlySalaryPaisa: 0,
          joinedDate: monthStart,
        ));
    final soldId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'SOLD-REG-1',
            status: const Value('sold'),
          ),
        );
    await db.into(db.trips).insert(TripsCompanion.insert(
          vehicleId: soldId,
          driverId: driverId,
          tripDate: endOfMonth,
          agreedFarePaisa: 123400,
          startOdo: const Value(0),
          status: const Value('completed'),
        ));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const TripRegisterReport(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    try {
      expect(find.text('SOLD-REG-1'), findsOneWidget);
      expect(find.text('Trip #1'), findsOneWidget);
      expect(find.text('completed'), findsOneWidget);
    } finally {
      // Unmount the ProviderScope and drain Drift stream timers before closing
      // the database, otherwise the test bed reports a pending timer.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await db.close();
    }
  });
}
