import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/features/backup/backup_service.dart';

void main() {
  test('restore clears local sync metadata so the device re-syncs', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.into(db.syncMeta).insert(
          SyncMetaCompanion.insert(key: 'pull_cursor', value: 'stale'),
        );

    final dir = await Directory.systemTemp.createTemp('hisab_restore_test');
    final file = File('${dir.path}/backup.json');
    await file.writeAsString(jsonEncode({
      'version': BackupService.backupVersion,
      'vehicles': <Object>[],
      'drivers': <Object>[],
      'customers': <Object>[],
      'trips': <Object>[],
      'customer_payments': <Object>[],
      'expenses': <Object>[],
      'fuel_records': <Object>[],
      'driver_transactions': <Object>[],
      'vehicle_loans': <Object>[],
      'loan_installments': <Object>[],
      'audit_log': <Object>[],
      'app_settings': <Object>[],
    }));

    await BackupService.restoreBackup(db, file, createSnapshot: false);

    expect(await db.select(db.syncMeta).get(), isEmpty);
    await db.close();
    await dir.delete(recursive: true);
  });
}
