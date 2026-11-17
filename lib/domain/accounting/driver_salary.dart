import 'dart:math' as math;

/// Pure salary-payable calculation for a driver.
///
/// [deductedPaisa] is the advance already deducted in earlier salary payments.
/// [deductionPaisa] is what the user typed as the new advance deduction. It is
/// clamped to the smaller of the outstanding advance and the pending salary
/// (= earned - paid - already deducted), so the UI, validator and save path
/// always use one canonical number.
class SalaryPayable {
  final int earnedPaisa;
  final int paidPaisa;
  final int deductedPaisa;
  final int outstandingAdvancePaisa;
  final int deductionPaisa;

  const SalaryPayable({
    required this.earnedPaisa,
    required this.paidPaisa,
    required this.deductedPaisa,
    required this.outstandingAdvancePaisa,
    required this.deductionPaisa,
  });

  /// Salary still owed before the new advance deduction.
  int get pendingPaisa =>
      math.max(0, earnedPaisa - paidPaisa - deductedPaisa);

  /// Largest deduction the user may apply now.
  int get maxDeductionPaisa =>
      math.min(pendingPaisa, math.max(0, outstandingAdvancePaisa));

  /// The user's deduction clamped into the valid range.
  int get clampedDeductionPaisa =>
      math.max(0, math.min(deductionPaisa, maxDeductionPaisa));

  /// Salary that can actually be paid after the clamped deduction.
  int get netPayablePaisa => pendingPaisa - clampedDeductionPaisa;
}
