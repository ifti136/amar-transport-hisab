# Decisions

## Per-van cash and outstanding labels (2026-11)

**Decision:** The two additional vehicle-card figures are named **Net cash (all time)** and **Trip outstanding (all time)**. They are computed by `computeVanMetrics()` in `lib/domain/accounting/van_metrics.dart` and documented in `docs/ACCOUNTING.md` §2.x.

**Why:** The values are attributed to one van only; they exclude global opening cash, driver salary/advances/loans and customer opening balances. Calling either a "balance" would falsely imply they reconcile with the dashboard's global `cashBalancePaisa` / `totalOutstandingPaisa`.

## Monthly salary accrual trigger (2026-11)

**Decision:** Monthly salary accrual runs from `_AppLockOverlayState` (app start + `AppLifecycleState.resumed`) through `salaryAccrualTriggerProvider`, and again before `PaySalarySheet` loads its totals. `SalaryAccrualService.ensureMonthlySalaryAccrued` performs the existence check and the audited insert inside one Drift transaction, so concurrent triggers cannot double-accrue.

**Why:** The trigger previously had no observer, so `salary_earned` rows were never written. Accrual is current-month only; historical months are deliberately not backfilled in this batch. Salary expense is still not included in P&L — that is a pre-existing accounting gap tracked separately.
