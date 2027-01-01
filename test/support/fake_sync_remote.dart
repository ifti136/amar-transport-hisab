import 'package:transport_hisab/core/sync/sync_remote.dart';

class FakeSyncRemote implements SyncRemote {
  final Map<SyncEntity, List<Map<String, dynamic>>> upserts = {};
  final List<SyncEntity> upsertCalls = [];
  final List<SyncEntity> fetchCalls = [];
  final List<DateTime?> fetchSince = [];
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
    fetchCalls.add(entity);
    fetchSince.add(since);

    var rows = List<Map<String, dynamic>>.from(rowsFor(entity));
    if (since != null) {
      rows = rows.where((row) {
        final parsed = _parse(row['server_updated_at'] ?? row['updated_at']);
        return parsed == null || !parsed.isBefore(since);
      }).toList();
    }
    rows.sort((a, b) {
      final left = _parse(a['server_updated_at'] ?? a['updated_at']);
      final right = _parse(b['server_updated_at'] ?? b['updated_at']);
      if (left == null && right == null) return 0;
      if (left == null) return -1;
      if (right == null) return 1;
      return left.compareTo(right);
    });
    return rows.take(limit).toList();
  }

  static DateTime? _parse(Object? value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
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
