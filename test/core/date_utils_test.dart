import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/date_utils.dart';

void main() {
  test('inclusiveDateBounds covers the whole selected end day', () {
    final bounds = inclusiveDateBounds(
      DateTime(2026, 6, 1, 14, 30),
      DateTime(2026, 6, 10),
    );

    expect(bounds.from, DateTime(2026, 6, 1));
    expect(bounds.to, DateTime(2026, 6, 10, 23, 59, 59, 999));
    expect(bounds.to.isAfter(DateTime(2026, 6, 10, 18, 45)), isTrue);
  });

  test('monthly and annual inclusive bounds keep the whole final day', () {
    final january =
        inclusiveDateBounds(DateTime(2026, 1, 1), DateTime(2026, 1, 31));
    expect(january.to, DateTime(2026, 1, 31, 23, 59, 59, 999));

    final year =
        inclusiveDateBounds(DateTime(2026, 1, 1), DateTime(2026, 12, 31));
    expect(year.to, DateTime(2026, 12, 31, 23, 59, 59, 999));
  });

  test('business-date pickers keep old records selectable and cap at today',
      () {
    final old = DateTime(2019, 12, 31);
    final beforeBooks = DateTime(1999, 6, 1);

    // firstDate is min(books start, existing): a 2019 record opens on 2019
    // while the picker still starts at 2000, and a pre-2000 record lowers it.
    expect(firstPickerDate(old), kBooksStartDate);
    expect(firstPickerDate(beforeBooks), beforeBooks);
    expect(firstPickerDate(DateTime(2026, 1, 1)), kBooksStartDate);
    expect(lastPickerDate(), startOfDay(DateTime.now()));
    expect(
      lastPickerDate().isAfter(DateTime.now().add(const Duration(days: 1))),
      isFalse,
    );
  });

  test('dependent picker lower bound is the later of books start and the date',
      () {
    // A 2024 loan must not allow installments back to 2000.
    expect(
      firstPickerDateOnOrAfter(DateTime(2024, 3, 15)),
      DateTime(2024, 3, 15),
    );
    // The time part is ignored.
    expect(
      firstPickerDateOnOrAfter(DateTime(2024, 3, 15, 18, 45)),
      DateTime(2024, 3, 15),
    );
    // A pre-2000 loan start still clamps to books start.
    expect(
      firstPickerDateOnOrAfter(DateTime(1999, 6, 1)),
      kBooksStartDate,
    );
    expect(firstPickerDateOnOrAfter(kBooksStartDate), kBooksStartDate);
  });

  test('expiry pickers stay in the future and extend for far-future values',
      () {
    final today = startOfDay(DateTime.now());
    final suggested = DateTime(today.year + 10, today.month, today.day);
    final old = DateTime(2019, 1, 1);
    final farFuture = DateTime(today.year + 20, 1, 1);

    expect(firstExpiryPickerDate(old), kBooksStartDate);
    expect(
      firstExpiryPickerDate(DateTime(1999, 1, 1)),
      DateTime(1999, 1, 1),
    );
    expect(lastExpiryPickerDate(null), suggested);
    expect(lastExpiryPickerDate(old), suggested);
    expect(lastExpiryPickerDate(farFuture), farFuture);
    expect(
      lastExpiryPickerDate(farFuture).isAfter(today),
      isTrue,
      reason: 'editing a far-future expiry must not clamp to today',
    );
  });

  test('clampPickerDate keeps an out-of-range existing value from asserting',
      () {
    final first = DateTime(2000, 1, 1);
    final last = DateTime(2026, 11, 19);

    expect(
      clampPickerDate(DateTime(2019, 1, 1), first: first, last: last),
      DateTime(2019, 1, 1),
    );
    expect(
      clampPickerDate(DateTime(2030, 1, 1), first: first, last: last),
      last,
    );
    expect(
      clampPickerDate(DateTime(1990, 1, 1), first: first, last: last),
      first,
    );
  });
}
