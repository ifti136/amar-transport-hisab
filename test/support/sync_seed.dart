import 'package:drift/drift.dart';
import 'package:transport_hisab/core/db/database.dart';

class SeededSyncRows {
  final Vehicle vehicle;
  final Driver driver;
  final Customer customer;
  final Trip trip;
  final CustomerPayment payment;
  final Expense expense;
  final FuelRecord fuel;
  final DriverTransaction driverTx;
  final VehicleLoan loan;
  final LoanInstallment installment;

  const SeededSyncRows({
    required this.vehicle,
    required this.driver,
    required this.customer,
    required this.trip,
    required this.payment,
    required this.expense,
    required this.fuel,
    required this.driverTx,
    required this.loan,
    required this.installment,
  });
}

Future<SeededSyncRows> seedSyncRows(AppDatabase db) async {
  final now = DateTime(2026, 1, 1, 10);

  final vehicleId = await db.into(db.vehicles).insert(
        VehiclesCompanion.insert(regNo: 'DHA-11-1111'),
      );
  final vehicle = await (db.select(db.vehicles)
        ..where((t) => t.id.equals(vehicleId)))
      .getSingle();

  final driverId = await db.into(db.drivers).insert(
        DriversCompanion.insert(
          name: 'Rahim',
          monthlySalaryPaisa: 1500000,
          joinedDate: now,
        ),
      );
  final driver = await (db.select(db.drivers)
        ..where((t) => t.id.equals(driverId)))
      .getSingle();

  final customerId = await db.into(db.customers).insert(
        CustomersCompanion.insert(
          name: 'Karim',
          openingBalancePaisa: const Value(50000),
        ),
      );
  final customer = await (db.select(db.customers)
        ..where((t) => t.id.equals(customerId)))
      .getSingle();

  final tripId = await db.into(db.trips).insert(
        TripsCompanion.insert(
          vehicleId: vehicleId,
          driverId: driverId,
          customerId: Value(customerId),
          tripDate: now,
          agreedFarePaisa: 250000,
          status: const Value('completed'),
        ),
      );
  final trip = await (db.select(db.trips)..where((t) => t.id.equals(tripId)))
      .getSingle();

  final paymentId = await db.into(db.customerPayments).insert(
        CustomerPaymentsCompanion.insert(
          tripId: tripId,
          customerId: Value(customerId),
          amountPaisa: 100000,
          paymentDate: now,
        ),
      );
  final payment = await (db.select(db.customerPayments)
        ..where((t) => t.id.equals(paymentId)))
      .getSingle();

  final expenseId = await db.into(db.expenses).insert(
        ExpensesCompanion.insert(
          vehicleId: vehicleId,
          tripId: Value(tripId),
          category: 'Diesel',
          amountPaisa: 30000,
          expenseDate: now,
          photoObjectPath: const Value('receipts/u/receipt.jpg'),
        ),
      );
  final expense = await (db.select(db.expenses)
        ..where((t) => t.id.equals(expenseId)))
      .getSingle();

  final fuelId = await db.into(db.fuelRecords).insert(
        FuelRecordsCompanion.insert(
          vehicleId: vehicleId,
          expenseId: expenseId,
          litresCenti: 1000,
          ratePerLitrePaisa: 30000,
          fuelDate: now,
        ),
      );
  final fuel = await (db.select(db.fuelRecords)
        ..where((t) => t.id.equals(fuelId)))
      .getSingle();

  final driverTxId = await db.into(db.driverTransactions).insert(
        DriverTransactionsCompanion.insert(
          driverId: driverId,
          type: 'salary_paid',
          amountPaisa: 100000,
          transactionDate: now,
        ),
      );
  final driverTx = await (db.select(db.driverTransactions)
        ..where((t) => t.id.equals(driverTxId)))
      .getSingle();

  final loanId = await db.into(db.vehicleLoans).insert(
        VehicleLoansCompanion.insert(
          vehicleId: vehicleId,
          principalPaisa: 5000000,
          annualInterestRateBps: 1200,
          startDate: now,
        ),
      );
  final loan = await (db.select(db.vehicleLoans)
        ..where((t) => t.id.equals(loanId)))
      .getSingle();

  final installmentId = await db.into(db.loanInstallments).insert(
        LoanInstallmentsCompanion.insert(
          loanId: loanId,
          installmentDate: now,
          totalPaidPaisa: 500000,
          principalPortionPaisa: 450000,
          interestPortionPaisa: 50000,
        ),
      );
  final installment = await (db.select(db.loanInstallments)
        ..where((t) => t.id.equals(installmentId)))
      .getSingle();

  await db.into(db.appSettings).insert(
        AppSettingsCompanion.insert(
          key: 'business_name',
          value: 'Amar Transport',
        ),
      );
  await db.into(db.appSettings).insert(
        AppSettingsCompanion.insert(
          key: 'opening_cash_paisa',
          value: '500000',
        ),
      );
  await db.into(db.appSettings).insert(
        AppSettingsCompanion.insert(
          key: 'theme_mode',
          value: 'dark',
        ),
      );

  await db.into(db.auditLog).insert(
        AuditLogCompanion.insert(
          targetTable: 'vehicles',
          rowId: vehicleId,
          fieldName: 'reg_no',
          oldValue: const Value('old'),
          newValue: const Value('DHA-11-1111'),
          action: 'update',
          rowSyncId: Value(vehicle.syncId),
        ),
      );

  return SeededSyncRows(
    vehicle: vehicle,
    driver: driver,
    customer: customer,
    trip: trip,
    payment: payment,
    expense: expense,
    fuel: fuel,
    driverTx: driverTx,
    loan: loan,
    installment: installment,
  );
}
