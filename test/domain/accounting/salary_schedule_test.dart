import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/domain/accounting/salary_schedule.dart';

void main() {
  test('a 30-day month joined on the 16th earns half salary', () {
    expect(
      salaryForMonth(
        monthlySalaryPaisa: 3000000,
        month: DateTime(2026, 4),
        joinedDate: DateTime(2026, 4, 16),
      ),
      1500000,
    );
  });

  test('months before joining earn nothing', () {
    expect(
      salaryForMonth(
        monthlySalaryPaisa: 3000000,
        month: DateTime(2026, 3),
        joinedDate: DateTime(2026, 4, 16),
      ),
      0,
    );
  });

  test('later months earn the full salary', () {
    expect(
      salaryForMonth(
        monthlySalaryPaisa: 3000000,
        month: DateTime(2026, 5),
        joinedDate: DateTime(2026, 4, 16),
      ),
      3000000,
    );
  });

  test('joining on the first day earns the full month', () {
    expect(
      salaryForMonth(
        monthlySalaryPaisa: 3000000,
        month: DateTime(2026, 4),
        joinedDate: DateTime(2026, 4, 1),
      ),
      3000000,
    );
  });

  test('proration rounds to the nearest paisa with integers', () {
    // 16 inclusive days of a 31-day month: 1,000,000 × 16 / 31 = 516,129.03.
    expect(
      salaryForMonth(
        monthlySalaryPaisa: 1000000,
        month: DateTime(2026, 1),
        joinedDate: DateTime(2026, 1, 16),
      ),
      516129,
    );
    // 12 inclusive days of a 31-day month: 100 × 12 / 31 = 38.71 → 39.
    expect(
      salaryForMonth(
        monthlySalaryPaisa: 100,
        month: DateTime(2026, 1),
        joinedDate: DateTime(2026, 1, 20),
      ),
      39,
    );
  });
}
