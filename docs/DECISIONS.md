# Decisions

## Per-van cash and outstanding labels (2026-11, revised Part 1B)

**Decision:** The per-van figure is named **Van net cash** (formerly "Net cash (all time)") and the outstanding figure stays **Trip outstanding (all time)**. Both are computed by `computeVanMetrics()` in `lib/domain/accounting/van_metrics.dart` and documented in `docs/ACCOUNTING.md` §2.x.

The dashboard also shows a localized **cash not attached to a live van** row so the owner can see that:

```
sum(Van net cash for listed vans) + unallocated cash = global cash
```

**Why:** The values are attributed to one van only; they exclude global opening cash, driver salary/advances/loans, customer opening balances and cash attached to soft-deleted vehicles. Calling either a "balance" would falsely imply they reconcile with the dashboard's global `cashBalancePaisa` / `totalOutstandingPaisa`; the explicit unallocated row makes the reconciliation instead of hiding it.

## Monthly salary accrual trigger and catch-up (2026-11, revised Part 1B)

**Decision:** Monthly salary accrual runs from `_AppLockOverlayState` (app start + `AppLifecycleState.resumed`) through `salaryAccrualTriggerProvider`, and again before `PaySalarySheet` loads its totals. `SalaryAccrualService.ensureMonthlySalaryAccrued` now loops every month from the driver's joining month to the current month. The joining month is prorated by inclusive calendar days via the shared pure `salaryForMonth` helper; later months are full salary. The existence check includes soft-deleted rows and runs with the audited insert inside one Drift transaction, so concurrent triggers cannot double-accrue and a deliberate deletion is not recreated. A driver whose joining date is in the future (month or day) accrues nothing.

**Why:** The trigger previously had no observer, so `salary_earned` rows were never written; the earlier version also only accrued the current month at full salary. Historical catch-up and joining-month proration are now deterministic and idempotent.

**Known limitation:** only active drivers are accrued. There is no driver left-date column, so an inactive driver's missing months cannot be prorated or bounded and are deliberately not backfilled. A future schema change can add a left date.

## A35: vehicle-loan principal is not cash in (2026-11)

**Decision:** Option (a) — keep the current cash treatment. Vehicle-loan principal received is **not** a cash receipt. Only loan installments are cash out; principal is never an operating expense.

**Why:** Van purchase is not tracked, so a loan disbursement would have no matching outflow and would make cash look artificially higher. The limitation is documented in `docs/ACCOUNTING.md` §2.8/§2.10 and closed as a deliberate decision.
