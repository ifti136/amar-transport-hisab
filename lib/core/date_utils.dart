/// Calendar-date helpers shared by every screen that stores a business date.
///
/// Business dates are stored as local calendar dates (`YYYY-MM-DD` semantics).
/// These helpers never shift time zones; they only normalise the time part or
/// compute safe picker bounds.
library;

/// The fixed date used for "books start" rows such as a driver's opening
/// balance. It matches the earliest date the business-date pickers allow.
final DateTime kBooksStartDate = DateTime(2000, 1, 1);

/// Strips the time part from [value].
DateTime startOfDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// The last instant of [value]'s calendar day.
DateTime endOfDay(DateTime value) =>
    DateTime(value.year, value.month, value.day, 23, 59, 59, 999);

/// The first instant of the calendar day after [value].
DateTime nextDay(DateTime value) =>
    DateTime(value.year, value.month, value.day + 1);

/// Earliest date a business-date picker may select.
///
/// When an existing record predates [kBooksStartDate], keep it selectable so
/// editing an old row cannot assert.
DateTime firstPickerDate(DateTime? existing) {
  if (existing == null) return kBooksStartDate;
  final day = startOfDay(existing);
  return day.isBefore(kBooksStartDate) ? day : kBooksStartDate;
}

/// Latest date a business-date picker may select: today (date only).
DateTime lastPickerDate() => startOfDay(DateTime.now());

/// Earliest date an expiry-date picker may select.
DateTime firstExpiryPickerDate(DateTime? existing) => firstPickerDate(existing);

/// Latest date an expiry-date picker may select.
///
/// Expiry dates are naturally in the future, so the usual business-date cap
/// does not apply. The bound is ten years from today, extended to the existing
/// value when a stored expiry is already further out.
DateTime lastExpiryPickerDate(DateTime? existing) {
  final now = startOfDay(DateTime.now());
  final suggested = DateTime(now.year + 10, now.month, now.day);
  if (existing == null) return suggested;
  final day = startOfDay(existing);
  return day.isAfter(suggested) ? day : suggested;
}
