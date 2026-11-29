import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

class Vehicles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get regNo => text().withLength(min: 1, max: 20)();
  TextColumn get type => text().withDefault(const Constant('Covered Van'))();
  DateTimeColumn get insuranceExpiry => dateTime().nullable()();
  DateTimeColumn get fitnessExpiry => dateTime().nullable()();
  DateTimeColumn get taxExpiry => dateTime().nullable()();
  TextColumn get status => text()
      .withDefault(const Constant('active'))
      .check(status.isIn(['active', 'sold', 'retired']))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // Cross-device identity. Local integer IDs stay; this UUID is the remote id.
  TextColumn get syncId => text().clientDefault(() => const Uuid().v4())();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}
