import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/cloud/remote_backup_service.dart';

void main() {
  test('object names are timestamped and path-safe', () {
    final name = RemoteBackupService.objectName(
      DateTime.utc(2026, 11, 27, 9, 5, 3),
    );
    expect(name, 'backup-2026-11-27T09-05-03-000Z.json');
    expect(RemoteBackupService.isSafeObjectName(name), isTrue);
  });

  test('rejects traversal and non-backup names', () {
    expect(RemoteBackupService.isSafeObjectName('../backup-x.json'), isFalse);
    expect(RemoteBackupService.isSafeObjectName('backup-x.json/../y'), isFalse);
    expect(RemoteBackupService.isSafeObjectName('notes.json'), isFalse);
    expect(RemoteBackupService.isSafeObjectName('backup-x.txt'), isFalse);
  });
}
