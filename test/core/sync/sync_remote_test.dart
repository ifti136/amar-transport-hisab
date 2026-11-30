import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/sync/sync_remote.dart';

void main() {
  test('every synced entity has a unique remote table', () {
    final tables = SyncEntity.values.map((entity) => entity.table).toSet();
    expect(tables, hasLength(SyncEntity.values.length));
  });

  test('only app settings use a composite owner/key identity', () {
    for (final entity in SyncEntity.values) {
      if (entity == SyncEntity.appSettings) {
        expect(entity.hasUuidId, isFalse);
        expect(entity.identityColumn, 'key');
        expect(entity.conflictTarget, 'owner_id,key');
      } else {
        expect(entity.hasUuidId, isTrue);
        expect(entity.identityColumn, 'id');
        expect(entity.conflictTarget, 'id');
      }
    }
  });

  test('Supabase schema covers every entity with owner-only RLS', () async {
    final sql = await File('supabase/schema.sql').readAsString();

    for (final entity in SyncEntity.values) {
      final table = entity.table;
      final policy = 'owner all ${table.replaceAll('_', ' ')}';

      expect(sql, contains('create table if not exists public.$table ('),
          reason: 'missing table $table');
      expect(
          sql, contains('alter table public.$table enable row level security;'),
          reason: 'missing RLS for $table');
      expect(sql, contains('create policy "$policy"'),
          reason: 'missing policy for $table');
      expect(
        sql,
        contains(
          'grant select, insert, update, delete on table public.$table to authenticated;',
        ),
        reason: 'missing grants for $table',
      );
      expect(
        sql,
        contains('on public.$table (owner_id, updated_at);'),
        reason: 'missing sync index for $table',
      );
    }

    final ownerColumns = RegExp(
      r'owner_id uuid not null default auth\.uid\(\)',
    ).allMatches(sql);
    expect(ownerColumns, hasLength(SyncEntity.values.length));
  });

  test('schema keeps one active registration per owner', () async {
    final sql = await File('supabase/schema.sql').readAsString();
    expect(
      sql,
      contains(
        'create unique index if not exists vehicles_owner_reg_active_idx',
      ),
    );
    expect(sql, contains('where deleted_at is null'));
  });
}
