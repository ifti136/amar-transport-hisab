import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/domain/accounting/loan_interest.dart';

void main() {
  group('suggestedLoanInterestPaisa', () {
    test('one year at 12% on 10,000 Taka is 1,200 Taka', () {
      final interest = suggestedLoanInterestPaisa(
        outstandingPrincipalPaisa: 1000000,
        annualInterestRateBps: 1200,
        fromDate: DateTime(2025, 1, 1),
        toDate: DateTime(2026, 1, 1),
      );
      expect(interest, 120000);
    });

    test('a 31-day month is counted as 31 days', () {
      final interest = suggestedLoanInterestPaisa(
        outstandingPrincipalPaisa: 1000000,
        annualInterestRateBps: 1200,
        fromDate: DateTime(2025, 1, 1),
        toDate: DateTime(2025, 2, 1),
      );
      // 1,000,000 * 1200 * 31 / (10000 * 365) = 10191.78 -> 10192.
      expect(interest, 10192);
    });

    test('leap-year February is counted as 29 days', () {
      final interest = suggestedLoanInterestPaisa(
        outstandingPrincipalPaisa: 1000000,
        annualInterestRateBps: 1200,
        fromDate: DateTime(2024, 2, 1),
        toDate: DateTime(2024, 3, 1),
      );
      // 1,000,000 * 1200 * 29 / (10000 * 365) = 9534.25 -> 9534.
      expect(interest, 9534);
    });

    test('zero or negative day counts produce zero', () {
      expect(
        suggestedLoanInterestPaisa(
          outstandingPrincipalPaisa: 1000000,
          annualInterestRateBps: 1200,
          fromDate: DateTime(2025, 1, 10),
          toDate: DateTime(2025, 1, 10),
        ),
        0,
      );
      expect(
        suggestedLoanInterestPaisa(
          outstandingPrincipalPaisa: 1000000,
          annualInterestRateBps: 1200,
          fromDate: DateTime(2025, 1, 10),
          toDate: DateTime(2025, 1, 9),
        ),
        0,
      );
    });

    test('rounds to the nearest paisa (half up)', () {
      // 1 * 5000 * 365 / (10000 * 365) = exactly 0.5 paisa.
      expect(
        suggestedLoanInterestPaisa(
          outstandingPrincipalPaisa: 1,
          annualInterestRateBps: 5000,
          fromDate: DateTime(2025, 1, 1),
          toDate: DateTime(2026, 1, 1),
        ),
        1,
      );
    });

    test('time of day does not change the day count', () {
      final withTimes = suggestedLoanInterestPaisa(
        outstandingPrincipalPaisa: 1000000,
        annualInterestRateBps: 1200,
        fromDate: DateTime(2025, 1, 1, 23, 30),
        toDate: DateTime(2025, 2, 1, 1, 15),
      );
      expect(withTimes, 10192);
    });

    test('a backdated from-date accrues from that date only', () {
      final interest = suggestedLoanInterestPaisa(
        outstandingPrincipalPaisa: 1000000,
        annualInterestRateBps: 1200,
        fromDate: DateTime(2025, 1, 1),
        toDate: DateTime(2025, 1, 11),
      );
      // 10 days: 1,000,000 * 1200 * 10 / (10000 * 365) = 3287.67 -> 3288.
      expect(interest, 3288);
    });

    test('zero principal or zero rate produces zero', () {
      expect(
        suggestedLoanInterestPaisa(
          outstandingPrincipalPaisa: 0,
          annualInterestRateBps: 1200,
          fromDate: DateTime(2025, 1, 1),
          toDate: DateTime(2025, 2, 1),
        ),
        0,
      );
      expect(
        suggestedLoanInterestPaisa(
          outstandingPrincipalPaisa: 1000000,
          annualInterestRateBps: 0,
          fromDate: DateTime(2025, 1, 1),
          toDate: DateTime(2025, 2, 1),
        ),
        0,
      );
    });
  });
}
