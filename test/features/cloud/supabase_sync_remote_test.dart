import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';
import 'package:transport_hisab/core/sync/sync_remote.dart';
import 'package:transport_hisab/features/cloud/supabase_sync_remote.dart';

void main() {
  late SupabaseClient client;
  late SupabaseSyncRemote remote;

  setUp(() {
    client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_abcdefghijklmnopqrstuv',
    );
    remote = SupabaseSyncRemote(client);
  });

  tearDown(() async {
    await client.dispose();
  });

  test('requires a signed-in user before reading', () async {
    await expectLater(
      remote.hasRows(SyncEntity.vehicles),
      throwsA(isA<SyncRemoteException>()),
    );
    await expectLater(
      remote.fetchUpdated(SyncEntity.trips),
      throwsA(isA<SyncRemoteException>()),
    );
  });

  test('requires a signed-in user before writing', () async {
    await expectLater(
      remote.upsert(SyncEntity.vehicles, [
        {'id': '00000000-0000-0000-0000-000000000000'},
      ]),
      throwsA(isA<SyncRemoteException>()),
    );
  });

  test('empty upsert does not touch auth or the network', () async {
    await remote.upsert(SyncEntity.vehicles, const []);
  });

  test('rejects an unbounded pull limit before any request', () async {
    await expectLater(
      remote.fetchUpdated(SyncEntity.vehicles, limit: 0),
      throwsA(isA<ArgumentError>()),
    );
    await expectLater(
      remote.fetchUpdated(SyncEntity.vehicles, limit: 1001),
      throwsA(isA<ArgumentError>()),
    );
  });
}
