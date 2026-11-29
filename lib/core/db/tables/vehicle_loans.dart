import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'vehicles.dart';

class VehicleLoans extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get principalPaisa =>
      integer().check(principalPaisa.isBiggerThanValue(0))();
  IntColumn get annualInterestRateBps => integer().check(annualInterestRateBps
      .isBiggerOrEqualValue(0))(); // basis points: 1200 = 12%
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // Cross-device identity. Local integer IDs stay; this UUID is the remote id.
  TextColumn get syncId => text().clientDefault(() => const Uuid().v4())();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}
