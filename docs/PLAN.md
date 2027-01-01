# PLAN.md: Implementation Plan (Milestones M0–M8 + Post-MVP M9)

**Source:** `05-implementation-plan.md` + `docs/PRD.md` + `docs/DESIGN.md` + `docs/I18N_SPEC.md` + `docs/ACCOUNTING.md` + **Debater Review**  
**Time Budget Assumption:** ~225 hours total (student, part-time). ~20% (45h) reserved for M7–M8 + buffer.

> **Current status (2027-01-01):** the 1.x line is at `1.6.3+34`. M0–M8 are
> implemented, including local JSON backup/restore, optional bring-your-own
> Supabase cloud backup/sync, reports and a signed universal release APK.
> Audit fixes A1–A6 and B1–B6 from the January 2027 review are applied.
> Audit-log retention (D5) is deferred.

---

## Milestone Overview (Revised per Debater Review)

| Milestone | Focus | Est. Hours | Depends On | Notes |
|-----------|-------|------------|------------|-------|
| **M0** | Core Scaffold: App entry, router, Drift DB (schema), Money, Formatters, i18n (bn/en), basic theme (light only), audit/soft delete infra | **30** | — | Dark theme deferred to M8 (scope-cut #4) |
| **M0b** | Theme & Polish: Full light+dark theme (DESIGN.md tokens), font scaling, Bengali conjuncts, accessibility basics | **10** | M0 | Parallelizable with M1. Dark theme = scope-cut #4 |
| **M1** | Vehicles + Drivers + **Opening Balances Setup** + Salary Accrual Service | **20** | M0 | Opening balances screen. SalaryAccrualService with month-rollover, idempotency, mid-month join |
| **M2** | Customers + Trips + Customer Payments | **25** | M0, M1 | Well-scoped |
| **M3** | Expenses + Fuel + Photo Storage | **22** | M0, M1 | Photo infra (path_provider, compression, cleanup) |
| **M4** | Driver Accounts + Vehicle Loans | **22** | M0, M1 | Well-scoped |
| **M5a** | **Accounting Engine Core** (pure Dart): All formulas, 17 unit tests, worked examples, 10 reconciliation invariants | **25** | M0–M4 | **No UI.** Pure domain layer. Input: DAO results → Output: typed objects |
| **M5b** | Dashboard + Reconciliation Integration: 9 figures + 3 van cards, profit vs cash visual distinction, real-time updates | **18** | M5a | UI layer only. Consumes M5a engine |
| **M6a** | Report Viewer + Core 3 Reports + Excel Export: Trip Register, Customer Ledger, Vehicle P&L + reusable table + Excel | **20** | M5b | Report viewer = reusable foundation |
| **M6b** | Remaining 6 Reports + PDF Export: Driver Ledger, Expense Register, Fuel Register, Cash Flow, Loan Schedule, Expiry Alerts + PDF (Noto Sans Bengali) | **18** | M6a | PDF separable; scope-cut #5 |
| **M7** | **Local Backup/Restore Only** (Must): Versioned JSON, validation, preview, 2-step confirm, pre-restore snapshot, roundtrip test | **15** | M0, M6a | Cloud backup, app lock, notifications → **M9 (post-MVP)** |
| **M8** | Polish, Accessibility, Onboarding, Release APK + Docs | **25** | M7 | Onboarding, TalkBack, font scale 1.3, performance test, signed APK, manual QA 13 scenarios |
| **M9** | **Post-MVP (Could):** Cloud backup, App lock, Notifications, Dark theme (if cut), PDF (if cut), Photos (if cut), Driver loans (if cut) | **TBD** | M8 | Only if time permits |

**Total:** ~225 hours (vs 200 original) — more realistic for student part-time.

---

## M0: Core Scaffold (30h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/main.dart` | App entry, providers, MaterialApp.router |
| `lib/app.dart` | Router config (go_router), theme (light only), localizations |
| `lib/core/theme/app_theme.dart` | **Light theme only** ThemeData (per DESIGN.md tokens) |
| `lib/core/theme/colors.dart` | Colour constants (primary, success, danger, etc.) |
| `lib/core/localization/locale_provider.dart` | Riverpod locale notifier (done) |
| `lib/core/localization/context_ext.dart` | `context.l10n` extension (done) |
| `lib/core/money.dart` | Money class (done) |
| `lib/core/formatters.dart` | All formatting functions (done) |
| `lib/core/db/database.dart` | Drift database class, **tables only** (no DAOs yet) |
| `lib/core/db/tables/*.dart` | 12 table definitions (vehicles, drivers, customers, trips, customer_payments, expenses, fuel_records, driver_transactions, vehicle_loans, loan_installments, audit_log, app_settings) |
| `lib/core/db/migrations.dart` | Migration v1: initial schema (all tables, indexes, FKs) |
| `lib/core/audit/audit_log.dart` | AuditLog table + AuditService (logInsert, logUpdate, logDelete, logSoftDelete) |
| `lib/core/audit/soft_delete.dart` | SoftDeleteMixin (where deletedAt.isNull(), softDelete, restore) |
| `lib/core/db/daos/base_dao.dart` | Base DAO with audit logging + soft delete |
| `lib/l10n/app_bn.arb` | Bengali ARB (done) |
| `lib/l10n/app_en.arb` | English ARB (done) |
| `l10n.yaml` | gen-l10n config (done) |
| `pubspec.yaml` | Dependencies, fonts, assets (done) |
| `test/core/money_test.dart` | Money tests (done) |
| `test/core/formatters_test.dart` | Formatter tests (done) |
| `test/core/db/schema_test.dart` | DB migration + table creation tests |

### Database Schema (Drift Tables) — All 12 Tables

```dart
// lib/core/db/tables/vehicles.dart
class Vehicles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get regNo => text().withLength(min: 1, max: 20)();
  TextColumn get type => text().withDefault(const Constant('Covered Van'))();
  DateTimeColumn get insuranceExpiry => dateTime().nullable()();
  DateTimeColumn get fitnessExpiry => dateTime().nullable()();
  DateTimeColumn get taxExpiry => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))(); // active, sold, retired
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/drivers.dart
class Drivers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get phone => text().nullable()();
  IntColumn get monthlySalaryPaisa => integer()();
  TextColumn get status => text().withDefault(const Constant('active'))(); // active, inactive
  DateTimeColumn get joinedDate => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/customers.dart
class Customers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get phone => text().nullable()();
  IntColumn get openingBalancePaisa => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/trips.dart
class Trips extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get driverId => integer().references(Drivers, #id)();
  IntColumn get customerId => integer().references(Customers, #id)();
  DateTimeColumn get tripDate => dateTime()();
  IntColumn get agreedFarePaisa => integer()();
  IntColumn get advancePaisa => integer().withDefault(const Constant(0))();
  IntColumn get startOdo => integer()();
  IntColumn get endOdo => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('completed'))(); // completed, cancelled
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/customer_payments.dart
class CustomerPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get tripId => integer().references(Trips, #id)();
  IntColumn get customerId => integer().references(Customers, #id)();
  IntColumn get amountPaisa => integer()();
  DateTimeColumn get paymentDate => dateTime()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/expenses.dart
class Expenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get tripId => integer().nullable().references(Trips, #id)();
  TextColumn get category => text()(); // diesel, toll, repair, maintenance, insurance, fitness, tax_token, other
  IntColumn get amountPaisa => integer()();
  DateTimeColumn get expenseDate => dateTime()();
  TextColumn get note => text().nullable()();
  TextColumn get photoPath => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/fuel_records.dart
class FuelRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get expenseId => integer().references(Expenses, #id)(); // links to diesel expense
  RealColumn get litres => real()(); // 1 decimal precision
  IntColumn get ratePerLitrePaisa => integer()();
  IntColumn get odometer => integer()();
  DateTimeColumn get fuelDate => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/driver_transactions.dart
class DriverTransactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get driverId => integer().references(Drivers, #id)();
  TextColumn get type => text()(); // salary_earned, salary_paid, advance_given, advance_deducted, loan_given, loan_repaid
  IntColumn get amountPaisa => integer()();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/vehicle_loans.dart
class VehicleLoans extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id)();
  IntColumn get principalPaisa => integer()();
  IntColumn get annualInterestRateBps => integer()(); // basis points: 1200 = 12%
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/loan_installments.dart
class LoanInstallments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get loanId => integer().references(VehicleLoans, #id)();
  DateTimeColumn get installmentDate => dateTime()();
  IntColumn get totalPaidPaisa => integer()();
  IntColumn get principalPortionPaisa => integer()();
  IntColumn get interestPortionPaisa => integer()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// lib/core/db/tables/audit_log.dart
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get tableName => text()();
  IntColumn get rowId => integer()();
  TextColumn get fieldName => text()();
  TextColumn get oldValue => text().nullable()();
  TextColumn get newValue => text().nullable()();
  TextColumn get action => text()(); // insert, update, delete, soft_delete
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateTime)();
  TextColumn get userNote => text().nullable()();
}

// lib/core/db/tables/app_settings.dart
class AppSettings extends Table {
  TextColumn get key => text()(); // locale, opening_cash_paisa, theme_mode, app_lock_enabled, etc.
  TextColumn get value => text()();
}
```

### Indexes (All Tables)
```dart
// Vehicles
@Index(name: 'idx_vehicles_status', columns: {#status})
@Index(name: 'idx_vehicles_insurance_expiry', columns: {#insuranceExpiry})

// Trips
@Index(name: 'idx_trips_vehicle_date', columns: {#vehicleId, #tripDate})
@Index(name: 'idx_trips_customer_date', columns: {#customerId, #tripDate})
@Index(name: 'idx_trips_driver_date', columns: {#driverId, #tripDate})
@Index(name: 'idx_trips_status_date', columns: {#status, #tripDate})

// CustomerPayments
@Index(name: 'idx_customer_payments_customer_date', columns: {#customerId, #paymentDate})
@Index(name: 'idx_customer_payments_trip', columns: {#tripId})

// Expenses
@Index(name: 'idx_expenses_vehicle_date', columns: {#vehicleId, #expenseDate})
@Index(name: 'idx_expenses_trip', columns: {#tripId})
@Index(name: 'idx_expenses_category_date', columns: {#category, #expenseDate})

// FuelRecords
@Index(name: 'idx_fuel_records_vehicle_date', columns: {#vehicleId, #fuelDate})

// DriverTransactions
@Index(name: 'idx_driver_transactions_driver_date', columns: {#driverId, #transactionDate})
@Index(name: 'idx_driver_transactions_type_date', columns: {#type, #transactionDate})

// LoanInstallments
@Index(name: 'idx_loan_installments_loan_date', columns: {#loanId, #installmentDate})

// AuditLog
@Index(name: 'idx_audit_log_table_row_time', columns: {#tableName, #rowId, #timestamp})
```

### Audit Log Infrastructure
- `AuditService` with `logInsert`, `logUpdate`, `logDelete`, `logSoftDelete`
- `BaseDao` mixin: wraps insert/update/delete/softDelete → calls AuditService
- All financial DAOs extend `BaseDao`

### Soft Delete
- All financial tables have `deletedAt` column
- Base query: `where((t) => t.deletedAt.isNull())`
- `SoftDeleteMixin` provides `softDelete(id)`, `restore(id)`

### Acceptance Checks (M0)
- [ ] `flutter analyze` clean
- [ ] `flutter test` green (money, formatters, DB schema)
- [ ] `dart run scripts/check_i18n.dart` exits 0
- [ ] App launches in Bengali (default), toggles to English instantly
- [ ] Light theme renders correctly (dark theme NOT required yet)
- [ ] Money calculations use integer paisa only
- [ ] Drift migration v1 runs, DB opens, all 12 tables created with indexes/FKs
- [ ] Audit log writes on insert/update/delete/softDelete
- [ ] Soft delete hides rows, audit log shows delete action

---

## M0b: Theme & Polish (10h) — Parallelizable with M1

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/core/theme/app_theme.dart` | Add **dark theme** (full DESIGN.md tokens) |
| `lib/core/theme/theme_provider.dart` | Riverpod provider for ThemeMode (light/dark/system) |
| `lib/core/accessibility/` | TalkBack labels, contrast verification, reduced motion |
| `test/core/theme_test.dart` | Theme switching, contrast ratios |

### Acceptance Checks (M0b)
- [ ] Dark theme: every screen, dialog, bottom sheet, snackbar, chip, button renders correctly
- [ ] Theme toggle (light/dark/system) in Settings works instantly, persists
- [ ] Font scale 1.3: no clipped text, no overflow, touch targets ≥48dp
- [ ] Bengali conjuncts (ক্ষ, স্ত, দ্ধ) render correctly in both themes
- [ ] Contrast ratios ≥4.5:1 (AA) in both themes

---

## M1: Vehicles + Drivers + Opening Balances + Salary Accrual (20h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/vehicles/vehicles_screen.dart` | List + FAB add |
| `lib/features/vehicles/vehicle_form.dart` | Add/Edit form (reg no, type, 3 expiry dates) |
| `lib/features/vehicles/vehicle_detail.dart` | Detail + expiry badges + loans nav |
| `lib/features/vehicles/vehicle_provider.dart` | Riverpod providers (list, watch, CRUD) |
| `lib/features/vehicles/vehicle_dao.dart` | DAO extensions (expiry queries, last odometer) |
| `lib/features/drivers/drivers_screen.dart` | List + FAB add |
| `lib/features/drivers/driver_form.dart` | Add/Edit form (name, phone, monthly salary, joined date, status) |
| `lib/features/drivers/driver_detail.dart` | Detail + ledger nav |
| `lib/features/drivers/driver_provider.dart` | Riverpod providers |
| `lib/features/drivers/driver_dao.dart` | DAO extensions |
| `lib/features/settings/opening_balances_screen.dart` | **Opening balances: cash, customers, drivers** |
| `lib/features/settings/opening_balances_provider.dart` | Provider for opening balances |
| `lib/core/services/salary_accrual_service.dart` | **SalaryAccrualService**: month-rollover detection, idempotency, mid-month join handling |
| `test/features/vehicles/vehicles_test.dart` | CRUD, expiry badge logic |
| `test/features/drivers/drivers_test.dart` | CRUD, salary accrual trigger |
| `test/features/settings/opening_balances_test.dart` | Opening balances persistence |
| `test/core/services/salary_accrual_test.dart` | SalaryAccrualService unit tests |

### Key Logic

#### Expiry Badges
```dart
// Computed in provider:
int daysUntil(DateTime expiry) => expiry.difference(DateTime.now()).inDays;
// Green: >30, Amber: 7-30, Red: ≤7/expired
```

#### SalaryAccrualService
```dart
class SalaryAccrualService {
  // Called on app start, and when date changes (via listener)
  Future<void> ensureMonthlySalaryAccrued() async {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    
    // Get all active drivers
    final drivers = await driverDao.getActiveDrivers();
    
    for (final driver in drivers) {
      // Check if salary_earned exists for current month
      final exists = await driverTransactionDao.hasSalaryEarnedForMonth(
        driver.id, currentMonth);
      
      if (!exists && driver.joinedDate.isBefore(currentMonth.add(const Duration(days: 1)))) {
        // Driver joined before or during current month → accrue full month
        await driverTransactionDao.insertWithAudit(DriverTransactionsCompanion.insert(
          driverId: driver.id,
          type: const Value('salary_earned'),
          amountPaisa: Value(driver.monthlySalaryPaisa),
          transactionDate: Value(currentMonth),
          note: Value('Monthly salary accrual for ${formatMonth(currentMonth)}'),
        ));
      }
    }
  }
}
```
- **Idempotency:** Check `hasSalaryEarnedForMonth` before insert
- **Mid-month join:** If `joinedDate` is in current month, still accrue full month (configurable later)
- **Trigger:** App start + `DateTime.now()` listener (or `WidgetsBindingObserver` for date change)

#### Opening Balances Screen
- Cash: `app_settings` key `opening_cash_paisa`
- Customers: `customers.opening_balance_paisa` (editable per customer)
- Drivers: `driver_transactions` type `opening_balance` (or separate table) — simpler: add `opening_balance_paisa` to `drivers` table

### Acceptance Checks (M1)
- [ ] Vehicle list shows cards with reg no, expiry badges (coloured)
- [ ] Add/Edit vehicle: validates required fields, expiry date pickers
- [ ] Driver list shows name, salary, status
- [ ] Add/Edit driver: salary numeric, joined date
- [ ] **SalaryAccrualService** creates `salary_earned` transaction on 1st of month (idempotent)
- [ ] **Opening balances screen** edits cash, customer, driver opening balances
- [ ] Soft delete works, audit log entries created
- [ ] Bengali/English toggle works on all screens
- [ ] Light theme renders correctly (dark theme from M0b if done)

---

## M2: Customers + Trips + Customer Payments (25h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/customers/customers_screen.dart` | List + FAB add + outstanding badge |
| `lib/features/customers/customer_form.dart` | Add/Edit (name, phone, opening balance) |
| `lib/features/customers/customer_ledger.dart` | Ledger: trips, payments, running outstanding |
| `lib/features/customers/customer_provider.dart` | Providers |
| `lib/features/customers/customer_dao.dart` | DAO extensions |
| `lib/features/trips/trips_screen.dart` | List (filter: date, vehicle, customer, status) |
| `lib/features/trips/trip_form.dart` | Add/Edit trip (customer, vehicle, driver, date, fare, advance, odo) |
| `lib/features/trips/trip_detail.dart` | Detail: payments, expenses, profit |
| `lib/features/trips/receive_payment.dart` | Bottom sheet: receive payment against trip |
| `lib/features/trips/trip_provider.dart` | Providers + outstanding computation |
| `lib/features/trips/trip_dao.dart` | DAO extensions |
| `test/features/trips/trips_test.dart` | Trip CRUD, outstanding, odometer validation |
| `test/features/customers/customers_test.dart` | Customer CRUD, ledger, opening balance |

### Key Logic
- **Outstanding Fare:** Computed property: `fare - SUM(payments)`
- **Trip Form Validation:**
  - Fare > 0
  - Advance ≤ Fare (warning, not blocking)
  - End odo ≥ Start odo ≥ Vehicle last odo (from `vehicleDao.getLastOdometer`)
- **Receive Payment Flow:** Customer → shows trips with outstanding > 0 → enter amount → creates `customer_payment`
- **Quick-Add in Pickers:** "New Customer" in trip form opens mini-form, returns new customer

### Acceptance Checks (M2)
- [ ] Add trip in <30 seconds (measured)
- [ ] Outstanding fare computed correctly (fare - advance - later payments)
- [ ] Customer ledger shows opening balance + trips + payments + running outstanding
- [ ] Odometer validation prevents decreasing values
- [ ] Trip edit allowed (soft delete + audit)
- [ ] Bengali digits accepted in fare/advance fields
- [ ] All validation messages in Bengali

---

## M3: Expenses + Fuel + Photo Storage (22h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/money/expenses_screen.dart` | Segmented: Expenses \| Fuel |
| `lib/features/money/expense_form.dart` | Add/Edit expense (category chips, vehicle, trip optional, photo) |
| `lib/features/money/fuel_form.dart` | Add/Edit fuel (litres, rate, total auto, odometer) |
| `lib/features/money/expense_detail.dart` | Detail + audit |
| `lib/features/money/fuel_detail.dart` | Detail + linked expense + consumption |
| `lib/features/money/money_provider.dart` | Providers + consumption computation |
| `lib/features/money/expense_dao.dart` | DAO extensions |
| `lib/core/services/photo_service.dart` | **PhotoService**: pick, compress (1920px, 80% JPEG), save to app documents, cleanup on soft delete |
| `test/features/money/expenses_test.dart` | Expense CRUD, category, trip linking |
| `test/features/money/fuel_test.dart` | Fuel CRUD, consumption, cost/km |
| `test/core/services/photo_service_test.dart` | Photo pick, compress, save, cleanup |

### Key Logic
- **Category Chips:** Single select, Diesel highlighted
- **Fuel → Expense Link:** Saving fuel creates/updates `expense` (category=diesel, amount=total) and `fuel_record` (linked via `expense_id`)
- **Consumption:** `total_km / total_litres` per vehicle per period (odometer diff between consecutive fuel records)
- **Cost/km:** `total_fuel_cost / total_km`
- **Receipt Photo:** `image_picker` → `PhotoService.compressAndSave()` → store path in `expense.photo_path`
- **Photo Cleanup:** On expense soft delete → delete photo file

### Acceptance Checks (M3)
- [ ] Add expense: category chips work, vehicle required, trip optional
- [ ] Add fuel: creates BOTH fuel record AND diesel expense (single ledger)
- [ ] Fuel consumption (km/L) and cost/km compute correctly
- [ ] Expense list filters: date range, vehicle, category
- [ ] Receipt photo: camera/gallery, preview, stored, compressed
- [ ] No duplicate diesel entries (fuel + manual expense)
- [ ] Photo cleanup on soft delete

---

## M4: Driver Accounts + Vehicle Loans (22h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/drivers/driver_ledger.dart` | Ledger: salary earned, paid, advances, loans, running balance |
| `lib/features/drivers/pay_salary.dart` | Bottom sheet: pay salary (shows earned, advance balance, auto-deduct) |
| `lib/features/drivers/give_advance.dart` | Bottom sheet: give advance |
| `lib/features/drivers/driver_loan.dart` | Bottom sheet: driver loan given/repaid |
| `lib/features/vehicles/vehicle_loans_screen.dart` | List loans + add installment |
| `lib/features/vehicles/add_loan.dart` | Add loan (principal, interest rate, start date) |
| `lib/features/vehicles/add_installment.dart` | Add installment (date, total, principal, interest) |
| `lib/features/drivers/driver_account_provider.dart` | Providers + balance computation |
| `lib/features/vehicles/loan_provider.dart` | Providers |
| `test/features/drivers/driver_accounts_test.dart` | Salary, advance, loan, balance |
| `test/features/vehicles/vehicle_loans_test.dart` | Loan CRUD, installment, outstanding |

### Key Logic
- **Salary Accrual:** Already handled by `SalaryAccrualService` (M1)
- **Pay Salary:** Creates `salary_paid` + `advance_deducted` (if advance outstanding > 0)
- **Advance Deduction:** Configurable (default: deduct full advance from next salary)
- **Vehicle Loan:** Manual — user enters principal + interest split per installment
- **Loan Outstanding:** `principal - SUM(principal_portions)`
- **Interest Expense:** `SUM(interest_portions)` in period → P&L finance cost

### Acceptance Checks (M4)
- [ ] Driver ledger shows all transaction types with running balance
- [ ] Pay salary: auto-deducts advance, creates correct transactions
- [ ] Give advance: creates `advance_given`, increases driver receivable
- [ ] Vehicle loan: add loan, add installments with principal/interest split
- [ ] Loan outstanding reduces correctly, interest appears in P&L
- [ ] Principal repayment never in operating expenses

---

## M5a: Accounting Engine Core (25h) — **Pure Dart, No UI**

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/domain/accounting/van_pnl.dart` | `computeVanMonthlyPnL(vehicleId, year, month)` |
| `lib/domain/accounting/cash_flow.dart` | `computeCashFlow(year, month)` |
| `lib/domain/accounting/customer_ledger.dart` | `computeCustomerLedger(customerId, dateRange)` |
| `lib/domain/accounting/driver_ledger.dart` | `computeDriverLedger(driverId, dateRange)` |
| `lib/domain/accounting/trip_register.dart` | `computeTripRegister(dateRange, vehicleId?)` |
| `lib/domain/accounting/expense_register.dart` | `computeExpenseRegister(dateRange, vehicleId?, category?)` |
| `lib/domain/accounting/fuel_register.dart` | `computeFuelRegister(dateRange, vehicleId?)` |
| `lib/domain/accounting/loan_schedule.dart` | `computeLoanSchedule(vehicleId)` |
| `lib/domain/accounting/expiry_alerts.dart` | `computeExpiryAlerts()` |
| `lib/domain/accounting/reconciliation.dart` | All 10 invariants as testable functions |
| `lib/domain/accounting/models.dart` | Result types: `VanMonthlyPnL`, `CashFlow`, `CustomerLedger`, etc. |
| `test/domain/accounting/*.dart` | **All 17 test files from ACCOUNTING.md** |

### Key Logic
- **Pure Functions:** Zero Flutter dependencies. Input: Lists of DAO result objects. Output: Typed result objects.
- **Date Handling:** Business dates as `YYYY-MM-DD` strings. Month boundaries use business date.
- **Timezone:** Asia/Dhaka (fixed offset +6) for all date operations.
- **Rounding:** Paisa is integer — no rounding. Division (consumption) uses double only for final display.

### Acceptance Checks (M5a)
- [ ] All 17 accounting unit tests pass (worked examples from ACCOUNTING.md)
- [ ] All 10 reconciliation invariants pass as testable functions
- [ ] Engine functions are pure (no side effects, no Flutter imports)
- [ ] Input/output types are well-defined and documented

---

## M5b: Dashboard + Reconciliation Integration (18h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/dashboard/dashboard_screen.dart` | 9 figures + 3 van cards + quick actions FAB |
| `lib/features/dashboard/dashboard_provider.dart` | Providers wiring accounting engine |
| `lib/features/dashboard/van_summary_card.dart` | Van card widget (profit vs cash visually distinct) |
| `lib/features/dashboard/figure_card.dart` | Figure card widget (green for profit, blue for cash) |
| `test/features/dashboard/dashboard_test.dart` | Dashboard data matches accounting engine |

### Key Logic
- **Dashboard Figures (9):**
  1. Total Revenue (৳)
  2. Total Expense (৳)
  3. **Profit** (Green card) — `SUM(van_monthly_profit)`
  4. Cash Received (৳)
  5. Cash Paid (৳)
  6. **Cash Balance** (Blue card) — `opening_cash + received - paid`
  7. Total Outstanding (৳)
  8. Loan Outstanding (৳)
  9. Driver Balance (৳)
- **Van Summary Cards (3):** Reg no, trips count, profit, cash, outstanding, expiry badge
- **Quick Actions FAB Menu:** Add Trip, Add Expense, Add Fuel, Receive Payment
- **Reconciliation:** Run 10 invariants on debug start, log any failures

### Acceptance Checks (M5b)
- [ ] Dashboard shows 9 figures + 3 van cards, profit card visually distinct from cash
- [ ] Van P&L matches worked example (Profit = -2,500, Cash = -4,500)
- [ ] Dashboard updates in real-time when data changes (Riverpod)
- [ ] Bengali/English, Light/Dark all work on dashboard
- [ ] Reconciliation invariants run on debug start, log to console

---

## M6a: Report Viewer + Core 3 Reports + Excel Export (20h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/reports/reports_screen.dart` | List of 9 reports |
| `lib/features/reports/report_viewer.dart` | **Generic report table**: date range, vehicle filter, sticky header, horizontal scroll, totals row |
| `lib/features/reports/trip_register_report.dart` | Trip Register columns/totals |
| `lib/features/reports/customer_ledger_report.dart` | Customer Ledger |
| `lib/features/reports/vehicle_pnl_report.dart` | Vehicle P&L |
| `lib/features/reports/excel_export.dart` | Excel export (one sheet per report, numeric cells, localized headers, BDT format) |
| `test/features/reports/report_viewer_test.dart` | Table rendering, filters, totals |
| `test/features/reports/excel_export_test.dart` | Excel generation, numeric cells, headers |

### Key Logic
- **Report Viewer:** Reusable `ReportTable` widget with:
  - Date range picker (default: current month)
  - Vehicle filter (All/One)
  - Sticky header row
  - Horizontal scroll for wide tables
  - Totals row (bold, sticky bottom)
  - Export buttons (Excel/PDF)
- **Excel:** `excel` package — numeric cells as numbers, headers localized, BDT number format

### Acceptance Checks (M6a)
- [ ] Report viewer renders with filters, sticky header, horizontal scroll, totals
- [ ] Trip Register, Customer Ledger, Vehicle P&L show correct data
- [ ] Excel export: opens in LibreOffice/Excel, numbers are numeric, headers in current language
- [ ] Report data matches accounting engine (same numbers as dashboard)

---

## M6b: Remaining 6 Reports + PDF Export (18h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/reports/driver_ledger_report.dart` | Driver Ledger |
| `lib/features/reports/expense_register_report.dart` | Expense Register |
| `lib/features/reports/fuel_register_report.dart` | Fuel Register |
| `lib/features/reports/cash_flow_report.dart` | Cash Flow |
| `lib/features/reports/loan_schedule_report.dart` | Loan Schedule |
| `lib/features/reports/expiry_alerts_report.dart` | Expiry Alerts |
| `lib/features/reports/pdf_export.dart` | PDF export (embeds Noto Sans Bengali, Bengali digits, conjuncts) |
| `test/features/reports/pdf_export_test.dart` | PDF generation, Bengali rendering |

### Key Logic
- **PDF:** `pdf` + `printing` — embed Noto Sans Bengali (Regular, Bold) as base64, Bengali digits, lakh/crore grouping, conjuncts render
- **Scope-Cut #5:** If behind schedule, drop PDF export, keep Excel only

### Acceptance Checks (M6b)
- [ ] All 9 reports render with correct columns, totals, filters
- [ ] PDF export: Bengali conjuncts (ক্ষ, স্ত, দ্ধ) render, Bengali digits, lakh/crore grouping
- [ ] Report data matches accounting engine

---

## M7: Local Backup/Restore Only (15h) — **Must Only**

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/backup/backup_screen.dart` | Backup/Restore UI |
| `lib/features/backup/backup_service.dart` | Export DB + photos to versioned JSON (v1) |
| `lib/features/backup/restore_service.dart` | Validate, preview, pre-restore snapshot, restore |
| `test/features/backup/backup_test.dart` | Backup/restore roundtrip |

### Key Logic
- **Backup Format:** JSON v1 with all table rows + photo file references
- **Restore:** Validate version → preview counts → 2-step confirmation → pre-restore snapshot → apply → restart
- **Cloud backup, App lock, Notifications → M9 (post-MVP)**

### Acceptance Checks (M7)
- [ ] Backup creates a plain JSON file in the app documents `backups/` folder and opens the system share sheet; receipt photo binaries are not embedded
- [ ] Restore: preview shows counts, 2-step confirmation dialog, pre-restore snapshot created
- [ ] Restore roundtrip: backup → uninstall → reinstall → restore → all data intact
- [ ] Works offline (no internet required)

---

## M8: Polish, Accessibility, Onboarding, Release (25h)

### Files to Create/Change

| File | Purpose |
|------|---------|
| `lib/features/onboarding/onboarding_screen.dart` | First launch: language, permissions, opening balances intro |
| `lib/core/accessibility/` | TalkBack labels (Bengali), contrast, reduced motion |
| `docs/RELEASE_NOTES.md` | Version 1.0 changes |
| `docs/INSTALL_GUIDE.md` | APK install, backup/restore guide (Bengali + English) |
| `docs/BACKUP_GUIDE.md` | Backup/restore step-by-step |
| `scripts/build_release.sh` | Build signed release APK |
| `android/app/src/main/AndroidManifest.xml` | Permissions, app name, icon |
| `android/key.properties` | Signing config (gitignored) |
| `test/golden/` | Golden tests for key screens (bn/en, light/dark) |

### Tasks
1. **Accessibility Audit:** TalkBack labels in Bengali, 48dp+ targets, contrast AA, reduced motion
2. **Font Scale Test:** 1.3x on all screens — no clipping
3. **Performance Test:** 50k trips, 200k expenses — list <500ms, reports <2s
4. **Pre-launch Audit (07):** Run checklist, fix findings
5. **Build Release APK:** Signed, <50MB, minSdk 24
6. **Manual QA (13 scenarios from PRD):** All pass
7. **Documentation:** Install guide, backup/restore guide, user guide (Bengali)

### Acceptance Checks (M8)
- [ ] `flutter analyze` clean, `flutter test` green
- [ ] Release APK builds, installs on Android 7.0+
- [ ] All 13 manual QA scenarios pass
- [ ] Accessibility: TalkBack works, contrast OK, font scale 1.3 OK
- [ ] Backup/restore guide tested by non-technical user
- [ ] Signed APK ready for distribution

---

## M9: Post-MVP (Could Features) — Only If Time Permits

| Feature | Est. Hours | Notes |
|---------|------------|-------|
| Cloud backup/sync (bring-your-own Supabase, plain unencrypted JSON, manual only) | 10 | Off by default; no automatic backup |
| App Lock (PIN/biometric, background timeout) | 8 | Off by default |
| Local Notifications (30/7/0 day expiry) | 6 | Off by default |
| Dark Theme (if cut from M0b) | 10 | Full DESIGN.md tokens |
| PDF Export (if cut from M6b) | 8 | Noto Sans Bengali embedded |
| Receipt Photos (if cut from M3) | 4 | Keep expense without photo |
| Driver Loan Tracking (if cut from M4) | 4 | Keep salary/advance only |

---

## Parallelizable Work

| Can Run in Parallel | Reason |
|---------------------|--------|
| M0b (Theme) + M1 (Vehicles/Drivers) | Independent after M0 |
| M2 (Customers) + M2 (Trips) | Trips depend on Customers, but UI can be built in parallel |
| M3 (Expenses) + M3 (Fuel) | Fuel depends on Expense category, but forms independent |
| M6a (3 reports) + M6a (Excel) | Reports independent once viewer ready |
| M6b (6 reports) | Each report independent |
| M7 (Backup) + M8 (Polish prep) | Can start polish docs while backup tested |

---

## Scope-Cut Priority (if behind schedule)

1. **M9 Cloud backup** — optional, off by default
2. **M9 App lock** — optional, off by default
3. **M9 Local notifications** — optional, off by default
4. **M0b Dark theme** — keep light only if critical
5. **M6b PDF export** — keep Excel only
6. **M3 Receipt photos** — keep expense without photo
7. **M4 Driver loan tracking** — keep salary/advance only
8. **NEVER CUT:** Accounting correctness, Audit/Soft delete, Local backup/restore, Bengali

---

## Open Questions for User (Before M1)

| Question | Default Assumption |
|----------|-------------------|
| Salary accrual: prorated for mid-month join or full month? | Full month from join date |
| Advance deduction: full advance from next salary or configurable %? | Full advance (configurable later) |
| Odometer unit: km only? | Yes, km only |
| Photo storage: compress? | Yes, max 1920px, 80% JPEG |
| Backup includes photos by default? | Yes, zipped with JSON |

---

## Next Steps

1. **Approve this revised plan** → Begin M0 implementation
2. **Resolve open questions** (above) before M1
3. **Commit after each milestone** (per 08-git-commits.md)
4. **Run `flutter analyze`, `flutter test`, `dart run scripts/check_i18n.dart`** after every change