# Amar Transport Hisab — Agent Report

Baseline: commit `cfa4566`, `pubspec.yaml` `1.6.3+34`, Drift `schemaVersion 7`.
Method: static code reading plus the builds/tests recorded in `CHANGELOG.md`.
Earlier sections describe the state at commit `0c75c74`; check the current source
before editing because the repo has changed substantially since then.
Rules for agents: see `AGENTS.md` (version rule is section 4; every change bumps the version).

Status column values: `open`, `in progress`, `done (x.y.z)`.

---

## 1. Summary

1. Several accounting figures are wrong because the dashboard, DAOs, ledgers and `van_metrics` each define "billable trip", "outstanding", "cash" differently. `engine.dart` and `reconciliation.dart` exist but are unused.
2. The local schema has no unique/CHECK constraints, int IDs, no owner scoping and missing indexes. It cannot sync to Supabase as is.
3. The vehicle card wastes vertical space (expiry badges, then centred name, then type, then metrics).
4. Implemented: bring-your-own Supabase (backup first, then sync), 1.4.0–1.5.1.

Build order: accounting (1.1) → schema v3 (1.2) → vehicle card (1.3) → Supabase backup (1.4) → Supabase sync (1.5).

---

## 2. Issue register

Severity: **C** critical (wrong money), **S** serious, **M** minor.

### 2.1 Accounting (target phase 1.1)

| ID | Sev | Issue | Where | Fix | Acceptance test | Status |
|---|---|---|---|---|---|---|
| A1 | C | Cash balance = opening cash + only the selected month's flows; resets every month | dashboard provider, cash flow report | Cash = opening cash + all receipts − all payments, all time. Period views show opening/closing for the period | Month 1 net +10,000, month 2 no activity → month 2 balance still opening + 10,000 | done (1.1.0+13) |
| A2 | C | Salary advance deduction: balance `earned − paid − given + deducted` is wrong; pending stays equal to the deduction, so the driver can be paid twice | driver DAO / ledger | `advance_balance = given − deducted`; `salary_pending = earned − paid − deducted`; a deduction reduces pending and advance balance once | Earned 20,000, advance 5,000, deduct 5,000 → pending 15,000, advance 0 | done (1.1.0+13) |
| A3 | C | Trip advances are never counted as cash received on the dashboard/Cash Flow report, but van net cash does count them | dashboard, reports, van metrics | Define one receipts rule (section 3.2); advance counts as a receipt dated the trip date | Trip fare 10,000, advance 3,000, payment 2,000 → receipts 5,000 everywhere | done (1.1.0+13) |
| A4 | C | Customer outstanding ignores advances and counts cancelled/pending trips; trip screen uses fare − advance − paid, dashboard/CustomerDao/ledger use other formulas | dashboard, CustomerDao, customer ledger | Use `customerOutstanding` (3.3) everywhere | Same customer shows the same outstanding on dashboard, customer list, ledger, trip screen | done (1.1.0+13) |
| A5 | C | Customer and driver ledgers default to the current month and start from opening balance/0, ignoring earlier activity | `customer_ledger.dart`, `driver_ledger.dart`, providers | Opening balance of any range = opening + net of everything before `from` | Ledger for month 2 starts with month 1 closing | done (1.1.0+13) |
| A6 | C | Profit excludes driver salary and vehicle loan interest (also per van). Salary is a fixed monthly cost (owner decision): net profit subtracts it fully, never allocated to vans | dashboard, van metrics, P&L report | Profit per 3.6; show "operating profit" (before salary/interest) and "net profit" separately | Known fixture totals in test | done (1.1.1+14) |
| A7 | C | Editing a diesel expense via `ExpenseForm(expense:)` inserts a duplicate expense and a new fuel record | expense form | Edit updates the expense and its fuel record in one transaction (confirmed: a diesel row edited from the Expense list takes the `widget.fuel == null` branch and inserts a new expense + fuel record; the form also opens with empty litres/rate) | Edit twice → still 1 expense, 1 fuel record | done (1.1.2+15) |
| A8 | S | Soft deletes do not cascade (deleting a trip leaves payments/expenses; deleting a vehicle leaves everything) | all DAOs | Cascade per 3.8, or block with a message | Deleted trip's payments vanish from every total | done (1.1.2+15) |
| A9 | S | Salary accrual only for the current month, no catch-up for missed months, no proration for joining/leaving mid-month | salary accrual | Accrue every missed month since last accrual; prorate by days | Driver joined on the 16th → half salary for first month | done (1.1.1+14) |
| A10 | S | Driver `loan_repaid` not counted as cash in; dashboard driver balance excludes loans and `opening_balance` rows. See also A19 (loan sign) | dashboard, driver DAO | Single `driverBalance` (3.4) | Dashboard and driver detail agree | done (1.1.0+13) |
| A11 | S | Aggregate-then-clamp (`clamp(0)`, `max(0)`) hides customer credits/overpayments | dashboard, `VanMetrics` | Clamp per customer, never on the aggregate; show credits separately | Customer A owes 5,000, B overpaid 2,000 → outstanding 5,000, credit 2,000 | done (1.1.0+13) |
| A12 | S | Custom date ranges drop the last day (picker returns midnight) and records are stamped `now()` | date filters, forms | Normalise ranges to `[start 00:00, end+1 day 00:00)`; use half-open ranges everywhere | Record at 18:00 on end date is included | done (1.1.2+15) |
| A13 | S | Trip register totals include cancelled/pending; Vehicle P&L is current month only, ignores the date filter, active vehicles only | trip report, vehicle P&L | Honour filters; include sold/retired vehicles that had activity in range | Filter works; cancelled trips excluded from fare totals | done (1.1.1+14) |
| A14 | S | Cash Flow report mislabels "Driver & Loan Disbursements" (includes vehicle loan installments) and omits opening cash | cash flow report | Separate lines: driver payments, driver loans, vehicle loan installments; show opening cash | Labels match content | done (1.1.1+14) |
| A15 | M | Payments, salary, advances and loans cannot be backdated | forms | Add a date picker defaulting to today | Backdated record appears in the right period | done (1.1.2+15) |
| A16 | M | Installment validators use `double.tryParse` (breaks Bengali digits) | loan installment form | Use `parseMoneyInput` | "১০০০" accepted | done (1.1.2+15) |
| A17 | M | `_formatGrouped` fraction rounding edge case (45.96 L shows 45.0) | `formatters.dart` | Round before splitting integer/fraction | `format(45.96)` → `45.96` or `46.0` | done (1.1.2+15) |
| A18 | C | Customer ledger counts opening balance twice: it adds an `opening_balance` entry (amount = opening) and also starts `runningBalance` at opening, then adds every entry including that one | `CustomerDao.getCustomerLedger` | Start running balance at 0 (or at the prior-period balance, see A5) and let the opening entry be the only source | Opening 1,000, no activity → balance 1,000 not 2,000 | done (1.1.0+13) |
| A19 | C | Loan sign inverted in driver balance: `+ loan_given − loan_repaid` in `DriverTransactionDao.getDriverBalance` and `SalaryAccrualService.getDriverBalance`, but the ledger treats `loan_given` as `−`. Dashboard omits loans. `opening_balance` rows are in the ledger but not in DAO/dashboard balances. Four implementations of the same balance | `driver_loan_dao.dart`, `salary_accrual_service.dart`, `dashboard_provider.dart`, `driver_account_provider.dart` | One `driverBalance` function (3.4); delete the copies in `SalaryAccrualService` and DAOs. Driver loan = receivable from driver, never added to what company owes | Loan 10,000 given → balance −10,000 on every screen | done (1.1.0+13) |
| A20 | C | Root cause of A2 is `SalaryPayable.pendingPaisa = earned − paid`; it never subtracts earlier `advance_deducted`. Pay net 15,000 + deduct 5,000 on 20,000 earned → pending shows 5,000 again, form accepts another 5,000 payment | `domain/accounting/driver_salary.dart`, `pay_salary.dart` | `pending = earned − paid − deducted` | After the pay flow above, pending = 0 and the amount field rejects any payment | done (1.1.0+13) |
| A21 | S | Customer ledger lists the full fare per trip; advances never appear, so every ledger balance is overstated by the advances | `CustomerDao.getCustomerLedger` | Add an `advance` entry (negative) dated `trip_date` for each billable trip | Fare 10,000, advance 3,000 → ledger balance 7,000 | done (1.1.0+13) |
| A22 | S | Trip form has no checks: advance can exceed fare; fare can be edited below money already received; status can change to cancelled/pending after advance/payments exist. Money is orphaned, no refund model | `trip_form.dart`, `TripDao` | Validate advance ≤ fare and fare ≥ advance + payments; cancelling a trip that has money received forces a refund entry (3.2a) | Edit fare 10,000 → 1,000 with 3,000 received is rejected | done (1.2.0+18) |
| A23 | S | Cash Flow and Vehicle P&L reports ignore the date range and vehicle filter shown by `ReportViewer`; both read the dashboard's current-month data | `cash_flow_report.dart`, `vehicle_pnl_report.dart` | Compute from the selected range via the accounting module | Changing range changes numbers | done (1.1.1+14) |
| A24 | M | Vehicle loan: `annual_interest_rate_bps` is stored but never used; user types the principal/interest split by hand. No check that principal portion ≤ outstanding, so outstanding can go negative (DAO unclamped, dashboard clamps). Installment date capped at today | `add_installment.dart`, `VehicleLoanDao` | Suggest interest from rate and days (editable); validate principal ≤ outstanding; allow backdating | Principal portion above outstanding is rejected | done (1.1.2+15) |
| A25 | M | Overpayment accepted after a confirm dialog; the extra is negative trip outstanding, hidden from the trip list, lost in aggregate (A11) | `receive_payment.dart` | Record the excess as customer credit and show it | Pay 12,000 on a 10,000 trip → credit 2,000 visible on customer | done (1.1.2+15) |
| A26 | M | Opening balances: writes bypass the DAO (`.write()`, direct `insert`) so no `updated_at`, no audit for the driver insert; `getSingleOrNull` throws if two `opening_balance` rows exist; driver opening balance is dated `now()` so it vanishes from earlier-month ledgers; opening-balance screen lists customers with balance > 0 only, hiding credits | `opening_balances_dao.dart`, `opening_balances_screen.dart` | Use `*WithAudit`; date opening rows at a fixed "books start" date; show negatives | Edit twice → audit rows present, one row only | done (1.1.2+15) |
| A27 | M | Fuel consumption uses odometer (always 0) so km is 0 and result is null; cost uses `rate × litres`, not the stored expense amount | `FuelDao.getFuelConsumption` | After D1, use odometer/`distance_km`; use expense amount for cost | Two fills 500 km apart → km/L correct | done (1.2.0+18) |
| A28 | S | Fuel amounts disagree: editing the total does not update the rate; rate × litres differs from the diesel expense amount. Fuel Register total uses litres × rate, Expense Register uses the expense amount, so the two reports differ. The rate fallback in `_save` is dead code (rate is required) | `expense_form.dart`, `fuel_register_report.dart`, `FuelDao` | Store litres and total; derive rate; every report uses the expense amount | Total 1,000, litres 10 → rate 100 everywhere; both registers show the same diesel total | done (1.1.2+15) |
| A29 | S | Expiry days computed two ways: `difference(now).inDays` (vehicle card, vehicle detail, dashboard alerts) vs date-only (Expiry Alerts report). A document expiring tomorrow shows 0 days on the card, 1 in the report | `vehicle_dao.dart`, `dashboard_provider.dart`, `expiry_alert_service.dart` | One `daysUntil(expiry, today)` on dates only; expired when < 0 (valid through the expiry day) | Same document, same number on card, dashboard and report | done (1.1.1+14) |
| A30 | M | Dashboard expiry strip ignores the "expiry alerts" setting; Expiry report has hardcoded English (`Document`, `Expired`, `Active`, doc names); paying an insurance/fitness/tax expense never asks for the new expiry date | dashboard provider, `expiry_alert_service.dart`, expense form | Honour the setting everywhere; ARB keys; after saving such an expense offer to set the new expiry | Toggle off → no strip | done (1.1.2+15) |
| A31 | M | Exports: every cell is a formatted string, so Excel cannot sum or sort (worse with Bengali digits); totals row is positional text; PDF totals table has 1 header for N cells and an English footer (verify on device); single-report Excel likely leaves an empty `Sheet1` (verify); PDF has no period or generated date; duplicate class `ReportSheetData` in two files; `exportMultipleReports` unused; unused accounting import | `excel_export.dart`, `pdf_export.dart`, `report_export_helper.dart` | Numeric cells (paisa/100) with number format; ASCII digits in Excel; add period, vehicle filter, generated date; one shared sheet model; verify the font has Latin glyphs | Excel SUM over the amount column works | done (1.1.4+17) |
| A32 | M | Fuel Register (and other registers) look vehicles up in the active list only; sold/retired vehicles show `Vehicle #id` | `fuel_register_report.dart`, `activeVehiclesProvider` | Look up among all non-deleted vehicles | Sold van's fuel shows its reg no | done (1.1.2+15) |
| A33 | M | Expense date picker allows 2020–2100 (future dates accepted); editing a record dated before 2020 asserts in `showDatePicker` (`initialDate` < `firstDate`); same range pattern on other forms | `expense_form.dart` and other forms | `lastDate` = today; `firstDate` = min(2000, existing date) | Editing a 2019 record does not crash | done (1.1.2+15) |
| A34 | S | Global cash includes expenses of sold/retired vans, but the van list and van cash are active-only, so dashboard cash ≠ sum of van cash. "Cash balance" label is also used for van net cash, which excludes opening cash, salary and driver payments | `dashboard_provider.dart`, `van_metrics.dart` | Van list includes every van with activity in range; rename van figure to "van net cash"; show an "unallocated" line (salary, driver payments, opening cash) so van cash + unallocated = global cash | Sum of van net cash + unallocated = dashboard cash | done (1.1.1+14) |
| A35 | M | Decision needed: vehicle loan principal received is not cash in (only installments are cash out), so cash looks too low by the loan amount. Fine only if van purchase is not tracked | cash rules 3.5 | Owner chooses: (a) keep as is, document it; (b) add loan disbursement date and amount, count principal as receipt on that date | Option (a): keep current treatment and document it | done (1.1.1+14) |

### 2.1a Part 1B verification evidence (1.1.1+14)

- **A14 (Cash Flow report) — verified, no code change.** `cash_flow_report.dart` reads the selected range, computes `toExclusive = end + 1 day`, and renders an explicit **Opening cash** row. It has separate rows and ARB labels for Customer collections, Trip advances, Driver loan repayments, Operating expenses, **Driver salary paid**, **Driver advances given**, **Driver loans given** and **Vehicle loan installments**, followed by net cash and closing cash. Changing the date range reloads `_load(range, vehicleId)`, so the figures follow the filter.
- **A6/A23 — Vehicle P&L** is date-range and vehicle driven (`vehicle_pnl_report.dart` + `ledger_report_data.dart`); test `test/features/reports/vehicle_pnl_report_test.dart`.
- **A9 — salary catch-up/proration** is covered by `test/domain/accounting/salary_schedule_test.dart` and `test/core/services/salary_accrual_test.dart`.
- **A13 — Trip Register** billable-only totals and end-day inclusion are covered by `test/features/reports/trip_register_report_test.dart`.
- **A29 — expiry** is covered by `test/domain/accounting/expiry_test.dart`, `test/core/db/vehicle_expiry_test.dart`, `test/features/vehicles/vehicle_summary_card_test.dart` and the dashboard strip test.
- **A34 — van cash reconciliation** is covered by `test/features/dashboard/dashboard_provider_test.dart` (independent arithmetic and identity check).
- **A35** is documented in `docs/ACCOUNTING.md` §2.8/§2.10 and `docs/DECISIONS.md` as option (a).
- **Cloud setup and backups** are covered by `test/features/cloud/cloud_config_test.dart`, `cloud_controller_test.dart`, `cloud_probe_test.dart`, `cloud_setup_screen_test.dart`, `cloud_backups_screen_test.dart` and `remote_backup_service_test.dart` (360×640 at 1.3× in bn/en). A real Supabase project is still required for an end-to-end auth/Storage test.
- **Sync schema and transport** are covered by `test/core/sync/sync_remote_test.dart` (every entity has a table, RLS policy, grants and sync index in `supabase/schema.sql`) and `test/features/cloud/supabase_sync_remote_test.dart` (signed-out and invalid-limit guards). **Push** (1.5.0+27) is covered by `test/core/sync/sync_push_service_test.dart` (FK order, local-id→`sync_id` translation, settings filtering, audit mapping, concurrent-edit guard, pending count) and `test/core/sync/sync_scheduler_test.dart` (debounce, resume, offline, no-remote). 1.5.1+28 adds pull/FK translation/LWW/tombstone tests (`sync_pull_service_test.dart`) and first-connect/coordinator tests (`sync_coordinator_test.dart`); the first-connect warning runs before the scheduler is activated. A live project is still required to exercise PostgREST/RLS requests.
- **Receipts** (1.5.1+29) are covered by `test/core/sync/receipt_remote_test.dart` (owner/UUID/extension/traversal guards and signed-out upload/download), `receipt_sync_service_test.dart` (cap, missing/empty/oversized/outside-folder files, conditional race, soft delete, failure isolation), `receipt_display_service_test.dart` (managed local file, cache, typed errors), `sync_scheduler_test.dart` (after-run ordering and one follow-up), `sync_pull_service_test.dart` (stale local `photo_path` clearing), `receipt_photo_test.dart`, `expense_receipt_form_test.dart` (360×640 at 1.3×) and `receipt_providers_test.dart` (no client while signed out). A live Supabase project and Android device are still required to exercise private-bucket RLS and real image upload/download.

### 2.2 Data and integrity (target phase 1.2 unless noted)

| ID | Sev | Issue | Fix | Status |
|---|---|---|---|---|
| D1 | S | Odometer: `startOdo` and `fuel.odometer` are NOT NULL and always saved as 0; `endOdo` is used as distance, so km/L and cost/km are impossible | Make nullable; add `distance_km`; migrate old `end_odo` values into `distance_km`; add optional odometer field to forms | done (1.2.0+18) |
| D2 | S | Fuel rate vs total can disagree (litres × rate ≠ expense amount) | Store litres and total; derive rate; validate within 1 paisa/litre rounding | done (1.1.2+15; covered by A28) |
| D3 | S | Backups are plain JSON but README/About claim "encrypted" | Either encrypt (passphrase, AES-GCM) or change the wording now (AGENTS.md rule 8) | done (1.1.2+15) |
| D4 | S | Pre-restore safety snapshot is an empty `{}` | Write a real full backup before restore | done (1.1.2+15) |
| D5 | M | Audit log writes one row per field per change (large) | Keep for now; add retention/compaction setting later. Deferred in 1.6.0+31 because safe retention needs a remote tombstone/deletion design and likely a schema/sync change | open (deferred 1.6.0+31) |
| D6 | M | No tests and no docs folder in the repo | Add `test/` for accounting and migrations | `test/` (core, domain, features) and `docs/` exist; accounting unit tests present | done (1.1.2+15) |
| D7 | M | `photoPath` is a local device path (breaks on restore/sync) | Store storage object path after upload; keep local cache path separately | model added (1.2.4+22); upload in Part 5 |
| D8 | S | Backup JSON stores raw Drift rows, so schema v3–v5 additions make older backups unrestorable | Normalize legacy trip/fuel rows on restore; add a regression test | done (1.2.3+21) |

### 2.3 UI (target phase 1.3)

| ID | Sev | Issue | Status |
|---|---|---|---|
| U1 | S | Vehicle card wastes space — see section 5 | done (1.1.3+16) |

### 2.4 Supabase (target phases 1.4–1.5)

| ID | Item | Status |
|---|---|---|
| S1 | Bring-your-own project setup screen, secure storage, runtime client | done (1.4.0+23) |
| S2 | Auth + RLS + `supabase/schema.sql` setup wizard | auth + Storage RLS done (1.4.0+23); data-table RLS done (1.5.0+26) |
| S3 | Backup/restore to Storage | done (1.4.1+24) |
| S4 | Offline-first sync | done (1.5.1+30): schema/transport/push, pull/LWW/tombstones, first-connect gate, receipts, status and manual refresh |

### 2.5 Release (target phase M8, 1.6.0+31)

| ID | Sev | Issue | Fix | Acceptance test | Status |
|---|---|---|---|---|---|
| R1 | S | Release builds used debug signing, About/Settings showed hardcoded versions, and README/guides claimed encrypted/automatic backups and per-ABI APKs that do not exist | Configure a real release keystore with fail-closed Gradle signing; read version/build from `package_info_plus`; rewrite release, install, backup and project docs to match the app | `apksigner verify --print-certs` shows the release certificate (not `CN=Android Debug`); `aapt dump badging` shows `versionName='1.6.0'` / `versionCode='31'`; version widget tests pass in bn/en at 360×640 / 1.3× | done (1.6.0+31) |

---

## 3. Canonical accounting definitions (single source of truth)

Implement in `lib/domain/accounting/` (pure Dart). All amounts are paisa `int`. A row counts only if `deleted_at IS NULL`.

**3.1 Billable trip** — status `completed`. (`pending` is not billable yet; `cancelled` never.) Exception: a pending trip's advance and payments are real cash and still count as receipts (3.2) and as a liability to the customer (see 3.3).

**3.2 Receipts (cash in)** — for the period: trip advances (dated `trip_date`), plus `customer_payments`, plus driver `loan_repaid`, plus the opening cash (only in the all-time balance).

**3.2a Cancelled trips (owner decision)** — a cancelled trip's advance is cancelled too and the owner must give it back (same for any payment received on that trip). Cancelling a trip with money received opens a refund step: amount (default = advance + payments) and date, stored in `trips.refunded_paisa` and `trips.refund_date` (schema v3). Cash effect: the original advance/payments stay as receipts on their own dates; the refund is a payment on `refund_date`. A cancelled trip is never billable (3.1) and never part of customer outstanding (3.3). `refund_due = (advance + payments) − refunded` on cancelled trips shows on the dashboard until zero (done 1.2.1+19); a trip with a recorded refund cannot be un-cancelled.

**3.3 Customer outstanding** — per customer:
`opening_balance + Σ billable fares − Σ advances on those trips − Σ payments`, then `max(0, ·)` per customer for "outstanding"; negative values are reported as "credit". Advances/payments on non-billable trips go to credit, not outstanding. The trip screen's `fare − advance − paid` is the per-trip version of the same formula.

**3.4 Driver balances**
- `salary_pending = Σ salary_earned − Σ salary_paid − Σ advance_deducted`
- `advance_outstanding = Σ advance_given − Σ advance_deducted`
- `loan_outstanding = Σ loan_given − Σ loan_repaid`
- `opening_balance` rows are added to the account they belong to (document sign convention in code).

**3.5 Cash balance (all-time)** — `opening_cash + all receipts − all payments`, where payments are expenses, driver salary paid, advances given, loans given to drivers, and vehicle loan installments.

**3.6 Profit**
- Operating profit = billable fares − expenses (trip and vehicle).
- Net profit = operating profit − driver salary expense for the period − loan interest portion in the period.
- Driver salary is fixed per driver per month (owner decision): same whatever the profit, accrued monthly (3.4, A9), never allocated to vans. Per van show operating profit and the van's own loan interest; show salary once, as a company-level line, on the dashboard and P&L.

**3.7 Periods** — half-open `[from, to)`. Opening balance of a period = result of the same formula over everything before `from`.

**3.8 Cascade rules** — soft-deleting a trip soft-deletes its payments, its trip-linked expenses and their fuel records (ask the user first if any payment exists). Soft-deleting an expense soft-deletes its fuel record. Soft-deleting a vehicle/driver/customer with history is blocked and offers "mark inactive/sold" instead. Loan → installments cascade.

**3.9 Required code changes**
1. `lib/domain/accounting/` already exists (`engine.dart`, `models.dart`, `reconciliation.dart`, `van_metrics.dart`, `driver_salary.dart`; `accounting.dart` is only a barrel file and `van_metrics.dart` imports Drift types, which breaks the pure-Dart rule). Add the canonical functions there over plain data classes; remove the Drift import from `van_metrics.dart`.
2. Make DAOs only fetch rows; computing lives in the domain module. Today the driver balance is implemented four times (`DriverTransactionDao`, `SalaryAccrualService`, dashboard, ledger provider) and customer outstanding four times (dashboard, `CustomerDao`, ledger, trip screen); all collapse into one each.
3. Wire in or delete `engine.dart` and `reconciliation.dart` — no dead duplicates. `engine.computeCashFlow` has the same month-only bug as A1.
4. Dashboard, customer list/ledger, driver list/ledger, van metrics and every report call the same functions.
5. Golden fixture test: one dataset, expected numbers for each screen.

---

## 4. Schema audit

### 4.1 Current Drift v2 tables

`vehicles, drivers, customers, trips, customer_payments, expenses, fuel_records, driver_transactions, vehicle_loans, loan_installments, app_settings, audit_log` (12).

### 4.2 Findings

| # | Finding | Impact | Fix |
|---|---|---|---|
| F1 | Autoincrement int IDs | Collide across devices; cannot sync | uuid text IDs, client-generated |
| F2 | No `owner_id` | No multi-user/RLS | Add on the Supabase side only; local DB stays single-user |
| F3 | `updated_at` only defaulted at insert | Sync cursor/last-write-wins fails | Every DAO write sets `updated_at = now`; test it | done (1.2.1+19) |
| F4 | No unique constraint on `vehicles.reg_no` | Duplicate vehicles | Unique on lower(reg_no) where not deleted | done (1.2.1+19) |
| F5 | No CHECK constraints (amount > 0, enums) | Bad data | Add (see schema.sql). In SQLite use Drift `check()` | done (1.2.1+19, schema v4) |
| F6 | Enums are free text (`status`, `type`, `category`) | Typos, undocumented `opening_balance` type | Enum-like CHECK; document all values | done (1.2.1+19): vehicle/driver status, driver transaction types; expense categories stay owner-extensible |
| F7 | `startOdo` / `fuel.odometer` NOT NULL, always 0 | Meaningless data | Nullable; add `distance_km` to trips |
| F8 | `litres` is `real`, 1 decimal "in UI" but not enforced | Rounding drift | `numeric(10,2)` remote; local store litres × 100 as int (`litres_centi`) | done (1.2.2+20, schema v5) |
| F9 | `photoPath` is a local path | Breaks on restore/sync | Storage object path | column added (1.2.4+22); set on upload |
| F10 | `app_settings` mixes device and business settings | Device settings would sync | Only `opening_cash_paisa`, business name, currency sync; locale/theme/app lock/credentials stay local |
| F11 | `audit_log` stores one row per field | Very large | Keep; retention later; append-only remote |
| F12 | Soft delete without cascade | Orphans, wrong totals | Rules in 3.8 |
| F13 | Indexes created only in `onCreate`, only for vehicles/trips/expenses | Upgraded installs have no indexes; slow ledgers | Create in both `onCreate` and `onUpgrade`; add missing ones |
| F14 | Missing indexes: `customer_payments(trip_id)`, `driver_transactions(driver_id,type,date)`, `loan_installments(loan_id)`, `fuel_records(vehicle_id,date)`, `vehicle_loans(vehicle_id)` | Slow | Added in schema.sql; mirror in Drift |
| F15 | v1→v2 upgrade does redundant `alterTable` on `trips` and `customer_payments` | Slow/fragile migration | Clean in v3 migration |
| F16 | Money columns are Dart `int` (64-bit) | Fine locally; Postgres `integer` would overflow at ~21 M BDT | `bigint` remote |
| F17 | `customer_payments.trip_id` NOT NULL but `customer_id` nullable | Payment cannot be recorded without a trip; custom-name trips have no customer | Keep NOT NULL trip_id; require customer_id when trip has one (derive on write) |
| F18 | `PRAGMA foreign_keys = ON` only in `beforeOpen` | OK, but no ON DELETE rules | Keep soft deletes; no cascades in DB |

### 4.3 Drift schema before sync (v3–v7)

> **Actual v3–v7 (1.2.0+18 → 1.5.0+26):** v3 added nullable odometers, `distance_km`, `refunded_paisa`/`refund_date`, trip/fuel checks and indexes. v4 rebuilt every financial table with value/enum CHECKs, added the case-insensitive partial unique index on active `vehicles.reg_no`, and every DAO write now advances `updated_at`. v5 stores fuel as integer `litres_centi`, and v6 adds `photo_object_path`. v7 adds cross-device identity without changing local integer PKs/FKs: `sync_id` UUIDs, `dirty`, `synced_at`, `audit_log.row_sync_id`, `app_settings.updated_at` and `sync_meta`.

1. **IDs:** local integer PKs/FKs stay. Every business row and audit row gets a unique `sync_id` UUID; the remote `id` is that UUID. The sync layer maps local integer FKs to the referenced row's `sync_id` before pushing, and back when pulling.
2. **Types:** keep DateTime as Drift `dateTime` (unix seconds locally); the sync layer converts to ISO-8601 UTC (`timestamptz`). Money stays `int`.
3. **Columns:** v3 added `trips.refunded_paisa`/`refund_date` and `trips.distance_km`; `start_odo`, `end_odo` and `fuel_records.odometer` are nullable. v6 added `expenses.photo_object_path`. v7 added sync columns listed below.
4. **Columns to keep identical in name** (snake_case in SQL, camelCase in Drift): see mapping table below.
5. **Constraints:** Drift `check()` mirrors local validation; the case-insensitive partial unique index on active `vehicles.reg_no` is in SQLite and Postgres.
6. **Sync identity (v7, 1.5.0+25):** business/audit `sync_id`, `dirty`, `synced_at`; `audit_log.row_sync_id`; `app_settings.updated_at`/`dirty`/`synced_at`; `sync_meta`. Dirty triggers queue edits, and mark-clean/pull-apply must change `synced_at`.
7. **Indexes:** create all in `onCreate` and `onUpgrade`.
8. **Server schema (1.5.0+26):** `supabase/schema.sql` creates the matching tables, owner-only RLS, sync indexes and Storage buckets. Remote `owner_id` defaults to `auth.uid()`.
9. **Push engine (1.5.0+27):** `SyncPushService` sends dirty rows in `SyncEntity.pushOrder` and translates local integer FKs to the parent's `sync_id`. Mark-clean is guarded by `updated_at` (audit rows by `sync_id`), and only `business_name`/`opening_cash_paisa` settings sync. `SyncScheduler` debounces Drift updates and runs on app resume. 1.5.1+28 activates it only after the first-connect choice: local-only pushes, empty local pulls, and two populated sides require the warning before cloud replaces local.

### 4.4 Table/column mapping (Drift → Postgres)

| Table | Columns (Drift camelCase → SQL snake_case) |
|---|---|
| vehicles | id (`sync_id` remote id), regNo→reg_no, type, insuranceExpiry→insurance_expiry, fitnessExpiry→fitness_expiry, taxExpiry→tax_expiry, status, created/updated/deleted, sync_id/dirty/synced_at (local only) |
| drivers | id (`sync_id` remote id), name, phone, monthlySalaryPaisa→monthly_salary_paisa, status, joinedDate→joined_date, created/updated/deleted |
| customers | id (`sync_id` remote id), name, phone, openingBalancePaisa→opening_balance_paisa, created/updated/deleted |
| trips | id (`sync_id` remote id), vehicleId→vehicle sync_id, driverId→driver sync_id, customerId→customer sync_id, customCustomerName, tripDate, agreedFarePaisa, advancePaisa, refundedPaisa, refundDate, startOdo, endOdo, distanceKm, status, created/updated/deleted |
| customer_payments | id (`sync_id` remote id), tripId→trip sync_id, customerId→customer sync_id, amountPaisa, paymentDate, note, created/updated/deleted |
| expenses | id (`sync_id` remote id), vehicleId→vehicle sync_id, tripId→trip sync_id, category, amountPaisa, expenseDate, note, photoObjectPath→photo_object_path (local photoPath is not synced), created/updated/deleted |
| fuel_records | id (`sync_id` remote id), vehicleId→vehicle sync_id, expenseId→expense sync_id, litresCenti→litres_centi, ratePerLitrePaisa, odometer, fuelDate, created/updated/deleted |
| driver_transactions | id (`sync_id` remote id), driverId→driver sync_id, type, amountPaisa, transactionDate, note, created/updated/deleted |
| vehicle_loans | id (`sync_id` remote id), vehicleId→vehicle sync_id, principalPaisa, annualInterestRateBps, startDate, created/updated/deleted |
| loan_installments | id (`sync_id` remote id), loanId→loan sync_id, installmentDate, totalPaidPaisa, principalPortionPaisa, interestPortionPaisa, note, created/updated/deleted |
| app_settings | key, value, updatedAt→updated_at; only business keys sync; remote key is `(owner_id, key)` |
| audit_log | id (`sync_id` remote id), tableName→target_table, rowId (local only), rowSyncId→row_sync_id, fieldName, oldValue, newValue, action, timestamp→occurred_at, userNote, updated_at |

Remote-only: `owner_id uuid default auth.uid()` on every table; `deleted_at` tombstones; `updated_at` is the LWW/cursor timestamp.

Postgres file: `supabase/schema.sql` (idempotent; run in the user's own Supabase SQL editor).

---

## 5. Vehicle card redesign (U1)

File: `lib/features/vehicles/widgets/vehicle_summary_card.dart`, shared by `vehicles_screen.dart` and `_DashboardVanCard` in `dashboard_screen.dart`.

**Problem:** expiry badges sit in a top row, then the registration number centred, then the type centred, then a 2-column metric grid with wide spacing. Roughly half the card height is spacing and badges.

**Target layout (top to bottom):**

```
┌──────────────────────────────────────────────┐
│ [🚐]  DHAKA METRO-GHA 11-2345        ›        │  row 1: icon, name, chevron
│       Covered Van                             │         type under the name
│ ─────────────────────────────────────────────│
│ Trips   Profit    Net cash   Outstanding      │  row 2: 4 metrics in one row
│ 12      ৳45,000   ৳1.2 L     ৳30,000          │         (label above value)
│ ─────────────────────────────────────────────│
│ Ins 12d   Fit 45d   Tax Exp                  │  row 3: 3 equal mini-chips
└──────────────────────────────────────────────┘
```

**Spec:**
1. Row 1: leading icon 24 px; `Expanded` Column left-aligned: reg no (`titleMedium`, bold, 1 line, ellipsis), type (`bodySmall`, `onSurfaceVariant`, 1 line, ellipsis). Optional trailing `chevron_right` (18 px). No centred text.
2. Row 2: the 4 existing metrics (`tripsThisMonthLabel`, `profitThisMonthLabel`, `netCashAllTimeLabel`, `tripOutstandingAllTimeLabel`) in a single `Row` of 4 `Expanded` cells: label `labelSmall` (1 line, ellipsis) above value `titleSmall` (`FittedBox(fit: scaleDown)`, keeps `valueColor`). If the width is under 340 dp or the text scale is above 1.3, fall back to a 2×2 grid with 4 dp row gap.
3. Row 3 (expiry): one non-wrapping `Row` of up to 3 equal `Expanded` chips: short label + days, e.g. `Ins 12d`, `Fit 45d`, `Tax Exp` (use existing `expiryInsuranceShort/FitnessShort/TaxShort`, `expiryDaysLeft`, `expiryExpired`; shorten days text for the chip: `12d` / `12 দিন` — add new ARB keys). Colours unchanged: ≤7 days danger, ≤30 warning, else success. Hide chips whose date is null; hide the whole row if all are null (no empty gap). Chip height ≤ 22 dp, text `labelSmall`, `FittedBox` inside.
4. Spacing: card padding 16 → 12; card bottom margin 12 → 8; gaps 8/16 → 4/8; `Divider(height: 1)` or none (8 dp gap is enough — choose the version that looks cleaner).
5. Whole card remains tappable (`InkWell`), keep the `onTap` signature. Keep the public constructor `VehicleSummaryCard({regNo, type, icon, metrics, expiry, onTap})` so both call sites compile; only adjust call sites if the type changes.
6. Target height: about 104–112 dp at text scale 1.0 (down from roughly 190–220).
7. No overflow at 360×640, text scale 1.0 and 1.5, English and Bangla, 3 chips and 0 chips, long reg no.

**Acceptance:** widget tests for the 4 cases (3 chips, 0 chips, long name, scale 1.5) with no overflow exceptions; golden image for 360 dp width; the dashboard shows at least 4 cards without scrolling on a 360×800 screen.

**Also:** the same shape (name left-aligned, expiry compact at the bottom) applies to any other place that shows `VehicleExpiryBadges` above the name — search for it and align.

---

## 6. Supabase bring-your-own plan

**Principles:** the owner of the app hosts nothing. Each user creates their own Supabase project and enters its Project URL and publishable key. Never ask for or store a secret / `service_role` key.

1. **Setup screen** (Settings → Cloud): fields Project URL and publishable key; "Copy setup SQL" button (content = `supabase/schema.sql`, bundled as an asset); instructions; "Test connection". Validate the URL format `https://<ref>.supabase.co`.
2. **Storage of credentials:** `flutter_secure_storage`. Create `SupabaseClient(url, key)` at runtime (do not use the global `Supabase.initialize` with compile-time constants). Re-create it when credentials change.
3. **Auth:** email + password via Supabase Auth in the user's project; RLS policies in `schema.sql` enforce `auth.uid() = owner_id`. Handle email confirmation setting on the user's project (explain in the wizard).
4. **Phase 1.4 — Backup:** export a full JSON (validated, versioned) → upload to bucket `backups` at `<uid>/backup-<ISO>.json`; list, download, restore (with real pre-restore snapshot, D4). Be honest about encryption (D3).
5. **Phase 1.5 — Sync:** schema v7 (1.5.0+25) adds local `sync_id` UUIDs, `dirty`, `synced_at`, `row_sync_id` and `sync_meta`. `sync_id` is the remote `id`; local integer PKs/FKs stay. `supabase/schema.sql` (1.5.0+26) creates the 12 synced tables with `owner_id`, tombstones, indexes and owner-only RLS. `SyncRemote`/`SupabaseSyncRemote` are the transport boundary. 1.5.0+27 adds `SyncPushService`: dirty rows go in FK order, local FKs are translated to `sync_id`, and mark-clean is guarded by `updated_at`. 1.5.1+28 adds `SyncPullService` (parent-before-child, per-entity inclusive `updated_at` cursors, LWW, tombstones, local FK resolution), the first-connect decision (empty/empty ready, local-only push, cloud-only replace, both populated warn), `SyncCoordinator`, and an app-shell warning gate. Confirmed cloud replacement fetches everything first, then deletes local business/audit rows and inserts the cloud copy in one transaction; device-local settings stay. The scheduler now pulls before pushing and is activated only after first connect. 1.5.1+29 adds receipt upload/backfill to the private `receipts` bucket, conditional `photo_object_path` write-back, on-demand download/cache and cross-device `photo_path` preservation; the status banner and manual refresh are 1.5.1+30.
6. **Free tier warnings:** a free Supabase project pauses after about 7 days of low activity (can be restored from the dashboard); show a helpful message on connection failure. Legacy `anon`/`service_role` keys are being replaced by publishable/secret keys — prefer the publishable key, accept legacy anon key too.
7. **Tests:** fake client for push/pull ordering, conflict resolution, tombstones, and RLS isolation (manual test: two users cannot read each other's rows).

---

## 7. Roadmap with versions

Version rule: `AGENTS.md` section 4. Major 1 = "Correct books, then cloud".

| Version | Phase / change | Issues |
|---|---|---|
| **1.0.0+9** | Agent pack added (this report, AGENTS.md, schema.sql), no code change | — |
| 1.0.1+10 | Report extended with full accounting audit (A18–A27), no code change | A18–A27 |
| 1.0.2+11 | Expense, export, fuel register, expiry audit (A28–A33); cancelled-trip refund and fixed-salary rules, no code change | A28–A33 |
| 1.0.3+12 | Added A34–A35 (van vs global cash, loan principal), no code change | A34–A35 |
| **1.1.0** | Phase 1.1 start: `lib/domain/accounting/` module + golden fixture tests, nothing wired yet | A-all (foundation) |
| 1.1.1 | Wire cash balance (A1) and receipts (A3); cash flow report range (A23) | A1, A3, A23 |
| 1.1.2 | Customer outstanding (A4, A11), ledger opening balance and advances (A5, A18, A21), overpayment credit (A25) | A4, A5, A11, A18, A21, A25 |
| 1.1.3 | Driver balances and salary pending (A2, A10, A19, A20) + driver ledger, opening balances (A26) | A2, A5, A10, A19, A20, A26 |
| 1.1.4 | Profit (A6), P&L filter/vehicles (A13), cash flow labels (A14), trip register totals | A6, A13, A14 |
| 1.1.5 | Diesel edit duplicate (A7); fuel amount consistency (A28); trip form validation (A22) | A7, A22, A28 |
| 1.1.6 | Cascade deletes (A8) | A8 |
| 1.1.7 | Salary accrual catch-up/proration (A9) | A9 |
| 1.1.10 | Van list and unallocated cash line (A34); loan principal decision (A35) | A34, A35 |
| 1.1.9 | Expiry days single function and setting (A29, A30); registers use all vehicles (A32); date picker ranges (A33) | A29, A30, A32, A33 |
| 1.1.8 | Date range half-open + backdating (A12, A15), validators and formatter (A16, A17), vehicle loan rules (A24) | A12, A15, A16, A17, A24 |
| **1.2.0** | Schema v3: nullable odometers, `distance_km`, refund columns, checks/indexes, v1→v3 and v2→v3 migration tests; distance map on boards; fuel consumption from odometer gaps (A22, A27, D1). Local IDs stay int; text UUIDs (F1) move to a later schema version before sync | D1, A22, A27, F7, F13, F14 |
| 1.2.1 | Schema v4 CHECKs/enums (F5, F6); unique active reg no (F4); `updated_at` on every DAO write (F3); dashboard refund-due banner (3.2a) | F3, F4, F5, F6 |
| 1.2.2 | Integer centi-litres schema v5 (F8); fuel validation uses the same 2-decimal parser | F8 |
| 1.2.3 | Backup compatibility: upgrade legacy trip/fuel rows during restore (D8) | D8 |
| 1.2.4 | `photoObjectPath` column separate from the local cache path (D7 model); audit retention stays as-is (D5) | D5, D7 |
| 1.1.4 | Export rewrite: numeric Excel cells, PDF totals fix, period/generated header (A31) | A31 |
| **1.3.0** | Phase 1.3 start: new vehicle card (section 5) | U1 |
| 1.3.1 | Align other places that show expiry badges; Bangla/scale tests | U1 |
| **1.4.0** | Supabase setup screen, Keystore-backed credentials/session, runtime client, email auth, schema.wizard, Storage RLS; data-table RLS follows with sync | S1, S2 |
| 1.4.1 | Backup upload/list/restore, real pre-restore snapshot, honest encryption wording | S3, D3, D4 — done |
| **1.5.0+25** | Sync identity: schema v7 (`sync_id`, `dirty`, `synced_at`, `row_sync_id`, `sync_meta`) + backup normalization | S4 |
| 1.5.0+26 | Supabase data tables, `owner_id`, RLS, indexes; `SyncRemote` abstraction + adapter | S4 |
| 1.5.0+27 | Push dirty rows in FK order, audit/FK translation, scheduler, pending count — done; scheduler activation waits for +28 | S4 |
| 1.5.1+28 | Pull cursor, LWW, tombstones, first-connect warning/replacement — done | S4 |
| 1.5.1+29 | Receipt upload/download and `photo_object_path` — done | S4 |
| 1.5.1+30 | Sync status action, manual table-only sync, last-synced persistence, refresh gate, pull-to-refresh, l10n and 360×640 tests — done | S4 |
| **1.6.0+31** | M8 release readiness: release signing, dynamic version in About/Settings, release/install/backup docs, signed universal APK — done | R1 |
| 1.6.1+32 | Trip edits move payments/expenses/fuel; startup repair; refund ledger and odometer fixes (audit A1, A2) — done | A1, A2 |
| 1.6.2+33 | Deterministic salary accrual IDs, server-time sync cursor + Supabase schema, all-time salary/loan caps (audit A3–A6, B5) — done | A3, A4, A5, A6, B5 |
| 1.6.3+34 | Exact edit values, audited soft deletes for payments/driver entries/installments, restore upload flow, atomic expense/fuel writes (audit B1–B4, B6) — done | B1, B2, B3, B4, B6 |
| **2.0.0** | No 2.0.0 planned for now (owner, 2026-12-06); the 1.x line continues | — |

Releasing: tag `v1.1.0`, `v1.2.0`, … when a phase is complete (AGENTS.md section 4, rule 6); tag every published release too.

---

## 8. Not verified / assumptions

- The original audit (sections 1–6) was static reading at commit `0c75c74`; the 1.1–1.6 phases have since been implemented and tested. Re-check each file before editing because the repo has changed substantially.
- A35 (loan principal as cash in) is decided: option (a), keep the current treatment and document that van purchase is not tracked.
- Cancelled-trip advance (3.2a) and fixed, unallocated salary (3.6) were decided by the owner on 2026-11-14.
- Exact file names for provider/DAO code were taken from the repo layout; search by symbol, not by path, if a path is missing.
