/// Cross-device sync tables.
///
/// The local database keeps integer primary keys. The remote database uses the
/// row's `sync_id` UUID as its primary key, so this enum is the single place
/// that maps a local business table to its remote table name.
enum SyncEntity {
  vehicles('vehicles', 'id'),
  drivers('drivers', 'id'),
  customers('customers', 'id'),
  trips('trips', 'id'),
  customerPayments('customer_payments', 'id'),
  expenses('expenses', 'id'),
  fuelRecords('fuel_records', 'id'),
  driverTransactions('driver_transactions', 'id'),
  vehicleLoans('vehicle_loans', 'id'),
  loanInstallments('loan_installments', 'id'),
  auditLog('audit_log', 'id'),
  appSettings('app_settings', 'owner_id,key');

  const SyncEntity(this.table, this.conflictTarget);

  /// Remote table name in the owner's Supabase project.
  final String table;

  /// Column list passed to PostgREST's `on_conflict` upsert option.
  final String conflictTarget;

  /// `app_settings` is keyed by `(owner_id, key)`; every other synced table has
  /// a UUID `id` that mirrors the local `sync_id`.
  bool get hasUuidId => this != SyncEntity.appSettings;

  /// Column used by [SyncRemote.hasRows] to avoid selecting a full row.
  String get identityColumn => hasUuidId ? 'id' : 'key';

  /// Business tables that identify a real set of books. Settings and audit
  /// alone do not count when deciding whether the cloud already has data.
  static const businessEntities = [
    vehicles,
    drivers,
    customers,
    trips,
    customerPayments,
    expenses,
    fuelRecords,
    driverTransactions,
    vehicleLoans,
    loanInstallments,
  ];

  /// Parents before children, so remote foreign keys always exist when a
  /// child row is upserted. Settings precede audit rows; audit has no FK, but
  /// keeping it last means its `row_sync_id` points at an already-pushed row.
  static const pushOrder = [
    ...businessEntities,
    appSettings,
    auditLog,
  ];

  /// Pull parents before children so a child can resolve its local FK as soon
  /// as its parent has been inserted. Audit rows come last so their target row
  /// can be linked by `row_sync_id`.
  static const pullOrder = pushOrder;
}

/// Error raised by the sync transport before a request can be made.
class SyncRemoteException implements Exception {
  final String message;

  const SyncRemoteException(this.message);

  @override
  String toString() => 'SyncRemoteException: $message';
}

/// Transport boundary between the sync engine and the owner's Supabase project.
///
/// Rows are plain JSON-compatible maps using remote column names. The adapter
/// adds `owner_id`; callers do not need to know the signed-in user id.
abstract class SyncRemote {
  /// Whether the remote table has at least one row for the current owner.
  ///
  /// Used by the first-connect flow to distinguish an empty cloud project from
  /// one that already contains books.
  Future<bool> hasRows(SyncEntity entity);

  /// Rows received by the server at or after [since], oldest first.
  ///
  /// A null [since] starts from the beginning of time. [limit] must be between
  /// 1 and 1000 so a pull cannot accidentally download an unbounded table.
  Future<List<Map<String, dynamic>>> fetchUpdated(
    SyncEntity entity, {
    DateTime? since,
    int limit = 500,
  });

  /// Inserts or updates rows by the entity's conflict target.
  ///
  /// Callers pass complete rows: PostgREST's merge upsert nulls columns that
  /// are missing from the payload. The adapter owns the current owner id and
  /// overwrites any stale `owner_id` in [rows].
  Future<void> upsert(
    SyncEntity entity,
    List<Map<String, dynamic>> rows,
  );
}
