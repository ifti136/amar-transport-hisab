/// Salary owed for one calendar month.
///
/// A driver earns nothing before the month they joined, the joining month is
/// prorated by the inclusive calendar days worked, and later months are full
/// salary. Rounding is to the nearest paisa using integer arithmetic.
int salaryForMonth({
  required int monthlySalaryPaisa,
  required DateTime month,
  required DateTime joinedDate,
}) {
  final targetMonth = DateTime(month.year, month.month);
  final joinedMonth = DateTime(joinedDate.year, joinedDate.month);

  if (targetMonth.isBefore(joinedMonth)) return 0;
  if (targetMonth.isAfter(joinedMonth)) return monthlySalaryPaisa;

  final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
  final daysWorked = daysInMonth - joinedDate.day + 1;
  return (monthlySalaryPaisa * daysWorked + daysInMonth ~/ 2) ~/ daysInMonth;
}
