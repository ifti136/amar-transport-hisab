/// Rules for removing a wrongly entered money record.
enum DeleteBlock {
  none,
  notDeletable,
  advanceAlreadyDeducted,
  loanAlreadyRepaid,
  refundExceedsReceived,
}

/// Whether a driver ledger row may be removed.
///
/// [advanceOutstandingPaisa] and [loanOutstandingPaisa] are the all-time
/// figures including the row being removed.
DeleteBlock driverEntryDeleteBlock({
  required String type,
  required int amountPaisa,
  required int advanceOutstandingPaisa,
  required int loanOutstandingPaisa,
}) {
  switch (type) {
    case 'advance_given':
      return advanceOutstandingPaisa < amountPaisa
          ? DeleteBlock.advanceAlreadyDeducted
          : DeleteBlock.none;
    case 'loan_given':
      return loanOutstandingPaisa < amountPaisa
          ? DeleteBlock.loanAlreadyRepaid
          : DeleteBlock.none;
    case 'salary_paid':
    case 'advance_deducted':
    case 'loan_repaid':
      return DeleteBlock.none;
    default:
      return DeleteBlock.notDeletable;
  }
}

/// A cancelled trip must not end up refunding more than was received.
DeleteBlock paymentDeleteBlock({
  required bool tripCancelled,
  required int advancePaisa,
  required int otherPaymentsPaisa,
  required int refundedPaisa,
}) {
  if (tripCancelled && advancePaisa + otherPaymentsPaisa < refundedPaisa) {
    return DeleteBlock.refundExceedsReceived;
  }
  return DeleteBlock.none;
}
