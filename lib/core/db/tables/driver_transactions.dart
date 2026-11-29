import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'drivers.dart';

class DriverTransactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get driverId => integer().references(Drivers, #id)();
  TextColumn get type => text().check(type.isIn([
        'salary_earned',
        'salary_paid',
        'advance_given',
        'advance_deducted',
        'loan_given',
        'loan_repaid',
        'opening_balance',
      ]))();
  IntColumn get amountPaisa =>
      integer().check(amountPaisa.isBiggerOrEqualValue(0))();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // Cross-device identity. Local integer IDs stay; this UUID is the remote id.
  TextColumn get syncId => text().clientDefault(() => const Uuid().v4())();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}
