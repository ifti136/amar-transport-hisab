import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/vehicle_dao.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';

void main() {
  test('expiring docs use a date-only half-open 31-day cutoff', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final dao = VehicleDao(db, AuditService(db));

    final today = businessDate(DateTime.now());
    DateTime daysFromToday(int days) =>
        DateTime(today.year, today.month, today.day + days);

    Future<void> add(String regNo, DateTime? insurance) {
      return db.into(db.vehicles).insert(
            VehiclesCompanion.insert(
              regNo: regNo,
              insuranceExpiry: Value(insurance),
            ),
          );
    }

    await add('EXPIRED', daysFromToday(-1));
    await add('TODAY', daysFromToday(0));
    await add('IN-30', daysFromToday(30));
    await add('IN-31', daysFromToday(31));
    await add('NONE', null);
    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'SOLD',
            insuranceExpiry: Value(daysFromToday(1)),
            status: const Value('sold'),
          ),
        );

    final vehicles = await dao.getVehiclesWithExpiringDocs();
    final regNos = vehicles.map((vehicle) => vehicle.regNo).toList();

    expect(regNos, containsAll(['EXPIRED', 'TODAY', 'IN-30']));
    expect(regNos, isNot(contains('IN-31')));
    expect(regNos, isNot(contains('NONE')));
    expect(regNos, isNot(contains('SOLD')));
  });
}
