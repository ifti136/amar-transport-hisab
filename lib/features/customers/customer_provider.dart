import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/db/daos/customer_dao.dart';
import 'package:transport_hisab/core/db/daos/trip_dao.dart';
import 'package:transport_hisab/core/db/daos/customer_payment_dao.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart' as ledger;

/// Customer DAO provider
final customerDaoProvider = Provider<CustomerDao>((ref) {
  final db = ref.watch(databaseProvider);
  final audit = ref.watch(auditServiceProvider);
  return CustomerDao(db, audit);
});

/// Trip DAO provider
final tripDaoProvider = Provider<TripDao>((ref) {
  final db = ref.watch(databaseProvider);
  final audit = ref.watch(auditServiceProvider);
  return TripDao(db, audit);
});

/// Customer Payment DAO provider
final customerPaymentDaoProvider = Provider<CustomerPaymentDao>((ref) {
  final db = ref.watch(databaseProvider);
  final audit = ref.watch(auditServiceProvider);
  return CustomerPaymentDao(db, audit);
});

/// Stream of active customers
final activeCustomersProvider = StreamProvider<List<Customer>>((ref) {
  final dao = ref.watch(customerDaoProvider);
  return dao.watchActiveCustomers();
});

/// Stream of trips with filters
final tripsProvider = StreamProvider.family<List<Trip>, TripFilter>((ref, filter) {
  final dao = ref.watch(tripDaoProvider);
  return dao.watchTrips(
    from: filter.from,
    to: filter.to,
    vehicleId: filter.vehicleId,
    customerId: filter.customerId,
    driverId: filter.driverId,
    status: filter.status,
  );
});

/// Trip filter class
class TripFilter {
  final DateTime? from;
  final DateTime? to;
  final int? vehicleId;
  final int? customerId;
  final int? driverId;
  final String? status;

  const TripFilter({
    this.from,
    this.to,
    this.vehicleId,
    this.customerId,
    this.driverId,
    this.status,
  });

  TripFilter copyWith({
    DateTime? from,
    DateTime? to,
    int? vehicleId,
    int? customerId,
    int? driverId,
    String? status,
  }) {
    return TripFilter(
      from: from ?? this.from,
      to: to ?? this.to,
      vehicleId: vehicleId ?? this.vehicleId,
      customerId: customerId ?? this.customerId,
      driverId: driverId ?? this.driverId,
      status: status ?? this.status,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TripFilter &&
          runtimeType == other.runtimeType &&
          from == other.from &&
          to == other.to &&
          vehicleId == other.vehicleId &&
          customerId == other.customerId &&
          driverId == other.driverId &&
          status == other.status;

  @override
  int get hashCode =>
      from.hashCode ^
      to.hashCode ^
      vehicleId.hashCode ^
      customerId.hashCode ^
      driverId.hashCode ^
      status.hashCode;
}

/// Provider for trip with outstanding
final tripWithOutstandingProvider = FutureProvider.family<TripWithOutstanding?, int>((ref, tripId) async {
  final dao = ref.watch(tripDaoProvider);
  return dao.getTripWithOutstanding(tripId);
});

/// Provider for trips with outstanding for a customer
final tripsWithOutstandingForCustomerProvider = FutureProvider.family<List<TripWithOutstanding>, int>((ref, customerId) async {
  final dao = ref.watch(tripDaoProvider);
  return dao.getTripsWithOutstandingForCustomer(customerId);
});

/// All-time customer account used by the customer list badge.
final customerAccountProvider =
    FutureProvider.family<ledger.CustomerAccount?, int>((ref, customerId) async {
  final dao = ref.watch(customerDaoProvider);
  return dao.getCustomerAccount(customerId);
});

/// Provider for the customer ledger. The UI end date is inclusive; the domain
/// receives a half-open range.
final customerLedgerProvider = FutureProvider.family<ledger.CustomerLedgerResult?, CustomerLedgerFilter>((ref, filter) async {
  final dao = ref.watch(customerDaoProvider);
  final toExclusive = DateTime(filter.to.year, filter.to.month, filter.to.day + 1);
  return dao.getCustomerLedger(filter.customerId, filter.from, toExclusive);
});

class CustomerLedgerFilter {
  final int customerId;
  final DateTime from;
  final DateTime to;

  const CustomerLedgerFilter({
    required this.customerId,
    required this.from,
    required this.to,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerLedgerFilter &&
          runtimeType == other.runtimeType &&
          customerId == other.customerId &&
          from == other.from &&
          to == other.to;

  @override
  int get hashCode => customerId.hashCode ^ from.hashCode ^ to.hashCode;
}