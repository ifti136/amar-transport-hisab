import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'vehicles.dart';
import 'trips.dart';

class Expenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get tripId => integer().nullable().references(Trips, #id)();
  // Defaults plus owner-defined categories; stored values must be non-empty.
  TextColumn get category =>
      text().check(const CustomExpression<bool>('length(category) > 0'))();
  IntColumn get amountPaisa =>
      integer().check(amountPaisa.isBiggerThanValue(0))();
  DateTimeColumn get expenseDate => dateTime()();
  TextColumn get note => text().nullable()();
  // Local cache path on this device.
  TextColumn get photoPath => text().nullable()();
  // Supabase Storage object path; survives restore/sync. Set after upload.
  TextColumn get photoObjectPath => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // Cross-device identity. Local integer IDs stay; this UUID is the remote id.
  TextColumn get syncId => text().clientDefault(() => const Uuid().v4())();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}
