import 'package:supabase/supabase.dart';

import '../../core/sync/sync_remote.dart';

/// [SyncRemote] backed by the owner's Supabase project.
///
/// The SQL policies in `supabase/schema.sql` restrict every table to
/// `owner_id = auth.uid()`. This adapter still adds the current owner id to
/// pushed rows so an insert cannot accidentally rely on a stale value.
class SupabaseSyncRemote implements SyncRemote {
  final SupabaseClient _client;

  SupabaseSyncRemote(this._client);

  String get _ownerId {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const SyncRemoteException('Sign in before syncing');
    }
    return userId;
  }

  @override
  Future<bool> hasRows(SyncEntity entity) async {
    final ownerId = _ownerId;
    final rows = await _client
        .from(entity.table)
        .select(entity.identityColumn)
        .eq('owner_id', ownerId)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchUpdated(
    SyncEntity entity, {
    DateTime? since,
    int limit = 500,
  }) async {
    if (limit < 1 || limit > 1000) {
      throw ArgumentError.value(limit, 'limit', 'must be between 1 and 1000');
    }

    final ownerId = _ownerId;
    var query = _client.from(entity.table).select().eq('owner_id', ownerId);

    if (since != null) {
      query =
          query.gte('server_updated_at', since.toUtc().toIso8601String());
    }

    final rows = await query.order('server_updated_at', ascending: true).limit(limit);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  @override
  Future<void> upsert(
    SyncEntity entity,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;

    final ownerId = _ownerId;
    final payload = rows.map((row) {
      final encoded = <String, dynamic>{};
      for (final entry in row.entries) {
        encoded[entry.key] = _jsonValue(entry.value);
      }
      encoded['owner_id'] = ownerId;
      return encoded;
    }).toList();

    await _client
        .from(entity.table)
        .upsert(payload, onConflict: entity.conflictTarget);
  }

  static Object? _jsonValue(Object? value) {
    if (value is DateTime) return value.toUtc().toIso8601String();
    return value;
  }
}
