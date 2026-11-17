import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/domain/accounting/driver_salary.dart';

void main() {
  test('pending salary and net payable after deduction', () {
    const payable = SalaryPayable(
      earnedPaisa: 1200000,
      paidPaisa: 200000,
      outstandingAdvancePaisa: 300000,
      deductedPaisa: 0,
      deductionPaisa: 250000,
    );

    expect(payable.pendingPaisa, 1000000);
    expect(payable.maxDeductionPaisa, 300000);
    expect(payable.clampedDeductionPaisa, 250000);
    expect(payable.netPayablePaisa, 750000);
  });

  test('deduction is clamped to outstanding advance and payable', () {
    const advanceLimited = SalaryPayable(
      earnedPaisa: 100000,
      paidPaisa: 0,
      outstandingAdvancePaisa: 40000,
      deductedPaisa: 0,
      deductionPaisa: 90000,
    );
    expect(advanceLimited.clampedDeductionPaisa, 40000);
    expect(advanceLimited.netPayablePaisa, 60000);

    const payableLimited = SalaryPayable(
      earnedPaisa: 50000,
      paidPaisa: 0,
      outstandingAdvancePaisa: 90000,
      deductedPaisa: 0,
      deductionPaisa: 70000,
    );
    expect(payableLimited.maxDeductionPaisa, 50000);
    expect(payableLimited.netPayablePaisa, 0);
  });

  test('negative input and overpaid salary do not create negative payable', () {
    const overpaid = SalaryPayable(
      earnedPaisa: 100000,
      paidPaisa: 150000,
      outstandingAdvancePaisa: 20000,
      deductedPaisa: 0,
      deductionPaisa: -5000,
    );
    expect(overpaid.pendingPaisa, 0);
    expect(overpaid.maxDeductionPaisa, 0);
    expect(overpaid.clampedDeductionPaisa, 0);
    expect(overpaid.netPayablePaisa, 0);

    const negativeAdvance = SalaryPayable(
      earnedPaisa: 100000,
      paidPaisa: 0,
      outstandingAdvancePaisa: -20000,
      deductedPaisa: 0,
      deductionPaisa: 5000,
    );
    expect(negativeAdvance.maxDeductionPaisa, 0);
    expect(negativeAdvance.netPayablePaisa, 100000);
  });
}
