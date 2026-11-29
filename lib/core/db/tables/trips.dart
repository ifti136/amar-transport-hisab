import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'vehicles.dart';
import 'drivers.dart';
import 'customers.dart';

class Trips extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get driverId => integer().references(Drivers, #id)();
  IntColumn get customerId => integer().nullable().references(Customers, #id)();
  TextColumn get customCustomerName => text().nullable()();
  DateTimeColumn get tripDate => dateTime()();
  IntColumn get agreedFarePaisa =>
      integer().check(agreedFarePaisa.isBiggerOrEqualValue(0))();
  IntColumn get advancePaisa => integer()
      .withDefault(const Constant(0))
      .check(advancePaisa.isBiggerOrEqualValue(0))();
  IntColumn get refundedPaisa => integer()
      .withDefault(const Constant(0))
      .check(refundedPaisa.isBiggerOrEqualValue(0))();
  DateTimeColumn get refundDate => dateTime().nullable()();
  // Legacy absolute odometer readings. New trips record distanceKm instead.
  IntColumn get startOdo => integer()
      .nullable()
      .check(startOdo.isNull() | startOdo.isBiggerOrEqualValue(0))();
  IntColumn get endOdo => integer()
      .nullable()
      .check(endOdo.isNull() | endOdo.isBiggerOrEqualValue(0))();
  IntColumn get distanceKm => integer()
      .nullable()
      .check(distanceKm.isNull() | distanceKm.isBiggerOrEqualValue(0))();
  TextColumn get status => text()
      .withDefault(const Constant('pending'))
      .check(status.isIn(['pending', 'completed', 'cancelled']))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // Cross-device identity. Local integer IDs stay; this UUID is the remote id.
  TextColumn get syncId => text().clientDefault(() => const Uuid().v4())();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}
