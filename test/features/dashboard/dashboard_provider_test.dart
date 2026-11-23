import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/expiry_alert_service.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('sum of van net cash + unallocated equals global cash', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final tripDate = DateTime(now.year, now.month, 2);

    await db.into(db.appSettings).insert(
          const AppSettingsCompanion(
            key: Value('opening_cash_paisa'),
            value: Value('100000'),
          ),
        );

    final driverId = await db.into(db.drivers).insert(DriversCompanion.insert(
          name: 'Driver',
          monthlySalaryPaisa: 0,
          joinedDate: monthStart,
        ));

    final activeId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'ACTIVE-1'),
        );
    final soldId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'SOLD-1',
            status: const Value('sold'),
          ),
        );
    final deletedId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'DELETED-1',
            deletedAt: Value(now),
          ),
        );
    final idleActiveId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'ACTIVE-2'),
        );

    Future<int> insertTrip({
      required int vehicleId,
      required int fare,
      required int advance,
    }) {
      return db.into(db.trips).insert(TripsCompanion.insert(
            vehicleId: vehicleId,
            driverId: driverId,
            tripDate: tripDate,
            agreedFarePaisa: fare,
            advancePaisa: Value(advance),
            startOdo: const Value(0),
            status: const Value('completed'),
          ));
    }

    final activeTripId =
        await insertTrip(vehicleId: activeId, fare: 100000, advance: 10000);
    await insertTrip(vehicleId: soldId, fare: 70000, advance: 7000);
    await insertTrip(vehicleId: deletedId, fare: 30000, advance: 3000);

    await db.into(db.customerPayments).insert(CustomerPaymentsCompanion.insert(
          tripId: activeTripId,
          amountPaisa: 5000,
          paymentDate: tripDate,
        ));
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
          vehicleId: activeId,
          category: 'toll',
          amountPaisa: 2000,
          expenseDate: tripDate,
        ));
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
          vehicleId: deletedId,
          category: 'toll',
          amountPaisa: 500,
          expenseDate: tripDate,
        ));

    final loanId = await db.into(db.vehicleLoans).insert(
          VehicleLoansCompanion.insert(
            vehicleId: activeId,
            principalPaisa: 50000,
            annualInterestRateBps: 0,
            startDate: monthStart,
          ),
        );
    await db.into(db.loanInstallments).insert(
          LoanInstallmentsCompanion.insert(
            loanId: loanId,
            installmentDate: tripDate,
            totalPaidPaisa: 1000,
            principalPortionPaisa: 1000,
            interestPortionPaisa: 0,
          ),
        );

    for (final entry in {
      'salary_paid': 4000,
      'advance_given': 1000,
      'loan_given': 2000,
      'loan_repaid': 500,
    }.entries) {
      await db.into(db.driverTransactions).insert(
            DriverTransactionsCompanion.insert(
              driverId: driverId,
              type: entry.key,
              amountPaisa: entry.value,
              transactionDate: tripDate,
            ),
          );
    }

    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    final dashboard = await container.read(dashboardProvider.future);

    final includedRegNos =
        dashboard.vanSummaries.map((van) => van.regNo).toList();
    expect(includedRegNos, contains('ACTIVE-1'));
    expect(includedRegNos, contains('SOLD-1'));
    expect(includedRegNos, contains('ACTIVE-2'));
    expect(includedRegNos, isNot(contains('DELETED-1')));
    expect(
      dashboard.vanSummaries
          .firstWhere((van) => van.vehicleId == soldId)
          .status,
      'sold',
    );
    expect(
      dashboard.vanSummaries.firstWhere((van) => van.vehicleId == idleActiveId),
      isNotNull,
    );

    // Independent fixture arithmetic:
    // global = 100,000 opening + 25,500 receipts − 10,500 payments.
    expect(dashboard.cashBalancePaisa, 115000);
    // Included vans: ACTIVE-1 12,000 + SOLD-1 7,000 + ACTIVE-2 0.
    expect(dashboard.vanNetCashTotalPaisa, 19000);
    // 100,000 opening + 500 loan repayment − 4,000 salary − 1,000 advance
    // − 2,000 loan given + 2,500 cash from the soft-deleted van.
    expect(dashboard.unallocatedCashPaisa, 96000);
    expect(
      dashboard.vanNetCashTotalPaisa + dashboard.unallocatedCashPaisa,
      dashboard.cashBalancePaisa,
    );
  });

  test('dashboard expiry alerts honour the settings toggle', () async {
    SharedPreferences.setMockInitialValues({'expiry_alerts_enabled': false});
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final now = DateTime.now();
    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'EXP-OFF-1',
            insuranceExpiry: Value(
              DateTime(now.year, now.month, now.day + 3),
            ),
          ),
        );

    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    await container
        .read(expiryAlertsEnabledProvider.notifier)
        .setEnabled(false);
    final off = await container.read(dashboardProvider.future);
    expect(off.expiryAlerts, isEmpty);

    await container.read(expiryAlertsEnabledProvider.notifier).setEnabled(true);
    final on = await container.read(dashboardProvider.future);
    expect(on.expiryAlerts, hasLength(1));
    expect(on.expiryAlerts.single.type, kExpiryDocumentInsurance);
  });
}
