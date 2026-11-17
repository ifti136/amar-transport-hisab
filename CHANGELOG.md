## [1.1.0+13] — 2026-11-14

Part 1A accounting truth core.

- Cash is now opening cash + all receipts − all payments, with period
  opening/closing; trip advances and driver loan repayments count as receipts.
- Customer outstanding uses completed fares minus advances and payments, and
  clamps per customer. Overpayments and pending/cancelled advances show as
  separate customer credit.
- Customer and driver ledgers use prior activity for their opening balance and
  show trip advances (customer) and advance deductions (driver).
- Driver salary pending subtracts earlier advance deductions; driver balances
  include loans and opening balances with the correct sign.
- Dashboard profit is net of salary earned and loan interest, with operating
  profit broken out separately.
- Cash Flow report recomputes from its selected date range.
- Schema: unchanged (v2).
