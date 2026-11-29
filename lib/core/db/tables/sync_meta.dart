import 'package:drift/drift.dart';

/// Local-only sync bookkeeping (cursor, last error, baseline). Never backed up
/// and cleared on restore so a restored device re-syncs from scratch.
class SyncMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
