/// Suggested vehicle-loan interest for a period.
///
/// Simple interest on the principal still outstanding, using calendar days:
/// `outstandingPrincipalPaisa * annualInterestRateBps * days / (10000 * 365)`.
/// The result is rounded to the nearest paisa and clamped to zero. Dates are
/// compared as calendar dates, so the time of day never changes the day count.
int suggestedLoanInterestPaisa({
  required int outstandingPrincipalPaisa,
  required int annualInterestRateBps,
  required DateTime fromDate,
  required DateTime toDate,
}) {
  if (outstandingPrincipalPaisa <= 0 || annualInterestRateBps <= 0) return 0;

  // UTC date-only values avoid a 23/25-hour DST day truncating the count.
  final from = DateTime.utc(fromDate.year, fromDate.month, fromDate.day);
  final to = DateTime.utc(toDate.year, toDate.month, toDate.day);
  final days = to.difference(from).inDays;
  if (days <= 0) return 0;

  const denominator = 10000 * 365;
  final numerator =
      outstandingPrincipalPaisa * annualInterestRateBps * days;
  // Half-up rounding to the nearest paisa; both inputs are non-negative.
  final rounded = (numerator + denominator ~/ 2) ~/ denominator;
  return rounded < 0 ? 0 : rounded;
}
