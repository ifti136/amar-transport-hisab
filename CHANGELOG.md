## [1.1.1+14] — 2026-11-18

Part 1B: reports across time, salary catch-up, expiry consistency and van cash
reconciliation.

- Salary accrual catches up every missed month and prorates the joining month by
  inclusive calendar days; soft-deleted accruals are not recreated and future
  joins accrue nothing. Inactive drivers are not backfilled (no left-date column).
- Expiry dates use one date-only `daysUntil` helper: a document is valid through
  its expiry day (`0`), and only a negative value is expired, on cards, detail,
  dashboard strip and reports.
- Vehicle P&L honours an arbitrary date range and vehicle filter, shows revenue,
  expenses, operating profit, loan interest and net profit per van (7 columns
  plus totals), and includes sold/retired vans with activity in range.
- Trip Register totals count only billable (completed, non-deleted) trips while
  cancelled/pending rows stay visible; the selected end day is fully included.
- Dashboard lists every active van plus sold/retired vans with activity, labels
  the vehicle figure "Van net cash", and shows a localized unallocated-cash row
  so `sum(van net cash) + unallocated = global cash`.
- Cash Flow report verified (A14): opening cash and separate lines for driver
  salary, advances, driver loans and vehicle loan installments; range filter
  reloads the figures.
- Documented the A35 decision: vehicle-loan principal is not treated as a cash
  receipt because van purchase is not tracked.
- Schema: unchanged (v2).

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
