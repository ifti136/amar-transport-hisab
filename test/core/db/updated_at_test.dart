import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/audit/audit_log.dart';
import 'package:transport_hisab/core/db/daos/vehicle_dao.dart';
import 'package:transport_hisab/core/db/database.dart';

void main() {
  test('F3: update and soft delete advance updated_at', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final dao = VehicleDao(db, AuditService(db));

    final id = await dao.insertWithAudit(
      VehiclesCompanion.insert(regNo: 'F3-0001'),
      userNote: 'seed',
    );
    // Put the row firmly in the past so a second-resolution timestamp is
    // unambiguous even on a fast machine.
    await db.customStatement(
      "UPDATE vehicles SET updated_at = 946684800 WHERE id = $id",
    );

    await dao.updateWithAudit(
      const VehiclesCompanion(type: Value('6 Wheel')),
      id: id,
      userNote: 'update',
    );
    var row = await dao.getByIdIncludingDeleted(id);
    expect(row.updatedAt.year, greaterThanOrEqualTo(2020));

    expect(await dao.isRegNoTaken('f3-0001'), isTrue);
    expect(await dao.isRegNoTaken('F3-0001', excludeId: id), isFalse);
    expect(await dao.isRegNoTaken('other'), isFalse);

    await db.customStatement(
      "UPDATE vehicles SET updated_at = 946684800 WHERE id = $id",
    );
    await dao.softDeleteWithAudit(id, userNote: 'delete');
    row = await dao.getByIdIncludingDeleted(id);
    expect(row.deletedAt, isNotNull);
    expect(row.updatedAt.year, greaterThanOrEqualTo(2020));

    await db.close();
  });
}
