import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/domain/accounting/trip_rules.dart';

void main() {
  test('A22: fare 10,000 cannot drop to 1,000 with 3,000 received', () {
    expect(
      tripMoneyIssue(
        farePaisa: 100000,
        advancePaisa: 0,
        paymentsPaisa: 300000,
        existingStatus: 'completed',
        newStatus: 'completed',
        refundedPaisa: 0,
      ),
      TripMoneyIssue.fareBelowReceived,
    );
  });

  test('A22: advance above fare is rejected', () {
    expect(
      tripMoneyIssue(
        farePaisa: 100000,
        advancePaisa: 100001,
        paymentsPaisa: 0,
        existingStatus: 'pending',
        newStatus: 'pending',
        refundedPaisa: 0,
      ),
      TripMoneyIssue.advanceExceedsFare,
    );
  });

  test('A22: a refunded cancelled trip cannot be un-cancelled', () {
    expect(
      tripMoneyIssue(
        farePaisa: 100000,
        advancePaisa: 50000,
        paymentsPaisa: 0,
        existingStatus: 'cancelled',
        newStatus: 'completed',
        refundedPaisa: 50000,
      ),
      TripMoneyIssue.cannotUncancelRefunded,
    );
  });

  test('A22: exact fare and full refund paths are allowed', () {
    expect(
      tripMoneyIssue(
        farePaisa: 300000,
        advancePaisa: 0,
        paymentsPaisa: 300000,
        existingStatus: 'completed',
        newStatus: 'completed',
        refundedPaisa: 0,
      ),
      isNull,
    );
    expect(
      tripMoneyIssue(
        farePaisa: 100000,
        advancePaisa: 50000,
        paymentsPaisa: 0,
        existingStatus: 'cancelled',
        newStatus: 'cancelled',
        refundedPaisa: 50000,
      ),
      isNull,
    );
  });
}
