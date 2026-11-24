import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/backup/backup_service.dart';

void main() {
  test('old trip rows gain refund, distance, and null placeholder odometers',
      () {
    final row = BackupService.normalizeBackupRow('trips', {
      'id': 1,
      'startOdo': 0,
      'endOdo': 120,
      'status': 'completed',
    });
    expect(row['refundedPaisa'], 0);
    expect(row['distanceKm'], 120);
    expect(row['startOdo'], isNull);
    expect(row['endOdo'], 120);
  });

  test('old trip rows with real start/end keep the difference', () {
    final row = BackupService.normalizeBackupRow('trips', {
      'startOdo': 10000,
      'endOdo': 10250,
    });
    expect(row['distanceKm'], 250);
    expect(row['startOdo'], 10000);
  });

  test('old fuel rows convert REAL litres to centi-litres', () {
    final row = BackupService.normalizeBackupRow('fuel_records', {
      'litres': 10.5,
      'odometer': 0,
    });
    expect(row['litresCenti'], 1050);
    expect(row.containsKey('litres'), isFalse);
    expect(row['odometer'], isNull);
  });

  test('new fuel rows are left alone', () {
    final row = BackupService.normalizeBackupRow('fuel_records', {
      'litresCenti': 1050,
      'odometer': 500,
    });
    expect(row['litresCenti'], 1050);
    expect(row['odometer'], 500);
  });
}
