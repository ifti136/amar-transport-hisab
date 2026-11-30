# Decisions

## Sync push and first-connect ordering (2026-11-30, 1.5.0+27)

**Decision:** `SyncPushService` pushes dirty rows in a fixed parent-before-child order and marks a row clean only after the remote upsert succeeds. A mark-clean update also requires the row's `updated_at` to be unchanged (audit rows use `sync_id`, because audit rows are immutable), so an edit made while a push is in flight stays dirty. Only `business_name` and `opening_cash_paisa` are pushed from `app_settings`.

`SyncScheduler` (debounced Drift updates plus app resume) is built and tested in 1.5.0+27, but the app shell does not watch it yet. Activation moves to 1.5.1+28, after the first-connect choice between an empty cloud, a populated cloud, and local-only books.

**Why:** A push on sign-in or app start would upload all migrated local rows before the first-connect decision could run. If the cloud already held another device's books, the remote would become a mix of both before the owner saw the warning, and the later "cloud replaces local" step would leave the pushed local rows behind. Keeping the engine ready but inactive preserves the owner's rule that the cloud replaces local only after an explicit choice.

## Sync identity and remote schema (2026-11-30, 1.5.0+25/+26)

**Decision:** Local integer primary keys and foreign keys stay unchanged. Each business row and audit row gets a client-generated `sync_id` UUID; the remote primary key is that UUID. Remote tables carry `owner_id uuid default auth.uid()` and owner-only RLS. `updated_at` is the last-write-wins and pull-cursor timestamp; `deleted_at` is a tombstone. `app_settings` uses a composite `(owner_id, key)` identity because its local primary key is the setting key, not a UUID. Audit rows push `row_sync_id` and `occurred_at`; the local integer `row_id` is device-specific and never leaves the device. The `SyncRemote` interface takes rows in remote column names; `SupabaseSyncRemote` adds the signed-in owner id and converts `DateTime` values to UTC ISO-8601.

**Why:** Keeping local integer IDs avoids a risky rewrite of every DAO, FK and test. UUID `sync_id` gives cross-device identity and survives restore. Owner-only RLS plus explicit `owner_id` on upsert prevents a stale or malicious row from writing into another owner's books. The composite settings key matches the existing local table and lets business settings sync without inventing a synthetic UUID per key.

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
