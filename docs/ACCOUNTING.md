# ACCOUNTING.md: Accounting Engine Specification

**Source:** `docs/PRD.md` Section 6 (Accounting Rules) + Section 7 (Data Model)  
**Purpose:** Single source of truth for all accounting formulas. Every formula here becomes a unit test in `lib/domain/accounting/`.

---

## 1. Ledger Tables & Derived Values

| Table | Purpose | Derived Values Computed From This Table |
|-------|---------|------------------------------------------|
| `trips` | Completed trips (revenue events) | Trip revenue, trip profit, van monthly revenue |
| `customer_payments` | Payments received from customers | Customer outstanding, cash received |
| `expenses` | All operating expenses (incl. Diesel from fuel) | Van monthly expenses, trip expenses, expense by category |
| `fuel_records` | Fuel purchases (linked to Diesel expense) | Fuel consumption (km/l), cost/km, fuel cost |
| `driver_transactions` | Salary earned/paid, advances, loans | Driver balance, salary expense (accrual), cash paid to driver |
| `vehicle_loans` | Loan master data | Loan outstanding principal |
| `loan_installments` | Principal + interest payments | Interest expense, principal paid, cash paid for loan |
| `vehicles` | Vehicle master + expiry dates | Expiry alerts, per-van allocation |
| `drivers` | Driver master + salary rate | Monthly salary accrual |
| `customers` | Customer master + opening balance | Customer outstanding (opening + trips - payments) |
| `app_settings` | Opening cash balance | Cash balance calculation |

---

## 2. Exact Formulas

### 2.1 Customer Outstanding and Credit
```
billable(customer_id) =
  customer.opening_balance_paisa
  + SUM(completed trip fares for this customer)
  - SUM(advances on those completed trips)
  - SUM(non-deleted payments attached to those completed trips)

outstanding(customer_id) = max(0, billable(customer_id))
credit(customer_id) = max(0, -billable(customer_id))
  + SUM(advances on this customer's pending/cancelled trips)
  + SUM(payments on this customer's pending/cancelled trips)
```
`outstanding` and `credit` are clamped **per customer** and are never netted
against each other. A payment with a null `customer_id` resolves through its
`trip_id`. A payment on a missing/soft-deleted trip is cash but not a customer
receivable until the cascade rules in Part 2. Customerless trips are cash but
do not enter customer totals.

### 2.2 Trip Profit
```
trip_profit(trip_id) =
  trips.agreed_fare_paisa
  - SUM(expenses.amount_paisa WHERE expenses.trip_id = trip_id)
```

### 2.3 Van Monthly Revenue (Accrual)
```
van_monthly_revenue(vehicle_id, year, month) =
  SUM(trips.agreed_fare_paisa
      WHERE trips.vehicle_id = vehicle_id
        AND trips.status = 'completed'
        AND YEAR(trips.trip_date) = year
        AND MONTH(trips.trip_date) = month)
```

### 2.4 Van Monthly Operating Expenses
```
van_monthly_expenses(vehicle_id, year, month) =
  SUM(expenses.amount_paisa
      WHERE expenses.vehicle_id = vehicle_id
        AND YEAR(expenses.expense_date) = year
        AND MONTH(expenses.expense_date) = month)
```
**Excludes:** Loan principal repayments (handled separately)

### 2.5 Van Monthly Loan Interest
```
van_monthly_loan_interest(vehicle_id, year, month) =
  SUM(loan_installments.interest_portion_paisa
      WHERE loan_installments.loan_id IN (SELECT id FROM vehicle_loans WHERE vehicle_id = vehicle_id)
        AND YEAR(loan_installments.installment_date) = year
        AND MONTH(loan_installments.installment_date) = month)
```

### 2.6 Van Monthly Profit (Accrual P&L)
```
van_monthly_profit(vehicle_id, year, month) =
  van_monthly_revenue(vehicle_id, year, month)
  - van_monthly_expenses(vehicle_id, year, month)
  - van_monthly_loan_interest(vehicle_id, year, month)
  - depreciation(vehicle_id, year, month)  -- Always 0 per PRD
```

### 2.7 Total Profit (All Vans)
```
company_operating_profit(year, month) =
  SUM(completed trip fares in period) - SUM(operating expenses in period)

company_net_profit(year, month) =
  company_operating_profit(year, month)
  - SUM(driver_transactions.salary_earned in period)
  - SUM(loan_installments.interest_portion_paisa in period)
```
Driver salary is a company-level period cost and is **not** allocated to vans.
Van P&L (`van_monthly_profit`) therefore stops at operating profit minus that
van's loan interest.

### 2.7a Salary Earned for a Month
```
salary_for_month(monthly_salary_paisa, month, joined_date) =
  0                                      -- month before the joining month
  round(monthly_salary_paisa * days_worked / days_in_month)
                                         -- joining month, inclusive calendar days
  monthly_salary_paisa                   -- every later month
```
`days_worked = days_in_month - joined_day + 1`, and the integer rounding is
`(salary * days_worked + days_in_month ~/ 2) ~/ days_in_month`. The same pure
helper (`lib/domain/accounting/salary_schedule.dart`) is used by the automatic
catch-up loop and by the manual month accrual. A soft-deleted `salary_earned`
row still counts as existing, so a deliberate deletion is never recreated.
Only active drivers are accrued; there is no left-date column, so an inactive
driver's missing months are not backfilled.

### 2.8 Cash Received in Period
```
cash_received(from, to_exclusive) =
  SUM(trips.advance_paisa for all non-deleted trips in period)   -- every status
  + SUM(customer_payments.amount_paisa in period)
  + SUM(driver_transactions.amount_paisa in period
        WHERE type = 'loan_repaid')
```
Business dates are date-only. The period is `[from, to_exclusive)`; callers
with an inclusive UI end date add one calendar day.

**A35 decision (option a):** vehicle-loan principal received is deliberately
**not** cash in. Van purchase is not tracked, so a disbursement would have no
matching outflow and would make cash look higher for no business reason. Only
loan installments are cash out (§2.9); principal is never an operating expense.

### 2.9 Cash Paid in Period
```
cash_paid(from, to_exclusive) =
  SUM(expenses.amount_paisa in period)
  + SUM(driver_transactions.amount_paisa in period
        WHERE type IN ('salary_paid', 'advance_given', 'loan_given'))
  + SUM(loan_installments.total_paid_paisa in period)
```
`advance_deducted` is a memo row and is never cash. Loan **principal** is a cash
outflow but is never an operating expense.

### 2.10 Cash Balance
```
opening_cash(from) = opening_cash_paisa + cash_received(< from) - cash_paid(< from)
cash_change = cash_received(from, to_exclusive) - cash_paid(from, to_exclusive)
closing_cash = opening_cash(from) + cash_change
```
All-time cash is the same formula with no lower bound and
`opening_cash = opening_cash_paisa`.

**A35 reminder:** the loan principal is not a receipt here, for the reason given
in §2.8. Cash looks lower than the amount borrowed only because the van purchase
that consumed the loan is out of scope; this is a documented limitation, not a
missing ledger row.

**Van cash reconciliation (A34).** The dashboard shows every active van and
every sold/retired van with activity. Its vehicle figure is **Van net cash**
(§2.x), which is intentionally narrower than global cash. The dashboard shows a
localized "cash not attached to a live van" row so that:

```
sum(van net cash for listed vans) + unallocated_cash = global cash
```

`unallocated_cash` covers global opening cash, driver salary/advances/loans net
of repayments, and cash attached to soft-deleted (or otherwise unlisted)
vehicles. It is a derived residual, not a typed ledger field.

### 2.11 Driver Account and Balance
```
salary_pending      = salary_earned - salary_paid - advance_deducted
advance_outstanding = advance_given - advance_deducted
loan_outstanding    = loan_given - loan_repaid

driver_balance = opening_balance
  + salary_pending
  - advance_outstanding
  - loan_outstanding
```
Positive `driver_balance` means the company owes the driver; negative means the
driver owes the company. `advance_deducted` is a memo row with **zero net
balance effect**: it reduces both salary pending and the outstanding advance.
`opening_balance` is included in every range until A26 stores its date.
Only `SalaryPayable` clamps pending at zero for the pay-salary form; the account
itself stays raw so it reconciles with the driver ledger.

### 2.12 Loan Outstanding Principal
```
loan_outstanding(loan_id, as_of_date) =
  vehicle_loans.principal_paisa
  - SUM(loan_installments.principal_portion_paisa
      WHERE loan_installments.loan_id = loan_id
        AND loan_installments.installment_date <= as_of_date)
```

### 2.12a Customer Credit
`credit(customer_id)` is defined in 2.1. It is shown separately from
`outstanding` on the customer list and dashboard; total outstanding and total
credit are sums of the clamped per-customer values, not a net balance.

### 2.13 Fuel Consumption (per vehicle)
```
fuel_consumption(vehicle_id, year, month) =
  SUM(fuel_records.litres * 1000) / SUM(fuel_records.litres)  -- Wait, this is wrong

CORRECT:
total_km = SUM(fuel_records.odometer_diff)  -- Need to compute from consecutive records
total_litres = SUM(fuel_records.litres)
consumption_km_per_litre = total_km / total_litres  (if total_litres > 0)
cost_per_km = SUM(fuel_records.rate_per_litre_paisa * fuel_records.litres / 1000) / total_km
```
**Note:** Odometer diff requires ordering fuel_records by date and computing difference between consecutive records for the same vehicle.

### 2.x Per-Van Net Cash and Trip Outstanding (all time)

These are narrow, non-additive vehicle figures used on the Vehicles list and the Home van summary. They are **not** the global cash balance and are **not** comparable to `dashboard.cashBalancePaisa` / `totalOutstandingPaisa`.

Inputs are raw rows; soft-deleted rows of every kind are excluded.

**Trip outstanding (all time)** for a van:

```
max(0, SUM over that van's completed, non-deleted trips of
    (agreed_fare_paisa - advance_paisa - SUM(non-deleted payments for that trip)))
```

**Van net cash (all time)** for a van (the UI label; formerly "Net cash"):

```
SUM(advance_paisa of that van's non-deleted trips)
+ SUM(amount_paisa of payments linked to those trips)
- SUM(amount_paisa of that van's non-deleted expenses)
- SUM(total_paid_paisa of non-deleted installments whose loan belongs to that van)
```

Installments are filtered via `loanId -> vehicleId`; never sum all installments for a van.

Deliberately excluded (not attributable to a vehicle): global opening cash, driver salary/advances/loans, customer opening balances. Cancelled trips still contribute their advances and payments to net cash (cash was still received) but are not part of trip outstanding. Net cash may be negative.

The pure implementation is `computeVanMetrics()` in `lib/domain/accounting/van_metrics.dart`. Trips and profit shown next to these values keep their existing current-month semantics.

---

## 3. Worked Examples (Become Unit Tests)

### Example 1: High Profit, Negative Cash (Unpaid Trips + Loan Principal)

**Scenario:** One van, January. Two trips completed. One unpaid. Loan principal paid.

| Item | Amount (৳) |
|------|------------|
| **Trips Completed in Jan** | |
| Trip A: Fare 10,000, Advance 3,000 (received Jan), Balance 7,000 (received Feb) | |
| Trip B: Fare 8,000, Advance 2,000 (received Jan), Balance 6,000 (received Jan) | |
| **Revenue (Accrual)** | **18,000** |
| **Expenses in Jan** | |
| Diesel (Trip A) | 3,000 |
| Diesel (Trip B) | 2,500 |
| Toll | 500 |
| Repair | 1,500 |
| Driver Salary (accrued) | 12,000 |
| Loan Interest | 1,000 |
| **Total Operating Expenses** | **20,500** |
| **Profit (Accrual)** | **-2,500** (LOSS) |
| **Cash Received in Jan** | |
| Advance Trip A | 3,000 |
| Advance Trip B | 2,000 |
| Balance Trip B | 6,000 |
| **Total Received** | **11,000** |
| **Cash Paid in Jan** | |
| Diesel (paid at pump) | 5,500 |
| Toll | 500 |
| Repair | 1,500 |
| Driver Salary Paid | 10,000 |
| Driver Advance Given | 2,000 |
| Loan Principal | 5,000 |
| Loan Interest | 1,000 |
| **Total Paid** | **25,500** |
| **Opening Cash** | **10,000** |
| **Closing Cash** | **10,000 + 11,000 - 25,500 = -4,500** |

**Assertions:**
- `van_monthly_profit(van, 2025, 1) == -250000` (paisa)
- `cash_balance(2025, 1) == -450000` (paisa)
- `profit != cash` → TRUE

---

### Example 2: Van with Loan (Principal + Interest Split)

**Scenario:** Vehicle loan ৳5,00,000 at 12% annual. Monthly installment ৳15,000 principal + ৳5,000 interest.

| Month | Installment | Principal Portion | Interest Portion | Outstanding Principal |
|-------|-------------|-------------------|------------------|----------------------|
| Jan | 20,000 | 15,000 | 5,000 | 4,85,000 |
| Feb | 20,000 | 15,000 | 5,000 | 4,70,000 |
| Mar | 20,000 | 15,000 | 5,000 | 4,55,000 |

**Assertions:**
- `loan_outstanding(loan, 2025-01-31) == 48500000` (paisa)
- `loan_outstanding(loan, 2025-02-28) == 47000000`
- `van_monthly_loan_interest(van, 2025, 1) == 500000` (paisa)
- `cash_paid` includes 20,000 (total), `profit` includes only 5,000 (interest)

---

### Example 3: Driver with Advance Deducted from Salary

**Scenario:** Driver monthly salary ৳12,000. Advance given ৳2,000 on Jan 5. Salary paid ৳10,000 on Jan 31 (advance deducted).

| Transaction | Type | Amount | Effect on Driver Balance |
|-------------|------|--------|--------------------------|
| Jan 1 | salary_earned | 12,000 | +12,000 (payable) |
| Jan 5 | advance_given | 2,000 | -2,000 (receivable from driver) |
| Jan 31 | salary_paid | 10,000 | -10,000 (cash out, reduces payable) |
| Jan 31 | advance_deducted | 2,000 | +2,000 (reduces receivable) |

**Driver Balance at Jan 31:**
```
= 12,000 (earned) - 10,000 (paid) - 2,000 (advance given) + 2,000 (advance deducted)
= 2,000 (driver still owed 2,000 salary)
```

**Cash Impact:**
- Cash out: 10,000 (salary paid) + 2,000 (advance given) = 12,000
- P&L Expense: 12,000 (salary earned) - 2,000 (advance deducted) = 10,000

**Assertions:**
- `driver_balance(driver, 2025-01-31) == 200000` (paisa)
- `van_monthly_expenses` includes 10,000 (salary expense after advance deduction)
- `cash_paid` includes 12,000

---

### Example 4: Fuel Purchase Tied to Trip

**Scenario:** Fuel purchase 40 litres @ ৳110/litre = ৳4,400. Linked to Trip A. Odometer 10,000 → 10,400 (400 km).

**Entries Created:**
1. `expenses`: category=diesel, amount=440000, vehicle_id=1, trip_id=TripA, expense_date=Jan 15
2. `fuel_records`: litres=40, rate_per_litre_paisa=11000, odometer=10400, vehicle_id=1, expense_id=expense1

**Assertions:**
- `trip_profit(TripA)` includes -4,400 (diesel expense)
- `van_monthly_expenses(van, 2025, 1)` includes 4,400 (once, not twice)
- `fuel_consumption(van, 2025, 1)` = 400 km / 40 L = 10 km/L
- `cost_per_km` = 4,400 / 400 = ৳11/km

---

### Example 5: Edited-Then-Corrected Payment

**Scenario:** Customer payment ৳5,000 recorded on Jan 20. User realizes it was ৳7,000. Edits on Jan 21.

| Date | Action | Audit Log Entry |
|------|--------|-----------------|
| Jan 20 | Insert payment 5,000 | table=customer_payments, row=1, field=amount, old=null, new=500000, action=insert |
| Jan 21 | Update payment to 7,000 | table=customer_payments, row=1, field=amount, old=500000, new=700000, action=update |

**Outstanding Recalculation:**
- Before edit: outstanding = fare - 5,000
- After edit: outstanding = fare - 7,000

**Assertions:**
- `customer_outstanding` reflects latest payment amount (7,000)
- Audit log shows both insert and update with correct old/new values
- Soft delete not involved (update only)

---

## 4. Reconciliation Invariants (Must Always Hold)

| # | Invariant | Description |
|---|-----------|-------------|
| 1 | `SUM(van_monthly_profit) + unallocated_profit = total_profit` | All profit accounted for |
| 2 | `cash_balance = opening_cash + cash_received - cash_paid` | Cash flow identity |
| 3 | `customer_outstanding = opening_balance + trip_fares - payments` | Customer ledger balances |
| 4 | `driver_balance = salary_earned - salary_paid - advance_outstanding + loan_given - loan_repaid` | Driver ledger balances |
| 5 | `loan_outstanding = principal - SUM(principal_portions)` | Loan amortization |
| 6 | `trip_profit = fare - SUM(trip_expenses)` | Trip-level profitability |
| 7 | `van_monthly_expenses = SUM(expenses WHERE vehicle_id=van AND month) - loan_principal_paid` | Expenses exclude loan principal |
| 8 | `fuel_expense_amount = SUM(fuel_records.total) = SUM(expenses WHERE category=diesel AND vehicle_id=van)` | Fuel/expense single source |
| 9 | No row counted in two report lines | Single ledger, tagged queries |
| 10 | `SUM(audit_log WHERE action=delete) = COUNT(soft_deleted_rows)` | Audit completeness |

---

## 5. Unit Test Mapping (for implementor)

Each formula above → one test function in `test/domain/accounting/`:

```
test/domain/accounting/
├── customer_outstanding_test.dart
├── trip_profit_test.dart
├── van_monthly_revenue_test.dart
├── van_monthly_expenses_test.dart
├── van_monthly_loan_interest_test.dart
├── van_monthly_profit_test.dart
├── cash_received_test.dart
├── cash_paid_test.dart
├── cash_balance_test.dart
├── driver_balance_test.dart
├── loan_outstanding_test.dart
├── fuel_consumption_test.dart
├── worked_example_1_profit_vs_cash_test.dart
├── worked_example_2_loan_test.dart
├── worked_example_3_driver_advance_test.dart
├── worked_example_4_fuel_trip_test.dart
├── worked_example_5_edited_payment_test.dart
└── reconciliation_invariants_test.dart
```

**Test Data:** Use in-memory Drift database or pure Dart objects (no Flutter binding). Seed with the exact numbers from worked examples.

---

## 6. Edge Cases to Test

| Case | Expected Behaviour |
|------|-------------------|
| Trip with 0 advance | outstanding = fare |
| Payment > outstanding | Warning allowed, but accepted (overpayment creates negative outstanding) |
| Odometer same as last | Allowed (0 km trip) |
| Odometer less than last | Validation error |
| Expense without vehicle | Validation error (vehicle_id required) |
| Diesel expense without fuel record | Allowed (manual diesel entry) |
| Fuel record without diesel expense | NOT allowed (fuel_record.expense_id FK required) |
| Salary earned for driver who joined mid-month | Prorated by inclusive calendar days worked (`salary_for_month`); later months are full salary |
| Salary accrual run twice / deleted accrual | No duplicate month is inserted; a soft-deleted `salary_earned` row still blocks re-creation |
| Driver joined in a future month or future day of this month | Nothing is accrued |
| Inactive driver with missed months | Not backfilled; there is no left-date column to prorate or stop at |
| Loan with 0 interest | interest_portion = 0 allowed |
| Multiple loans per vehicle | Supported, summed in reports |
| Report for future month | Returns 0/empty (no data) |
| Deleted (soft) trip excluded from all totals | `deleted_at IS NULL` in all queries |

---

## 7. Implementation Notes

- **Pure Dart:** All accounting logic in `lib/domain/accounting/` with zero Flutter dependencies.
- **Input:** DAOs return raw rows; accounting functions take lists of rows and compute.
- **Output:** Typed result objects (e.g., `VanMonthlyPnL`, `CashFlow`, `DriverLedger`).
- **Date Handling:** Business dates stored as `YYYY-MM-DD` strings. Month boundaries use business date, not timestamp.
- **Timezone:** Asia/Dhaka for all date operations (use `timezone` package or fixed offset +6).
- **Rounding:** Paisa is integer — no rounding needed. Division (e.g., consumption) uses double only for final display.

---

**Next Step:** This ACCOUNTING.md feeds directly into `docs/PLAN.md` (milestone breakdown) and the implementation of `lib/domain/accounting/` in M5.