# PRD: Amar Transport Hisab (আমার ট্রান্সপোর্ট হিসাব)

## 1. Problem and Opportunity

A small van owner in Bangladesh currently manages 3 covered vans using paper notebooks. This leads to:
- Unclear who owes what (customer outstanding fares, driver advances/salary)
- No true per-van profit and loss — can't tell which van makes money
- Profit confused with cash balance (unpaid trips inflate "profit" but cash is negative)
- Loan repayments mixed with expenses, no principal/interest split
- No backup — lost phone = lost business records
- Manual Excel/PDF export for accountant/tax is error-prone

**Opportunity**: An offline-first Android app that gives the owner a single source of truth for trips, customers, drivers, fuel, expenses, loans, and accurate per-van P&L with clear profit vs cash separation.

---

## 2. Target User

**Primary**: One owner-operator of 3 covered vans in Bangladesh
- Uses one personal Android phone
- Not an accountant — needs simple, large-button data entry
- Works outdoors, often one-handed
- Bengali primary language, English as toggle

**Secondary (NOT users in this version)**: Drivers, helpers, customers — they never open the app.

---

## 3. Jobs-to-be-Done (Top 5)

| # | Job | Frequency |
|---|-----|-----------|
| 1 | Record a completed trip with customer, agreed fare, advance received, vehicle, driver, odometer, date | Daily (multiple) |
| 2 | Receive later payment from a customer against an existing trip | Daily |
| 3 | Add an expense (fuel, toll, repair, etc.) with optional receipt photo | Daily |
| 4 | Pay driver salary / give advance / record driver loan repayment | Weekly/Monthly |
| 5 | View monthly P&L per van (profit vs cash) and export for records | Monthly |

---

## 4. Feature Scope (MoSCoW)

Based on the 14-section requirements document, mapped to features:

### MUST (MVP — accounting correctness, backup/restore, Bengali)
| Req Section | Feature |
|-------------|---------|
| 1 | Vehicles CRUD (3 default, not hard limit), expiry dates (insurance/fitness/tax) |
| 2 | Drivers CRUD, salary rate, status |
| 3 | Customers CRUD, contact, opening balance editable |
| 4 | Trips: create (fare, advance, vehicle, driver, odometer, date), complete, list, edit (soft delete) |
| 5 | Customer payments: advance at trip, additional later, outstanding computed |
| 6 | Expenses: categories (Diesel, Toll, Repair, Maintenance, Insurance, Fitness, Tax Token, Other), receipt photo, linked to vehicle, optional trip |
| 7 | Fuel: purchase entry (litres, rate, total, vehicle, odometer) → creates ONE expense row (category Diesel), consumption & cost/km |
| 8 | Driver accounts: monthly salary accrual (expense), salary paid, advances, driver loans — advances deducted from salary without double-count |
| 9 | Vehicle loans: manual add loan (principal, interest rate, start date), record installment (principal + interest split), outstanding computed |
| 10 | Accounting engine: per-van monthly P&L (accrual), cash flow, profit ≠ cash, reconciliation |
| 11 | Reports (9): Trip register, Customer ledger, Driver ledger, Expense register, Fuel register, Vehicle P&L, Cash flow, Loan schedule, Expiry alerts |
| 12 | Local backup/restore: versioned file, validation, pre-restore snapshot, Excel/PDF export (Bengali font embedded) |
| 13 | Settings: language toggle (bn/en), theme (light/dark/system), app lock (PIN/biometric — Could, optional), expiry notifications (Could, optional), cloud backup (Could, optional), opening balances editable |
| 14 | Audit log + soft delete for all financial rows |

### SHOULD
- (none — all optional features moved to COULD)

### COULD
- App lock (PIN/biometric) — optional, off by default, user can enable in Settings
- Local notifications for expiry (30/7/0 days) — optional, off by default
- Cloud backup (optional Supabase project, plain unencrypted JSON, off by default) — user triggers manually; there is no automatic backup
- Dark theme — full implementation with all elements properly themed, toggle in Settings (on/off/system)
- Multi-device sync
- Customer/ driver SMS reminders

### WON'T (this version)
- iOS / web
- Multi-user / roles
- GST/VAT computation
- Bengali calendar (Gregorian only)
- Automatic bank loan amortization

---

## 5. User Stories with Acceptance Criteria (Must Features)

### 5.1 Vehicles
**Story**: As owner, I add/edit vehicles with registration, type, and expiry dates so I see expiry badges.
- **AC**: Vehicle list shows 3 cards; each shows reg no, insurance/fitness/tax expiry with colour badge (green >30d, amber 7-30d, red ≤7d/expired). Tap → edit. Soft delete hides from active list, shows in audit.

### 5.2 Drivers
**Story**: As owner, I add drivers with name, phone, monthly salary, so salary accrues automatically.
- **AC**: Driver list shows name, salary, status. Monthly salary expense auto-created on 1st of each month for active drivers (editable if driver joined mid-month).

### 5.3 Customers
**Story**: As owner, I add customers with name, phone, opening balance (editable, default 0).
- **AC**: Customer list shows name, total outstanding (computed). Opening balance editable anytime; adds to outstanding.

### 5.4 Trips
**Story**: As owner, I record a completed trip in <30 seconds: customer, vehicle, driver, date, agreed fare, advance received, start/end odometer.
- **AC**: 
  - Trip saved with status "Completed"
  - Revenue = agreed fare (accrual, recognised on completion date)
  - Outstanding = agreed fare - advance
  - Odometer validated non-decreasing per vehicle
  - Edit allowed (soft delete + audit log)

### 5.5 Customer Payments
**Story**: As owner, I receive later payment against a trip.
- **AC**: 
  - Select customer → shows trips with outstanding > 0
  - Enter amount → creates `customer_payment` row
  - Outstanding recomputed: agreed fare - SUM(payments)
  - Example: Fare 10,000 + advance 3,000 + later 2,000 → outstanding 5,000

### 5.6 Expenses
**Story**: As owner, I add an expense (category, amount, vehicle, date, optional trip, optional photo).
- **AC**: 
  - Category picker (Diesel, Toll, Repair, Maintenance, Insurance, Fitness, Tax Token, Other)
  - If category = Diesel and linked to trip → also creates fuel record
  - Photo optional, stored as file path
  - One ledger row per real event — never duplicated

### 5.7 Fuel
**Story**: As owner, I record a fuel purchase (litres, rate, total, vehicle, odometer, date).
- **AC**: 
  - Creates ONE expense row (category Diesel, amount = total)
  - Creates fuel record (litres, rate, odometer)
  - Consumption (km/litre) and cost/km computed per vehicle
  - Odometer non-decreasing validated

### 5.8 Driver Accounts
**Story**: As owner, I manage driver salary, advances, loans.
- **AC**:
  - Salary EARNED: monthly expense row (accrual) on 1st for each active driver
  - Salary PAID: `driver_transaction` type=salary_paid, reduces cash, reduces driver payable
  - Advance: `driver_transaction` type=advance, increases driver receivable (NOT an expense)
  - Driver loan: `driver_transaction` type=loan_given / loan_repaid
  - Driver balance = salary earned - salary paid - advances outstanding + loan given - loan repaid
  - Advance deduction: when salary paid, advance auto-deducted (configurable), no double-count

### 5.9 Vehicle Loans (Manual)
**Story**: As owner, I add a loan (principal, interest rate, start date) and record installments with principal/interest split.
- **AC**:
  - Loan created with principal, annual interest rate, start date
  - Installment entry: date, total paid, principal portion, interest portion (user enters both)
  - Outstanding principal = principal - SUM(principal portions)
  - Interest expense = SUM(interest portions) in period
  - Principal repayment NEVER an operating expense; interest IS finance cost

### 5.10 Accounting Engine
**Story**: As owner, I see per-van monthly P&L (profit vs cash) that never double-counts.
- **AC** (worked example in Section 6):
  - Revenue = SUM(agreed fare of COMPLETED trips in month)
  - Operating expenses = SUM(expenses in month, excl. loan principal, incl. interest, depreciation=0)
  - Profit = Revenue - Operating expenses
  - Cash received = SUM(customer payments received in month) + opening cash
  - Cash paid = SUM(expenses paid + loan principal paid + driver salary paid + advances given) in month
  - Cash balance = opening cash + cash received - cash paid
  - Profit ≠ Cash (e.g., high profit, negative cash if trips unpaid + loan principal paid)

### 5.11 Reports (9 Required)
| Report | Inputs | Key Columns | Totals |
|--------|--------|-------------|--------|
| Trip Register | Date range, vehicle | Date, Customer, Vehicle, Fare, Advance, Outstanding | Total fare, total advance, total outstanding |
| Customer Ledger | Date range, customer | Date, Trip, Fare, Payments, Outstanding | Opening bal, total fare, total paid, closing outstanding |
| Driver Ledger | Date range, driver | Date, Type (salary/advance/loan), Amount, Balance | Total earned, total paid, total advance, closing balance |
| Expense Register | Date range, vehicle, category | Date, Category, Vehicle, Trip?, Amount | Total by category, grand total |
| Fuel Register | Date range, vehicle | Date, Vehicle, Litres, Rate, Total, Odometer, km/l | Total litres, total cost, avg km/l |
| Vehicle P&L | Month, vehicle | Revenue, Expenses (by cat), Interest, Depreciation, Profit | Net profit |
| Cash Flow | Month | Opening cash, Receipts (by type), Payments (by type), Closing cash | Net cash flow |
| Loan Schedule | Vehicle | Date, Installment, Principal, Interest, Outstanding | Total principal paid, total interest, outstanding |
| Expiry Alerts | — | Vehicle, Type (insurance/fitness/tax), Expiry date, Days left | Count by urgency |

### 5.12 Backup/Restore
**Story**: As owner, I back up my data to a file and restore it safely.
- **AC**:
  - Backup: exports DB + photos to versioned JSON/zip, saves to Downloads
  - Restore: validates version, shows preview, confirms "THIS REPLACES ALL DATA", auto-creates pre-restore snapshot
  - Excel export: one sheet per report, numeric cells stay numeric, headers localized
  - PDF export: embeds Noto Sans Bengali, conjuncts render, Bengali digits

### 5.13 Settings
**Story**: As owner, I switch language (bn/en), choose theme (light/dark/system), enable/disable app lock, enable/disable expiry notifications, enable/disable cloud backup, edit opening balances.
- **AC**: Language toggle in Home app bar + Settings; instant switch, persists, keeps unsaved form input. Theme toggle (light/dark/system) in Settings; applies immediately, persists. App lock (PIN/biometric) off by default; user can enable. Expiry notifications off by default; user can enable. Optional cloud backup is off by default; the user can configure their own Supabase project and trigger a backup manually. There is no automatic backup. Opening balances editable for cash, each customer, each driver.

---

## 6. ACCOUNTING RULES (Critical)

### 6.1 Revenue Recognition
- Revenue recognised when trip **completed** (completion date = business date)
- Revenue = agreed fare (not cash received)
- Example: Trip completed 15 Jan, fare ৳10,000, advance ৳3,000 received 10 Jan, balance ৳7,000 received 20 Jan
  - Jan revenue: ৳10,000 (accrual)
  - Jan cash received: ৳3,000 (advance) + ৳7,000 (later) = ৳10,000
  - Feb revenue: ৳0, cash received: ৳0

### 6.2 Operating Expenses vs Loan Principal vs Interest vs Depreciation
| Item | P&L (Profit) | Cash Flow |
|------|--------------|-----------|
| Diesel, Toll, Repair, etc. | Expense (when incurred) | Paid (when paid) |
| Loan **principal** repayment | **NEVER** | Cash OUT |
| Loan **interest** | Finance cost (expense) | Cash OUT |
| Depreciation | **Not used** (per user) | Non-cash (N/A) |
| Driver salary earned | Expense (accrual, monthly) | — |
| Driver salary paid | — | Cash OUT |
| Driver advance given | — | Cash OUT (receivable from driver) |
| Driver advance deducted | Reduces salary expense | — (non-cash adjustment) |

### 6.3 Cash vs Profit — Worked Example (One Van, January)

| Item | Amount (৳) |
|------|------------|
| **Trips completed in Jan** | |
| Trip A: Fare 10,000, advance 3,000 (received Jan), balance 7,000 (received Feb) | |
| Trip B: Fare 8,000, advance 2,000 (received Jan), balance 6,000 (received Jan) | |
| **Revenue (accrual)** | **18,000** |
| **Expenses in Jan** | |
| Diesel (Trip A) | 3,000 |
| Diesel (Trip B) | 2,500 |
| Toll | 500 |
| Repair | 1,500 |
| Driver salary (accrued) | 12,000 |
| Loan interest | 1,000 |
| **Total operating expenses** | **20,500** |
| **Profit (accrual)** | **-2,500** (LOSS) |
| **Cash received in Jan** | |
| Advance Trip A | 3,000 |
| Advance Trip B | 2,000 |
| Balance Trip B | 6,000 |
| **Total received** | **11,000** |
| **Cash paid in Jan** | |
| Diesel (paid at pump) | 5,500 |
| Toll | 500 |
| Repair | 1,500 |
| Driver salary paid | 10,000 |
| Driver advance given | 2,000 |
| Loan principal | 5,000 |
| Loan interest | 1,000 |
| **Total paid** | **25,500** |
| **Opening cash** | **10,000** |
| **Closing cash** | **10,000 + 11,000 - 25,500 = -4,500** |

**Result**: Profit = **-2,500** (loss), Cash = **-4,500** (negative). They differ because:
- Trip A balance 7,000 not yet received (revenue counted, cash not)
- Loan principal 5,000 paid (cash out, not expense)
- Driver salary accrued 12,000 but only 10,000 paid (2,000 advance deducted)

### 6.4 Driver Salary Accrual vs Paid vs Advance vs Loan
- **Salary earned**: Monthly expense on 1st (৳12,000) → P&L expense
- **Salary paid**: Cash out, reduces driver payable
- **Advance given**: Cash out, creates driver receivable (asset), NOT expense
- **Advance deducted**: When salary paid, advance amount deducted from payable → reduces cash out, reduces receivable
- **Driver loan given**: Cash out, creates driver loan receivable
- **Driver loan repaid**: Cash in, reduces driver loan receivable
- **Driver balance** = (salary earned - salary paid) - advances outstanding + loan given - loan repaid

### 6.5 Fuel Entries vs Expense Entries
- Fuel purchase → **one** expense row (category=Diesel, amount=total) + **one** fuel record (litres, rate, odometer)
- Never enter diesel as separate expense AND fuel — single source of truth
- Fuel record enables consumption (km/litre) and cost/km reports

### 6.6 Trip-Related vs General Expenses
- All expenses in one `expenses` table with `trip_id` nullable
- If `trip_id` set → appears in trip cost breakdown AND van P&L (once)
- If `trip_id` null → general van expense, appears in van P&L only
- Tagged, never duplicated

### 6.7 Per-Van Allocation of Shared Expenses
- Rule: Every expense **must** have a `vehicle_id` (required field)
- No "unassigned" expenses — owner picks vehicle at entry
- If truly shared (e.g., office rent), owner creates expense for each van with split amount

### 6.8 Insurance / Fitness / Tax Token (Annual Payments)
- Treatment: **Expense when paid** (cash basis for these)
- Reason: Owner pays annually, wants to see cash impact in that month
- Alternative (spread over 12 months) rejected — adds complexity, not how owner thinks
- Expiry badges on dashboard (30/7/0 days) from vehicle expiry dates

---

## 7. Data Model (ER Description)

### 7.1 Tables

| Table | Key Columns | Notes |
|-------|-------------|-------|
| `vehicles` | `id` PK, `reg_no`, `type`, `insurance_expiry`, `fitness_expiry`, `tax_expiry`, `status`, `created_at`, `updated_at`, `deleted_at` | Soft delete |
| `drivers` | `id` PK, `name`, `phone`, `monthly_salary`, `status`, `joined_date`, `created_at`, `updated_at`, `deleted_at` | |
| `customers` | `id` PK, `name`, `phone`, `opening_balance_paisa`, `created_at`, `updated_at`, `deleted_at` | Opening balance editable |
| `trips` | `id` PK, `vehicle_id` FK, `driver_id` FK, `customer_id` FK, `trip_date`, `agreed_fare_paisa`, `advance_paisa`, `start_odo`, `end_odo`, `status` (completed/cancelled), `created_at`, `updated_at`, `deleted_at` | `status` = completed for revenue |
| `customer_payments` | `id` PK, `trip_id` FK, `customer_id` FK, `amount_paisa`, `payment_date`, `note`, `created_at`, `updated_at`, `deleted_at` | Outstanding = fare - SUM(payments) |
| `expenses` | `id` PK, `vehicle_id` FK, `trip_id` FK (nullable), `category` (enum), `amount_paisa`, `expense_date`, `note`, `photo_path`, `created_at`, `updated_at`, `deleted_at` | Category: diesel, toll, repair, maintenance, insurance, fitness, tax_token, other |
| `fuel_records` | `id` PK, `vehicle_id` FK, `expense_id` FK (links to diesel expense), `litres`, `rate_per_litre_paisa`, `odometer`, `fuel_date`, `created_at`, `updated_at`, `deleted_at` | One per fuel purchase |
| `driver_transactions` | `id` PK, `driver_id` FK, `type` (salary_earned, salary_paid, advance_given, advance_deducted, loan_given, loan_repaid), `amount_paisa`, `transaction_date`, `note`, `created_at`, `updated_at`, `deleted_at` | Salary earned auto on 1st |
| `vehicle_loans` | `id` PK, `vehicle_id` FK, `principal_paisa`, `annual_interest_rate` (basis points, e.g. 1200 = 12%), `start_date`, `created_at`, `updated_at`, `deleted_at` | Manual loan |
| `loan_installments` | `id` PK, `loan_id` FK, `installment_date`, `total_paid_paisa`, `principal_portion_paisa`, `interest_portion_paisa`, `note`, `created_at`, `updated_at`, `deleted_at` | User enters principal+interest split |
| `audit_log` | `id` PK, `table_name`, `row_id`, `field_name`, `old_value`, `new_value`, `action` (insert/update/delete), `timestamp`, `user_note` | Every financial edit/delete |
| `app_settings` | `key` PK, `value` | locale, opening_cash_paisa, app_lock_enabled, etc. |

### 7.2 Derived Values (NEVER Stored)
- Customer outstanding = agreed_fare - SUM(customer_payments.amount)
- Trip profit = agreed_fare - SUM(expenses where trip_id=trip.id)
- Van monthly profit = SUM(trip.revenue) - SUM(expenses) - loan_interest - depreciation(0)
- Cash balance = opening_cash + SUM(receipts) - SUM(payments incl. loan principal)
- Driver balance = SUM(salary_earned) - SUM(salary_paid) - SUM(advance_given) + SUM(advance_deducted) + SUM(loan_given) - SUM(loan_repaid)
- Loan outstanding = principal - SUM(principal_portion)
- Fuel consumption = SUM(km) / SUM(litres) per vehicle

### 7.3 Indexes
- `trips(vehicle_id, trip_date)`, `trips(customer_id, trip_date)`
- `customer_payments(customer_id, payment_date)`, `customer_payments(trip_id)`
- `expenses(vehicle_id, expense_date)`, `expenses(trip_id)`, `expenses(category, expense_date)`
- `fuel_records(vehicle_id, fuel_date)`
- `driver_transactions(driver_id, transaction_date)`
- `loan_installments(loan_id, installment_date)`
- `audit_log(table_name, row_id, timestamp)`

### 7.4 Soft Delete + Audit Log
- All financial tables have `deleted_at` (nullable timestamp)
- Deleted rows excluded from all totals by default
- Audit log written on every INSERT/UPDATE/DELETE of financial rows
- Audit viewer accessible from each record detail screen

---

## 8. Screens and Navigation Map

```
Home (Dashboard)
├─ Trip Register (list + add)
│   └─ Trip Detail / Add Trip
├─ Money (Expenses + Fuel)
│   ├─ Expense List + Add Expense
│   └─ Fuel List + Add Fuel
├─ People
│   ├─ Customers (list + add) → Customer Ledger
│   ├─ Drivers (list + add) → Driver Ledger
│   └─ Vehicles (list + add) → Vehicle Detail (expiry, loans)
│       └─ Vehicle Loans (list + add installment)
├─ Reports
│   ├─ Trip Register
│   ├─ Customer Ledger
│   ├─ Driver Ledger
│   ├─ Expense Register
│   ├─ Fuel Register
│   ├─ Vehicle P&L
│   ├─ Cash Flow
│   ├─ Loan Schedule
│   └─ Expiry Alerts
├─ Backup & Export
│   ├─ Local Backup / Restore
│   ├─ Excel Export
│   └─ PDF Export
└─ Settings
    ├─ Language (bn/en)
    ├─ Theme (light/dark/system)
    ├─ App Lock (PIN/biometric) — optional, off by default
    ├─ Expiry Notifications — optional, off by default
    ├─ Cloud Backup — optional, off by default
    ├─ Opening Balances (cash, customers, drivers)
    └─ About
```

### Screen States
| Screen | Empty | Loading | Error | Success |
|--------|-------|---------|-------|---------|
| Home | "No trips yet. Add your first trip." | Skeleton cards | "Failed to load" + retry | 9 figures + 3 van cards |
| Trip List | "No trips in this period" | List skeleton | "Failed to load" | List with outstanding badges |
| Add Trip | Form with defaults (today, last vehicle/driver) | — | Inline validation (Bengali) | Toast "Trip saved" + navigate back |
| Reports | "No data for this period" | Table skeleton | "Failed to generate" | Table with totals, export buttons |

---

## 9. Reports Detail (Per Section 5.11)

Each report: date range picker (default: current month), vehicle filter (all/one), Bengali/English headers, Excel/PDF export.

**Formulas**: All computed from ledger tables per Section 6. No stored aggregates.

---

## 10. Localization Requirements

- **Default**: Bengali (`bn`) — first launch, persisted
- **Toggle**: Home app bar + Settings, instant, keeps navigation/form state
- **Digits**: Bengali digits (০-৯) in Bengali UI, Latin in English
- **Grouping**: Lakh/crore (1,00,000 / 1,00,00,000) both languages
- **Date format**: `২২ অক্টোবর ২০২৬` / `22 Oct 2026`
- **Number input**: Accepts Bengali digits, Latin digits, commas, decimal point (max 2 decimals)
- **Fonts**: Noto Sans Bengali (Regular, Medium, Bold) bundled as assets; Roboto/Inter for Latin
- **Line height**: Bengali ~1.6, Latin ~1.4
- **PDF**: Embeds Noto Sans Bengali for conjuncts (ক্ষ, স্ত, দ্ধ)

---

## 11. Data Storage, Backup, Security

### Local DB
- Drift (SQLite) on device, migrations versioned
- Foreign keys ON, all relations indexed

### Backup File Format
- Versioned JSON (v1) containing all business tables, app settings and the audit log
- Written to the app documents `backups/AmarTransportHisab_backup_<timestamp>.json`
  and shared through the system share sheet
- Plain JSON, not encrypted; no backup passphrase
- Receipt photo binaries are not embedded; only paths/metadata are stored
- Manual only; there is no automatic backup

### Restore
- Validates version, shows record counts preview
- Confirmation: "THIS WILL REPLACE ALL YOUR DATA. A backup of current data will be created first."
- Auto-creates pre-restore snapshot before applying

### Excel Export
- One workbook, one sheet per report
- Numeric cells = numbers (not text), with BDT number format
- Headers localized to current language

### PDF Export
- Uses `pdf` + `printing` packages
- Embeds Noto Sans Bengali (Regular, Bold) as base64 in asset bundle
- Bengali digits, lakh/crore grouping, conjuncts render correctly

### Optional Cloud Backup (Off by Default)
- Bring-your-own Supabase project; the user supplies a Project URL and
  publishable (or legacy anon) key, stored in Android Keystore-backed secure
  storage. Secret / `service_role` keys are rejected.
- Backups are plain unencrypted JSON uploaded to the user's private Supabase
  Storage bucket (`backups/<uid>/backup-<timestamp>.json`). There is no backup
  passphrase and no client-side encryption.
- Backups are manual only (upload / list / restore / delete); nothing is
  uploaded automatically. Local JSON backups can also be shared to Drive,
  email or another app through the system share sheet.
- Receipt photos use the private `receipts` bucket; the local cache path stays
  device-specific.

### App Lock (Could — Optional, Off by Default)
- PIN (6-digit) or biometric (fingerprint/face)
- Locks app on background > 30 seconds
- Failed attempts: 5 → 30s lockout, 10 → 5min
- User enables in Settings; not required to use the app

---

## 12. Non-Functional Requirements

| Requirement | Spec |
|-------------|------|
| Offline-first | All features work without internet; cloud backup only when user triggers |
| Performance | 5+ years data (~50k trips, 200k expenses) — list loads <500ms, reports <2s |
| Screen size | Minimum 360x640dp, tested at 360dp width |
| Font scaling | System font scale up to 1.3 — no clipping, no overflow |
| Android versions | minSdk 24 (Android 7.0), targetSdk latest |
| APK size | <50 MB release (no heavy deps) |
| Battery | No background services, no periodic sync |

---

## 13. Success Criteria & Manual QA Scenarios

### Success Criteria (from project.md)
- [ ] Working installable release APK (signed)
- [ ] Offline daily entry: add trip, expense, payment, fuel in airplane mode
- [ ] Accurate non-double-counted P&L per van (verified against worked examples)
- [ ] Profit clearly separate from cash balance on dashboard and reports
- [ ] Backup and restore verified: backup → factory reset → restore → data intact

### Manual QA Scenarios
1. **Fresh install**: Open app → Bengali default → add vehicle → add driver → add customer → add trip with advance → verify outstanding
2. **Later payment**: Open customer ledger → pay outstanding → verify outstanding updates
3. **Fuel + expense**: Add fuel purchase → verify one expense row (Diesel) + fuel record → check consumption
4. **Driver salary**: Wait for month rollover (or change date) → verify salary earned expense → pay salary with advance deduction → verify driver balance
5. **Loan**: Add vehicle loan (৳5,00,000, 12%, 1 Jan) → pay installment (৳15,000 principal + ৳5,000 interest) → verify outstanding principal, interest expense in P&L
5. **P&L vs Cash**: Enter Jan data from Section 6.3 → verify profit = -2,500, cash = -4,500
6. **Backup/Restore**: Backup → uninstall app → reinstall → restore → verify all data + photos
7. **Language toggle**: Switch to English → all UI English (user data unchanged) → switch back → Bengali
8. **Font scale 1.3**: Enable in Android settings → open all screens → no clipped text
9. **Expiry badges**: Set insurance expiry to 5 days → verify red badge on dashboard and vehicle card
10. **Soft delete + audit**: Delete a trip → verify hidden from lists → open audit log → see delete entry

---

## 14. Risks and Scope-Cut List

### Risks
| Risk | Mitigation |
|------|------------|
| Accounting bugs (double-count, wrong signs) | Pure Dart domain layer + exhaustive unit tests for every formula |
| Bengali rendering issues (conjuncts, clipping) | Bundled font, line-height tuning, test at font scale 1.3 |
| Drift migration errors | Versioned migrations, never edit shipped migration, test upgrade path |
| Backup/restore data loss | Pre-restore snapshot mandatory, validation before apply |
| Scope creep | Every new feature → "Not in PRD. Add to Could list." |

### Scope-Cut Order (if time runs out)
1. Cloud backup (optional anyway)
2. App lock (PIN/biometric) — optional, off by default
3. Local notifications for expiry — optional, off by default
4. Dark theme — optional, toggle in Settings
5. PDF export (keep Excel)
6. Receipt photos (keep expense without photo)
7. Driver loan tracking (keep salary/advance)
8. **NEVER CUT**: Accounting correctness, audit/soft delete, local backup/restore, Bengali

---

## 15. Out of Scope

- iOS, web, desktop
- Multi-user, roles, permissions
- GST/VAT/tax computation
- Bengali calendar (Gregorian only)
- Automatic bank loan amortization (manual only)
- Customer/driver portal or SMS
- Multi-currency (BDT only)
- Analytics, crash reporting, ads

---

## Assumptions & [VERIFY] Items Resolved

| Item | Decision |
|------|----------|
| Fiscal year | Calendar year (Jan–Dec) |
| Depreciation | Not needed (removed from P&L) |
| Opening balances | Default 0, user-editable anytime |
| Revenue recognition | Trip completion date (confirmed) |
| Loan interest | Manual entry per installment (principal + interest split) |

---

**Next Step**: Review this PRD. If approved, say **"approved"** and we proceed to:
1. `03-ux-design-brief.md` → `docs/DESIGN.md`
2. `04-i18n-spec.md` → `docs/I18N_SPEC.md` + formatters
3. `05-implementation-plan.md` Step 0 → `docs/ACCOUNTING.md` (worked examples become unit tests)
4. Step 1 → `docs/PLAN.md` (milestone plan)
5. Then build milestones M0–M8