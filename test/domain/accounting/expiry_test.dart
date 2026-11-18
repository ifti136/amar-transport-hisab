import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';
import 'package:transport_hisab/domain/accounting/models.dart';

ExpiryAlert alert(int daysLeft) => ExpiryAlert(
      vehicleId: 1,
      vehicleRegNo: 'DHAKA-1',
      type: 'insurance',
      expiryDate: DateTime(2026, 1, 10).add(Duration(days: daysLeft)),
      daysLeft: daysLeft,
    );

void main() {
  test('daysUntil is date-only and ignores time of day', () {
    final today = DateTime(2026, 3, 8, 23, 30);

    expect(daysUntil(DateTime(2026, 3, 8, 0, 30), today), 0);
    expect(daysUntil(DateTime(2026, 3, 9, 0, 1), today), 1);
    expect(daysUntil(DateTime(2026, 3, 7, 23, 59), today), -1);
  });

  test('daysUntil normalises UTC date parts across DST changes', () {
    // 2026-03-08 is a 23-hour day in many DST zones; UTC parts avoid truncation.
    expect(
      daysUntil(DateTime(2026, 3, 9), DateTime(2026, 3, 8)),
      1,
    );
  });

  test('expiry today is still active; only negative days are expired', () {
    expect(alert(0).status, isNot('expired'));
    expect(alert(0).status, 'critical');
    expect(alert(-1).status, 'expired');
    expect(alert(1).status, 'critical');
    expect(alert(8).status, 'warning');
    expect(alert(31).status, 'ok');
  });
}
