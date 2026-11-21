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

/// Earliest date a dependent business-date picker may select.
///
/// Used when a row may not predate another record, e.g. a loan installment
/// cannot be dated before its loan. The bound is the later of
/// [kBooksStartDate] and [notBefore], compared as calendar dates.
DateTime firstPickerDateOnOrAfter(DateTime notBefore) {
  final day = startOfDay(notBefore);
  return day.isAfter(kBooksStartDate) ? day : kBooksStartDate;
}

/// Latest date a business-date picker may select: today (date only).
DateTime lastPickerDate() => startOfDay(DateTime.now());

/// Earliest date an expiry-date picker may select.
DateTime firstExpiryPickerDate(DateTime? existing) => firstPickerDate(existing);

/// Converts a user-selected inclusive calendar range into the `from`/`to`
/// instants that DAO range filters need. The selected end day is included in
/// full, even when the picker only carries a date.
({DateTime from, DateTime to}) inclusiveDateBounds(
  DateTime from,
  DateTime to,
) =>
    (from: startOfDay(from), to: endOfDay(to));

/// Keeps a picker's initial value inside its allowed bounds.
///
/// A stored business date that is somehow later than today must not make
/// `showDatePicker` assert; the picker opens on the nearest allowed day while
/// the row keeps its stored value until the user changes it.
DateTime clampPickerDate(
  DateTime value, {
  required DateTime first,
  required DateTime last,
}) {
  final day = startOfDay(value);
  if (day.isBefore(first)) return first;
  if (day.isAfter(last)) return last;
  return day;
}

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
