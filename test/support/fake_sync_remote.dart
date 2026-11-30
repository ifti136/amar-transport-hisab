import 'package:transport_hisab/core/sync/sync_remote.dart';

class FakeSyncRemote implements SyncRemote {
  final Map<SyncEntity, List<Map<String, dynamic>>> upserts = {};
  final List<SyncEntity> upsertCalls = [];
  Future<void> Function(
    SyncEntity entity,
    List<Map<String, dynamic>> rows,
  )? onUpsert;
  Object? failWith;

  List<Map<String, dynamic>> rowsFor(SyncEntity entity) =>
      upserts[entity] ?? const [];

  int get totalRows =>
      upserts.values.fold(0, (total, rows) => total + rows.length);

  @override
  Future<bool> hasRows(SyncEntity entity) async => rowsFor(entity).isNotEmpty;

  @override
  Future<List<Map<String, dynamic>>> fetchUpdated(
    SyncEntity entity, {
    DateTime? since,
    int limit = 500,
  }) async {
    return rowsFor(entity).take(limit).toList();
  }

  @override
  Future<void> upsert(
    SyncEntity entity,
    List<Map<String, dynamic>> rows,
  ) async {
    upsertCalls.add(entity);
    if (failWith != null) throw failWith!;
    await onUpsert?.call(entity, rows);
    upserts
        .putIfAbsent(entity, () => [])
        .addAll(rows.map((row) => Map<String, dynamic>.from(row)));
  }
}
