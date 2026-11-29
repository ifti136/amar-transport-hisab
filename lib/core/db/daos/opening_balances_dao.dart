import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/app_settings.dart';
import '../tables/customers.dart';
import '../tables/drivers.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'base_dao.dart';
import 'customer_dao.dart';
import 'driver_loan_dao.dart';

class OpeningBalancesDao {
  final AppDatabase db;
  final AuditService audit;

  OpeningBalancesDao(this.db, this.audit);

  // Opening Cash (stored in app_settings)
  static const _openingCashKey = 'opening_cash_paisa';

  Future<int> getOpeningCash() async {
    final setting = await (db.select(db.appSettings)
          ..where((t) => t.key.equals(_openingCashKey)))
        .getSingleOrNull();
    return setting != null ? int.tryParse(setting.value) ?? 0 : 0;
  }

  Future<void> setOpeningCash(int amountPaisa) async {
    final oldSetting = await (db.select(db.appSettings)
          ..where((t) => t.key.equals(_openingCashKey)))
        .getSingleOrNull();

    final oldValue = oldSetting?.value ?? '0';
    final newValue = amountPaisa.toString();

    await db.into(db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: _openingCashKey,
            value: newValue,
            updatedAt: Value(DateTime.now()),
            dirty: const Value(true),
          ),
        );

    await audit.logUpdate(
      tableName: 'app_settings',
      rowId: 0, // app_settings uses key as PK
      oldValues: {'value': oldValue},
      newValues: {'value': newValue},
      userNote: 'Opening cash updated',
    );
  }

  // Customer Opening Balances (stored in customers table)
  Future<int> getCustomerOpeningBalance(int customerId) async {
    final customer = await (db.select(db.customers)
          ..where((t) => t.id.equals(customerId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return customer?.openingBalancePaisa ?? 0;
  }

  Future<void> setCustomerOpeningBalance(
      int customerId, int amountPaisa) async {
    final customerDao = CustomerDao(db, audit);
    final updated = await customerDao.updateWithAudit(
      CustomersCompanion(
        openingBalancePaisa: Value(amountPaisa),
        updatedAt: Value(DateTime.now()),
      ),
      id: customerId,
      userNote: 'Customer opening balance updated',
    );
    if (!updated) return;
  }

  // Driver Opening Balances (stored as driver_transaction type 'opening_balance')
  static const _driverOpeningBalanceType = 'opening_balance';

  Future<int> getDriverOpeningBalance(int driverId) async {
    final result = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals(_driverOpeningBalanceType)))
        .get();

    return result.fold<int>(0, (sum, t) => sum + t.amountPaisa);
  }

  Future<void> setDriverOpeningBalance(int driverId, int amountPaisa) async {
    final transactionDao = DriverTransactionDao(db, audit);

    // `.get()` (not `getSingleOrNull`) is deliberate: an older bug could have
    // left more than one opening row. Keep the first and soft-delete the rest
    // through the audited path so exactly one active row remains.
    final existing = await (db.select(db.driverTransactions)
          ..where((t) =>
              t.driverId.equals(driverId) &
              t.deletedAt.isNull() &
              t.type.equals(_driverOpeningBalanceType))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();

    if (existing.isNotEmpty) {
      final keep = existing.first;
      for (final duplicate in existing.skip(1)) {
        await transactionDao.softDeleteWithAudit(
          duplicate.id,
          userNote: 'Duplicate driver opening balance removed',
        );
      }

      await transactionDao.updateWithAudit(
        DriverTransactionsCompanion(
          amountPaisa: Value(amountPaisa),
          transactionDate: Value(kBooksStartDate),
          updatedAt: Value(DateTime.now()),
        ),
        id: keep.id,
        userNote: 'Driver opening balance updated',
      );
    } else if (amountPaisa != 0) {
      await transactionDao.insertWithAudit(
        DriverTransactionsCompanion(
          driverId: Value(driverId),
          type: const Value(_driverOpeningBalanceType),
          amountPaisa: Value(amountPaisa),
          transactionDate: Value(kBooksStartDate),
          note: const Value('Driver opening balance'),
        ),
        userNote: 'Driver opening balance added',
      );
    }
  }

  // Get all opening balances for display
  Future<Map<String, dynamic>> getAllOpeningBalances() async {
    final cash = await getOpeningCash();

    // Include credit (negative) balances as well as debits; zero rows add no
    // information and are omitted.
    final customers = await (db.select(db.customers)
          ..where((t) => t.deletedAt.isNull()))
        .get();

    final drivers =
        await (db.select(db.drivers)..where((t) => t.deletedAt.isNull())).get();

    final driverBalances = <int, int>{};
    for (final driver in drivers) {
      final balance = await getDriverOpeningBalance(driver.id);
      if (balance != 0) {
        driverBalances[driver.id] = balance;
      }
    }

    return {
      'cash': cash,
      'customers': {
        for (var c in customers)
          if (c.openingBalancePaisa != 0) c.id: c.openingBalancePaisa,
      },
      'drivers': driverBalances,
    };
  }
}
