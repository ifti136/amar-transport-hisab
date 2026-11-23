import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/reports/ledger_report_data.dart';

void main() {
  late AppDatabase db;
  late int activeVanId;
  late int soldVanId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final joined = DateTime(2025, 1, 1);
    final driverId = await db.into(db.drivers).insert(DriversCompanion.insert(
          name: 'Driver',
          monthlySalaryPaisa: 0,
          joinedDate: joined,
        ));

    activeVanId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'ACTIVE-1'),
        );
    soldVanId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'SOLD-1',
            status: const Value('sold'),
          ),
        );
    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'RETIRED-1',
            status: const Value('retired'),
          ),
        );

    Future<void> trip({
      required int vehicleId,
      required DateTime date,
      required int fare,
    }) {
      return db.into(db.trips).insert(TripsCompanion.insert(
            vehicleId: vehicleId,
            driverId: driverId,
            tripDate: date,
            agreedFarePaisa: fare,
            startOdo: const Value(0),
            status: const Value('completed'),
          ));
    }

    await trip(
        vehicleId: activeVanId, date: DateTime(2026, 1, 10), fare: 100000);
    await trip(vehicleId: activeVanId, date: DateTime(2026, 2, 5), fare: 50000);
    // A trip late on the last day of January must be included when the UI turns
    // an inclusive end date into a half-open boundary.
    await trip(
      vehicleId: soldVanId,
      date: DateTime(2026, 1, 31, 23, 59),
      fare: 70000,
    );

    await db.into(db.expenses).insert(ExpensesCompanion.insert(
          vehicleId: activeVanId,
          category: 'toll',
          amountPaisa: 30000,
          expenseDate: DateTime(2026, 1, 15),
        ));

    final loanId = await db.into(db.vehicleLoans).insert(
          VehicleLoansCompanion.insert(
            vehicleId: activeVanId,
            principalPaisa: 50000,
            annualInterestRateBps: 0,
            startDate: DateTime(2026, 1, 1),
          ),
        );
    await db.into(db.loanInstallments).insert(
          LoanInstallmentsCompanion.insert(
            loanId: loanId,
            installmentDate: DateTime(2026, 1, 25),
            totalPaidPaisa: 5000,
            principalPortionPaisa: 0,
            interestPortionPaisa: 5000,
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  Future<VehiclePnlData> buildFor({
    required DateTime from,
    required DateTime toExclusive,
    int? vehicleId,
  }) async {
    final data = await loadLedgerReportData(db);
    return buildVehiclePnl(
      data: data,
      from: from,
      toExclusive: toExclusive,
      vehicleId: vehicleId,
    );
  }

  test('changing the range changes revenue and rows', () async {
    final january = await buildFor(
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );
    final february = await buildFor(
      from: DateTime(2026, 2, 1),
      toExclusive: DateTime(2026, 3, 1),
    );

    expect(january.rows, hasLength(2));
    expect(january.totals.revenuePaisa, 170000);
    expect(february.rows, hasLength(1));
    expect(february.rows.single.regNo, 'ACTIVE-1');
    expect(february.totals.revenuePaisa, 50000);
  });

  test('a sold van appears in its range and disappears outside it', () async {
    final january = await buildFor(
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );
    final march = await buildFor(
      from: DateTime(2026, 3, 1),
      toExclusive: DateTime(2026, 4, 1),
    );

    expect(january.rows.map((row) => row.regNo), contains('SOLD-1'));
    expect(march.rows, isEmpty);
    expect(march.totals.revenuePaisa, 0);
  });

  test('the vehicle filter keeps only the selected van', () async {
    final soldOnly = await buildFor(
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
      vehicleId: soldVanId,
    );
    final activeOnly = await buildFor(
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
      vehicleId: activeVanId,
    );

    expect(soldOnly.rows, hasLength(1));
    expect(soldOnly.rows.single.regNo, 'SOLD-1');
    expect(soldOnly.totals.revenuePaisa, 70000);
    expect(activeOnly.rows, hasLength(1));
    expect(activeOnly.rows.single.regNo, 'ACTIVE-1');
  });

  test('columns and totals are computed per van', () async {
    final january = await buildFor(
      from: DateTime(2026, 1, 1),
      toExclusive: DateTime(2026, 2, 1),
    );

    final active =
        january.rows.firstWhere((row) => row.regNo == 'ACTIVE-1').figures;
    expect(active.tripCount, 1);
    expect(active.revenuePaisa, 100000);
    expect(active.expensePaisa, 30000);
    expect(active.operatingProfitPaisa, 70000);
    expect(active.loanInterestPaisa, 5000);
    expect(active.netProfitPaisa, 65000);

    expect(january.totals.tripCount, 2);
    expect(january.totals.revenuePaisa, 170000);
    expect(january.totals.expensePaisa, 30000);
    expect(january.totals.operatingProfitPaisa, 140000);
    expect(january.totals.loanInterestPaisa, 5000);
    expect(january.totals.netProfitPaisa, 135000);
    expect(
      january.rows.map((row) => row.regNo),
      isNot(contains('RETIRED-1')),
    );
  });
}
