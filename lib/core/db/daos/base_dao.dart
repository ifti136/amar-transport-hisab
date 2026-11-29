import 'package:drift/drift.dart';
import '../database.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';

abstract class BaseDao<T, C extends Insertable> {
  final AppDatabase db;
  final AuditService audit;
  final String tableName;

  BaseDao(this.db, this.audit, {required this.tableName});

  // Insert with audit logging
  Future<int> insertWithAudit(C companion, {String? userNote}) async {
    final id = await db.into(table).insert(companion);
    final newRow = await getByIdIncludingDeleted(id);
    final rowSyncId = _syncIdOf(newRow);
    final newValues = companionToMap(companion);
    if (rowSyncId != null) newValues['sync_id'] = rowSyncId;
    await audit.logInsert(
      tableName: tableName,
      rowId: id,
      newValues: newValues,
      userNote: userNote,
      rowSyncId: rowSyncId,
    );
    return id;
  }

  // Update with audit logging
  Future<bool> updateWithAudit(
    C companion, {
    required int id,
    String? userNote,
  }) async {
    final oldRow = await getById(id);
    if (oldRow == null) return false;

    final oldValues = rowToMap(oldRow);
    // Every write must advance updated_at for sync cursors and last-write-wins.
    // All BaseDao tables have an updatedAt column; generated companions all
    // expose copyWith, so this stays type-safe at runtime.
    final stamped =
        (companion as dynamic).copyWith(updatedAt: Value(DateTime.now())) as C;
    await (db.update(table)
          ..where((t) => ((t as dynamic).id as Expression<int>).equals(id)))
        .write(stamped);

    // Audit the final persisted row, not the partial companion. Absent
    // companion fields are not changes; comparing the full rows avoids
    // writing false "field cleared" audit entries for untouched columns.
    final newRow = await getByIdIncludingDeleted(id);
    final newValues =
        newRow != null ? rowToMap(newRow) : companionToMap(companion);
    await audit.logUpdate(
      tableName: tableName,
      rowId: id,
      oldValues: oldValues,
      newValues: newValues,
      userNote: userNote,
      rowSyncId: _syncIdOf(newRow) ?? _syncIdOf(oldRow),
    );
    return true;
  }

  // Soft delete with audit logging
  Future<bool> softDeleteWithAudit(int id, {String? userNote}) async {
    final oldRow = await getById(id);
    if (oldRow == null) return false;

    final now = DateTime.now();
    await db.customUpdate(
      'UPDATE $tableName SET deleted_at = ?, updated_at = ? WHERE id = ?',
      variables: [
        Variable.withDateTime(now),
        Variable.withDateTime(now),
        Variable.withInt(id),
      ],
      updates: {table},
    );
    await audit.logSoftDelete(
      tableName: tableName,
      rowId: id,
      userNote: userNote,
      rowSyncId: _syncIdOf(oldRow),
    );
    return true;
  }

  // Hard delete with audit logging (use with caution)
  Future<bool> hardDeleteWithAudit(int id, {String? userNote}) async {
    final oldRow = await getById(id);
    if (oldRow == null) return false;

    final oldValues = rowToMap(oldRow);
    await db.customUpdate(
      'DELETE FROM $tableName WHERE id = ?',
      variables: [Variable.withInt(id)],
      updates: {table},
    );
    await audit.logDelete(
      tableName: tableName,
      rowId: id,
      oldValues: oldValues,
      userNote: userNote,
      rowSyncId: _syncIdOf(oldRow),
    );
    return true;
  }

  // Get by ID (excludes soft-deleted by default)
  Future<dynamic> getById(int id) async {
    return (db.select(table)
          ..where((t) {
            final idCol = (t as dynamic).id as Expression<int>;
            final delCol = (t as dynamic).deletedAt as Expression<DateTime>;
            return idCol.equals(id) & delCol.isNull();
          }))
        .getSingleOrNull();
  }

  // Get by ID including soft-deleted
  Future<dynamic> getByIdIncludingDeleted(int id) async {
    return (db.select(table)
          ..where((t) => ((t as dynamic).id as Expression<int>).equals(id)))
        .getSingleOrNull();
  }

  // Watch all active rows
  Stream<List<dynamic>> watchAll() {
    return (db.select(table)
          ..where((t) =>
              ((t as dynamic).deletedAt as Expression<DateTime>).isNull()))
        .watch();
  }

  // Get all active rows
  Future<List<dynamic>> getAll() async {
    return (db.select(table)
          ..where((t) =>
              ((t as dynamic).deletedAt as Expression<DateTime>).isNull()))
        .get();
  }

  String? _syncIdOf(dynamic row) {
    if (row == null) return null;
    return (row as dynamic).syncId as String?;
  }

  // Abstract getters to be implemented by subclasses
  TableInfo get table;

  // Helper methods to be implemented by subclasses
  Map<String, dynamic> companionToMap(C companion);
  Map<String, dynamic> rowToMap(dynamic row);
}
