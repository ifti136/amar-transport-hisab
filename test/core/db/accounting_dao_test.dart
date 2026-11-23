import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/customer_dao.dart';
import 'package:transport_hisab/core/db/daos/driver_loan_dao.dart';
import 'package:transport_hisab/core/db/daos/trip_dao.dart';
import 'package:transport_hisab/core/db/database.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  late AppDatabase db;
  late CustomerDao customerDao;
  late DriverTransactionDao driverDao;
  late TripDao tripDao;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final audit = AuditService(db);
    customerDao = CustomerDao(db, audit);
    driverDao = DriverTransactionDao(db, audit);
    tripDao = TripDao(db, audit);
  });

  tearDown(() async {
    await db.close();
  });

  test('DAO account and ledger queries use the canonical domain formulas',
      () async {
    final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(regNo: 'GA-11-1111'),
        );
    final driverId = await db.into(db.drivers).insert(
          DriversCompanion.insert(
            name: 'Karim',
            monthlySalaryPaisa: 1200000,
            joinedDate: DateTime(2026, 1, 1),
          ),
        );
    final customerId = await db.into(db.customers).insert(
          CustomersCompanion.insert(name: 'Rahim'),
        );

    final tripId = await db.into(db.trips).insert(
          TripsCompanion.insert(
            vehicleId: vehicleId,
            driverId: driverId,
            customerId: Value(customerId),
            tripDate: DateTime(2026, 1, 10),
            agreedFarePaisa: 1000000,
            advancePaisa: const Value(300000),
            startOdo: const Value(0),
            status: const Value('completed'),
          ),
        );
    await db.into(db.trips).insert(
          TripsCompanion.insert(
            vehicleId: vehicleId,
            driverId: driverId,
            customerId: Value(customerId),
            tripDate: DateTime(2026, 1, 12),
            agreedFarePaisa: 50000,
            advancePaisa: const Value(50000),
            startOdo: const Value(0),
            status: const Value('pending'),
          ),
        );
    await db.into(db.customerPayments).insert(
          CustomerPaymentsCompanion.insert(
            tripId: tripId,
            customerId: Value(customerId),
            amountPaisa: 200000,
            paymentDate: DateTime(2026, 1, 15),
          ),
        );

    await db.into(db.driverTransactions).insert(
          DriverTransactionsCompanion.insert(
            driverId: driverId,
            type: 'salary_earned',
            amountPaisa: 200000,
            transactionDate: DateTime(2026, 1, 31),
          ),
        );
    await db.into(db.driverTransactions).insert(
          DriverTransactionsCompanion.insert(
            driverId: driverId,
            type: 'advance_given',
            amountPaisa: 50000,
            transactionDate: DateTime(2026, 1, 5),
          ),
        );
    await db.into(db.driverTransactions).insert(
          DriverTransactionsCompanion.insert(
            driverId: driverId,
            type: 'advance_deducted',
            amountPaisa: 50000,
            transactionDate: DateTime(2026, 1, 31),
          ),
        );
    await db.into(db.driverTransactions).insert(
          DriverTransactionsCompanion.insert(
            driverId: driverId,
            type: 'salary_paid',
            amountPaisa: 150000,
            transactionDate: DateTime(2026, 1, 31),
          ),
        );

    final account = await customerDao.getCustomerAccount(customerId);
    expect(account, isNotNull);
    expect(account!.outstandingPaisa, 500000);
    expect(account.creditPaisa, 50000);

    final customerLedger = await customerDao.getCustomerLedger(
      customerId,
      DateTime(2026, 1, 1),
      DateTime(2026, 2, 1),
    );
    expect(customerLedger, isNotNull);
    expect(customerLedger!.openingPaisa, 0);
    expect(customerLedger.closingPaisa, 450000);
    expect(customerLedger.entries.map((e) => e.type), contains('trip_fare'));

    final trip = await tripDao.getTripWithOutstanding(tripId);
    expect(trip, isNotNull);
    expect(trip!.totalPaid, 200000);
    expect(trip.outstanding, 500000);

    final driverAccount = await driverDao.getDriverAccount(driverId);
    expect(driverAccount.salaryPendingPaisa, 0);
    expect(driverAccount.advanceOutstandingPaisa, 0);
    expect(driverAccount.balancePaisa, 0);

    final driverLedger = await driverDao.getDriverLedger(
      driverId,
      DateTime(2026, 1, 1),
      DateTime(2026, 2, 1),
    );
    expect(driverLedger.closingPaisa, 0);

    expect(
      await driverDao.getDriverBalance(driverId, DateTime(2026, 1, 31, 23, 59)),
      0,
    );
    expect(
      await driverDao.getOutstandingAdvance(
          driverId, DateTime(2026, 1, 31, 23, 59)),
      0,
    );
  });
}
