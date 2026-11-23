/// Pure rules for editing a trip's money fields.
///
/// The UI decides how to present an issue; it must not re-derive the rule.
enum TripMoneyIssue {
  advanceExceedsFare,
  fareBelowReceived,
  cannotUncancelRefunded,
}

/// Returns the first blocking issue, or null when the edit is allowed.
///
/// [paymentsPaisa] excludes the advance; `received = advance + payments`.
TripMoneyIssue? tripMoneyIssue({
  required int farePaisa,
  required int advancePaisa,
  required int paymentsPaisa,
  required String existingStatus,
  required String newStatus,
  required int refundedPaisa,
}) {
  if (advancePaisa > farePaisa) return TripMoneyIssue.advanceExceedsFare;
  if (farePaisa < advancePaisa + paymentsPaisa) {
    return TripMoneyIssue.fareBelowReceived;
  }
  if (existingStatus == 'cancelled' &&
      refundedPaisa > 0 &&
      newStatus != 'cancelled') {
    return TripMoneyIssue.cannotUncancelRefunded;
  }
  return null;
}
