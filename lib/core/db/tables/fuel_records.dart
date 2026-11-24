import 'package:drift/drift.dart';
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
}
