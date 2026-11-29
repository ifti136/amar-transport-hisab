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
    expect(row['syncId'], isNotEmpty);
    expect(row['dirty'], isTrue);
    expect(row['syncedAt'], isNull);
  });

  test('old trip rows with real start/end keep the difference', () {
    final row = BackupService.normalizeBackupRow('trips', {
      'startOdo': 10000,
      'endOdo': 10250,
    });
    expect(row['distanceKm'], 250);
    expect(row['startOdo'], 10000);
    expect(row['syncId'], isNotEmpty);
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
    expect(row['syncId'], isNotEmpty);
  });

  test('old app settings gain sync bookkeeping', () {
    final row = BackupService.normalizeBackupRow('app_settings', {
      'key': 'business_name',
      'value': 'Amar Transport',
    });
    expect(row['updatedAt'], isNotNull);
    expect(row['dirty'], isTrue);
    expect(row['syncedAt'], isNull);
    expect(row.containsKey('syncId'), isFalse);
  });

  test('every synced table gets a non-empty sync id', () {
    for (final table in [
      'vehicles',
      'drivers',
      'customers',
      'trips',
      'customer_payments',
      'expenses',
      'fuel_records',
      'driver_transactions',
      'vehicle_loans',
      'loan_installments',
      'audit_log',
    ]) {
      final row = BackupService.normalizeBackupRow(table, {'id': 1});
      expect(row['syncId'], isNotEmpty, reason: table);
      expect(row['dirty'], isTrue, reason: table);
      expect(row['syncedAt'], isNull, reason: table);
    }
  });

  test('existing sync ids are preserved on restore', () {
    final row = BackupService.normalizeBackupRow('vehicles', {
      'id': 1,
      'syncId': 'existing-uuid',
      'dirty': false,
      'syncedAt': '2026-01-01T00:00:00.000',
    });
    expect(row['syncId'], 'existing-uuid');
    expect(row['dirty'], isTrue);
    expect(row['syncedAt'], isNull);
  });
}
