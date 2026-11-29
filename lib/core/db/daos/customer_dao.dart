import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/customers.dart';
import '../tables/trips.dart';
import '../tables/customer_payments.dart';
import '../ledger_mapper.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart' as ledger;
import 'base_dao.dart';

class CustomerDao extends BaseDao<Customers, CustomersCompanion> {
  CustomerDao(super.db, super.audit) : super(tableName: 'customers');

  @override
  TableInfo get table => db.customers;

  @override
  Map<String, dynamic> companionToMap(CustomersCompanion companion) {
    return {
      'name': companion.name.valueOrNull,
      'phone': companion.phone.valueOrNull,
      'opening_balance_paisa': companion.openingBalancePaisa.valueOrNull,
      'created_at': companion.createdAt.valueOrNull?.toIso8601String(),
      'updated_at': companion.updatedAt.valueOrNull?.toIso8601String(),
      'sync_id': companion.syncId.valueOrNull,
      'deleted_at': companion.deletedAt.valueOrNull?.toIso8601String(),
    };
  }

  @override
  Map<String, dynamic> rowToMap(dynamic row) {
    return {
      'id': row.id,
      'name': row.name,
      'phone': row.phone,
      'opening_balance_paisa': row.openingBalancePaisa,
      'created_at': row.createdAt.toIso8601String(),
      'updated_at': row.updatedAt.toIso8601String(),
      'sync_id': row.syncId,
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  // Get active customers
  Stream<List<Customer>> watchActiveCustomers() {
    return (db.select(db.customers)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<List<Customer>> getActiveCustomers() async {
    return (db.select(db.customers)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  Future<List<Trip>> _customerTrips(int customerId) async {
    return (db.select(db.trips)
          ..where(
              (t) => t.customerId.equals(customerId) & t.deletedAt.isNull()))
        .get();
  }

  Future<List<CustomerPayment>> _customerPayments(
    int customerId,
    Iterable<int> tripIds,
  ) async {
    final ids = tripIds.toList();
    final query = db.select(db.customerPayments)
      ..where((t) => t.deletedAt.isNull());
    if (ids.isEmpty) {
      query.where((t) => t.customerId.equals(customerId));
    } else {
      query.where((t) => t.customerId.equals(customerId) | t.tripId.isIn(ids));
    }
    return query.get();
  }

  /// All-time customer account, computed by the pure domain.
  Future<ledger.CustomerAccount?> getCustomerAccount(int customerId) async {
    final customer = await getById(customerId) as Customer?;
    if (customer == null) return null;

    final trips = await _customerTrips(customerId);
    final payments =
        await _customerPayments(customerId, trips.map((t) => t.id));

    return ledger.customerAccount(
      customer: customer.toLedgerRow(),
      trips: trips.map((t) => t.toLedgerRow()).toList(),
      payments: payments.map((p) => p.toLedgerRow()).toList(),
    );
  }

  /// Ledger for a half-open range `[from, toExclusive)`.
  ///
  /// Callers with an inclusive UI end date must add one day before calling.
  Future<ledger.CustomerLedgerResult?> getCustomerLedger(
    int customerId,
    DateTime from,
    DateTime toExclusive,
  ) async {
    final customer = await getById(customerId) as Customer?;
    if (customer == null) return null;

    final trips = await _customerTrips(customerId);
    final payments =
        await _customerPayments(customerId, trips.map((t) => t.id));

    return ledger.customerLedger(
      customer: customer.toLedgerRow(),
      trips: trips.map((t) => t.toLedgerRow()).toList(),
      payments: payments.map((p) => p.toLedgerRow()).toList(),
      from: from,
      toExclusive: toExclusive,
    );
  }
}
