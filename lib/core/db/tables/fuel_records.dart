import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'vehicles.dart';
import 'expenses.dart';

class FuelRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get expenseId =>
      integer().references(Expenses, #id)(); // links to diesel expense
  // Hundredths of a litre. Integer storage keeps sums exact (F8).
  IntColumn get litresCenti =>
      integer().check(litresCenti.isBiggerThanValue(0))();
  IntColumn get ratePerLitrePaisa =>
      integer().check(ratePerLitrePaisa.isBiggerOrEqualValue(0))();
  IntColumn get odometer => integer()
      .nullable()
      .check(odometer.isNull() | odometer.isBiggerOrEqualValue(0))();
  DateTimeColumn get fuelDate => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // Cross-device identity. Local integer IDs stay; this UUID is the remote id.
  TextColumn get syncId => text().clientDefault(() => const Uuid().v4())();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}
