import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'vehicle_loans.dart';

class LoanInstallments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get loanId => integer().references(VehicleLoans, #id)();
  DateTimeColumn get installmentDate => dateTime()();
  IntColumn get totalPaidPaisa =>
      integer().check(totalPaidPaisa.isBiggerThanValue(0))();
  IntColumn get principalPortionPaisa =>
      integer().check(principalPortionPaisa.isBiggerOrEqualValue(0))();
  IntColumn get interestPortionPaisa =>
      integer().check(interestPortionPaisa.isBiggerOrEqualValue(0))();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // Cross-device identity. Local integer IDs stay; this UUID is the remote id.
  TextColumn get syncId => text().clientDefault(() => const Uuid().v4())();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}
