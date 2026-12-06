# DESIGN.md: Amar Transport Hisab — UI/UX Design Brief

**Generated from:** `03-ux-design-brief.md` + approved `docs/PRD.md`  
**Platform:** Android phone, portrait, 360×640dp minimum  
**Feel:** Trustworthy, Simple, Practical  
**Brand Colours:** Proposed palette below (no existing brand)  
**User:** Van owner, not an accountant, often one-handed, outdoors  
**Languages:** Bengali (default) + English toggle  
**Theme:** Light + Dark (toggle: light/dark/system), all elements properly themed

---

## 1. Information Architecture

### Bottom Navigation (4 tabs — max 5)

```
┌─────────────────────────────────────────────────────────────┐
│  Home (Dashboard)          │  Trips          │  Money        │  More
│  📊 9 figures + 3 van cards │  📋 List + Add  │  💰 Exp+Fuel  │  ⋮
└─────────────────────────────────────────────────────────────┘
```

### Navigation Tree (Text)

```
Home (Dashboard)
├─ Quick Actions (FAB menu): Add Trip, Add Expense, Add Fuel, Receive Payment
├─ Van Summary Cards (3) → tap → Vehicle Detail
└─ Expiry Alert Strip (insurance/fitness/tax) → tap → Vehicles screen

Trips
├─ Trip List (filter: date range, vehicle, customer, status)
│   ├─ Trip Card: date, customer, vehicle, fare, outstanding badge
│   └─ Swipe actions: View, Edit, Delete (soft)
├─ Add Trip (bottom sheet / full screen)
│   ├─ Customer picker (search + quick-add)
│   ├─ Vehicle picker (shows odometer hint)
│   ├─ Driver picker (default recently picked)
│   ├─ Date (default today)
│   ├─ Agreed Fare (৳ input, Bengali digits accepted)
│   ├─ Advance Received (৳ input, ≤ fare warning)
│   ├─ Start/End Odometer (validated non-decreasing, optional)
│   └─ Save (primary, 56dp) / Cancel
└─ Trip Detail → shows payments, expenses, profit

Money (Expenses + Fuel)
├─ Segmented Control: Expenses | Fuel
├─ Expenses Tab
│   ├─ List (filter: date range, vehicle, category)
│   ├─ Add Expense (bottom sheet)
│   │   ├─ Category (chips: Diesel, Toll, Repair, Maintenance, Insurance, Fitness, Tax Token, Other)
│   │   ├─ Amount (৳)
│   │   ├─ Vehicle (required)
│   │   ├─ Date (default today)
│   │   ├─ Trip (optional, searchable)
│   │   ├─ Note
│   │   ├─ Receipt Photo (camera/gallery, optional)
│   │   └─ Save / Cancel
│   └─ Expense Detail → edit, delete (soft), audit log
└─ Fuel Tab
    ├─ List (filter: date range, vehicle)
    ├─ Add Fuel (bottom sheet)
    │   ├─ Vehicle (required)
    │   ├─ Date (default today)
    │   ├─ Litres (numeric, 1 decimal)
    │   ├─ Rate/Litre (৳)
    │   ├─ Total (auto = litres × rate, editable)
    │   ├─ Odometer (validated)
    │   └─ Save / Cancel
    └─ Fuel Detail → shows linked Diesel expense, consumption

More (⋮ tab)
├─ People
│   ├─ Customers → list + add → Customer Ledger
│   ├─ Drivers → list + add → Driver Ledger
│   └─ Vehicles → list + add → Vehicle Detail (expiry, loans)
│       └─ Vehicle Loans → list + add installment
├─ Reports (9)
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
    ├─ Language (bn/en) — also in Home app bar
    ├─ Theme (Light / Dark / System)
    ├─ App Lock (PIN/biometric) — off by default
    ├─ Expiry Notifications — off by default
    ├─ Cloud Backup — off by default
    ├─ Opening Balances (cash, customers, drivers)
    └─ About
```

---

## 2. Core Flows (Step-by-Step with States)

### 2a. Add Trip with Advance (<30 seconds)

| Step | Screen | State | Details |
|------|--------|-------|---------|
| 1 | Home | Success | FAB → "Add Trip" |
| 2 | Add Trip Form | Empty | Defaults: today, last used vehicle/driver |
| 3 | Customer Picker | Empty/Loading/Success | Search + "New Customer" button |
| 4 | Form Fill | Validation | Fare > 0, Advance ≤ Fare (warning), Odometer ≥ last |
| 5 | Save | Loading → Success | Toast "Trip saved", navigate back, list refreshes |
| 6 | Home | Success | Van card updates, outstanding badge shows |

**Validation Messages (Bengali):**  
- "ফেয়ার ০-র চেয়ে বড় হতে হবে" (Fare must be > 0)  
- "অগ্রিম ফেয়ারের চেয়ে বেশি হতে পারে না" (Advance cannot exceed fare)  
- "ওডোমিটার কমতে পারবে না" (Odometer cannot decrease)

---

### 2b. Receive Later Customer Payment

| Step | Screen | State |
|------|--------|-------|
| 1 | Trips / Customer Ledger | Success — shows outstanding > 0 |
| 2 | Tap "Receive Payment" | — |
| 3 | Payment Form | Empty — pre-fills customer, shows outstanding |
| 4 | Enter Amount | Validation — ≤ outstanding (warning if >) |
| 5 | Save | Loading → Success — outstanding updates instantly |
| 6 | Back to Ledger | Success — row added, balance recomputed |

---

### 2c. Add Expense (+ Receipt Photo) & Fuel Entry

**Expense:**
1. Money tab → Expenses → FAB "Add Expense"
2. Category chips (single select, Diesel highlighted)
3. Amount, Vehicle (required), Date, Trip (optional), Note
4. Photo: "Add Receipt" → Camera/Gallery → preview thumbnail
5. Save → creates expense row; if Diesel + trip linked → also creates fuel record stub

**Fuel:**
1. Money tab → Fuel → FAB "Add Fuel"
2. Vehicle, Date, Litres, Rate/Litre, Total (auto), Odometer
3. Save → creates fuel record + Diesel expense row (linked)

---

### 2d. Pay Driver Salary / Give Advance

1. More → People → Drivers → tap driver → "Pay Salary" or "Give Advance"
2. **Pay Salary:** Shows earned (accrued), advance balance, loan balance
   - Enter paid amount → auto-deducts advance (configurable)
   - Creates: salary_paid + advance_deducted transactions
3. **Give Advance:** Amount → creates advance_given transaction
4. Driver Ledger updates instantly

---

### 2e. Record Loan Installment (Principal + Interest Split)

1. More → People → Vehicles → tap vehicle → Vehicle Loans → "Add Installment"
2. Form: Date, Total Paid, **Principal Portion**, **Interest Portion** (user enters both)
3. Validation: Principal + Interest = Total (warning if not)
4. Save → outstanding principal reduces, interest expense recorded

---

### 2f. Open Vehicle P&L for One Van

1. More → Reports → Vehicle P&L
2. Date-range picker (default: current month), Vehicle picker (all non-deleted vehicles, including sold/retired)
3. The selected end day is inclusive: the report queries `[start, end + 1 day)` as date-only business dates, so a late trip on the last day is included.
4. Table loads per van, for every van with activity in the range:
   - Trips
   - Revenue (completed trips)
   - Expenses (all operating expenses, including Diesel, Toll, Repair, Maintenance, Insurance, Fitness, Tax Token, Other)
   - **Operating profit = Revenue - Expenses**
   - Loan Interest
   - **Net profit = Operating profit - Loan Interest**
   - Totals row sums the same columns
5. A vehicle with no trip, expense or loan interest in the selected range is omitted; an empty range shows an empty table.
6. Company salary stays on the current-month dashboard and is never allocated to a van.
7. Changing the date range or vehicle filter reloads the table immediately.
8. Export buttons (Excel/PDF) at bottom.

---

### 2g. Backup and Restore

**Backup:**
1. Settings → Local Backup
2. "Create Backup" → Loading (spinner) → Success toast with file path
3. Plain JSON file written to the app documents
   `backups/AmarTransportHisab_backup_<timestamp>.json`, then the system share
   sheet opens so the owner can save it off-device. Not encrypted, and no
   automatic backup.

**Restore:**
1. Settings → Local Backup → Restore
2. File picker → selects backup file
3. Preview: shows record counts per table, backup date, version
4. **Confirmation Dialog (Red, 2-step):**
   - "⚠️ THIS WILL REPLACE ALL YOUR DATA."
   - "A backup of current data will be created first."
   - [Cancel] [I Understand, Restore]
5. Pre-restore snapshot created → Restore runs → Success → App restarts

---

## 3. Home Dashboard Layout

### Hierarchy (Top to Bottom)

```
┌────────────────────────────────────────────────────────────┐
│  App Bar: "আমার ট্রান্সপোর্ট হিসাব"  [Lang Toggle] [Menu]   │
├────────────────────────────────────────────────────────────┤
│  EXPIRY ALERT STRIP (if any ≤30 days)                       │
│  [🔴 Insurance: 5 days] [🟡 Fitness: 12 days] [🟢 Tax: 45d] │
├────────────────────────────────────────────────────────────┤
│  9 KEY FIGURES (3×3 grid, cards, equal height)             │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐           │
│  │ Total Revenue│ │ Total Expense│ │  PROFIT     │  ← GREEN │
│  │   ৳12,34,567 │ │   ৳8,90,123 │ │  ৳3,44,444  │  card    │
│  └─────────────┘ └─────────────┘ └─────────────┘           │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐           │
│  │ Cash Received│ │  Cash Paid   │ │ CASH BALANCE│  ← BLUE  │
│  │   ৳10,00,000 │ │   ৳12,00,000 │ │  ৳-2,00,000 │  card    │
│  └─────────────┘ └─────────────┘ └─────────────┘           │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐           │
│  │ Total Outstanding│ │ Loan Outstanding│ │ Driver Balance│ │
│  │     ৳5,67,890   │ │    ৳3,00,000   │ │   ৳45,000    │   │
│  └─────────────┘ └─────────────┘ └─────────────┘           │
├────────────────────────────────────────────────────────────┤
│  VAN SUMMARY CARDS (active vans + sold/retired with        │
│  activity, horizontal scroll if needed)                     │
│  ┌──────────────────────────────────────────────────────┐  │
│  │  🚐 WB-1234  |  Profit: ৳1,20,000  |  Van net cash:   │  │
│  │  Trips: 24  |  Expenses: ৳80,000  |  ৳-50,000         │  │
│  │  [Expiry: 🔴 Ins 5d]  [Tap → Vehicle Detail]          │  │
│  └──────────────────────────────────────────────────────┘  │
│  (repeat for each van)                                     │
│  Cash not attached to a live van: ৳X                       │
│  (localized caption: opening cash + driver salary/         │
│   advances/loans − repayments + cash not on a live van)    │
├────────────────────────────────────────────────────────────┤
│  QUICK ACTIONS (FAB menu, bottom right)                    │
│  [+ Trip] [+ Expense] [+ Fuel] [💰 Receive Payment]        │
└────────────────────────────────────────────────────────────┘
```

### Visual Distinction: Profit vs Cash
| Metric | Card Style | Label | Colour |
|--------|------------|-------|--------|
| **Profit** | Filled, elevated | "লাভ (Profit)" | Green (success) |
| **Cash Balance** | Outlined, distinct border | "নগদ ব্যালেন্স (Cash)" | Blue (info) |
| **Loss / Negative Cash** | Same style, red text | "নষ্ট / ঋণাত্মক" | Red (error) |

**Tap Targets:** All cards ≥ 56dp height, FAB 56dp, bottom nav items 56dp.

---

## 4. Screen-by-Screen Layout at 360dp

### 4.1 List Screens (Trips, Expenses, Fuel, Customers, Drivers, Vehicles)
- **App Bar:** Title + Filter (date range) + Search + Sort
- **Content:** ListView with cards (16dp margins, 8dp spacing)
- **Empty State:** Illustration + "No trips yet. Add your first trip." + Primary button "Add Trip"
- **Loading:** Skeleton cards (shimmer)
- **Error:** Banner + "Retry" button
- **Swipe Actions:** View (tap), Edit (swipe left), Delete (swipe right → confirm)

### 4.2 Detail Screens (Trip, Expense, Fuel, Customer, Driver, Vehicle)
- **App Bar:** Title + Edit + Delete (soft) + Audit Log
- **Content:** Sectioned card layout (Info, Payments, Expenses, Profit)
- **Primary Action:** Contextual (e.g., "Receive Payment" on Trip with outstanding)

### 4.3 Forms (Add/Edit)
- **Layout:** Single column, 16dp margins, 16dp field spacing
- **Keyboard Types:**
  - Money: `TextInputType.numberWithOptions(decimal: true)` + custom Bengali digit support
  - Odometer/Litres: `TextInputType.number`
  - Text: `TextInputType.text`
- **Taka Prefix:** "৳" label inside field (start), not editable
- **Auto-Calculated Read-Only:** Outstanding fare, Total cost (fuel), Consumption
- **Date Picker:** Material DatePicker, default today, Bengali calendar view in bn locale
- **Pickers (Vehicle/Driver/Customer):** Bottom sheet with search + "Quick Add" at top
- **Inline Validation:** Red text below field, shows on blur/submit
- **Save/Cancel:** Bottom sticky bar (SafeArea), Save=Primary (56dp), Cancel=Secondary
- **Unsaved Changes Guard:** Back press → "Discard changes?" dialog

### 4.4 Reports
- **Header:** Report title, Date Range Picker, Vehicle Filter (All/One), Language indicator
- **Table:** Horizontal scroll if needed, sticky header row, Bengali/English headers
- **Totals Row:** Bold, bottom, sticky on scroll
- **Export Buttons:** Excel / PDF (primary/secondary) at bottom
- **Empty State:** "No data for selected period"

---

## 5. Forms — Detailed Spec

| Field | Keyboard | Prefix | Validation | Read-Only Auto-Calc |
|-------|----------|--------|------------|---------------------|
| Agreed Fare | Numeric (bn/en digits) | ৳ | > 0, max 99,99,999 | — |
| Advance | Numeric | ৳ | ≤ Fare (warning) | Outstanding = Fare - Advance |
| Litres | Numeric (1 dec) | — | > 0 | — |
| Rate/Litre | Numeric | ৳ | > 0 | Total = Litres × Rate |
| Total (Fuel) | Numeric | ৳ | > 0 | Auto, editable |
| Odometer | Numeric | — | ≥ last odometer (per vehicle) | — |
| Expense Amount | Numeric | ৳ | > 0 | — |
| Payment Amount | Numeric | ৳ | > 0, ≤ Outstanding (warning) | — |

**Date Picker:** Default today, shows Bengali month names in bn locale.

**Quick-Add in Pickers:** "New Customer" / "New Driver" / "New Vehicle" at top of picker sheet → opens mini-form → returns selected.

---

## 6. Confirmation & Safety UX

| Action | Confirmation Text (Bengali) | Style |
|--------|------------------------------|-------|
| Delete Trip | "এই ট্রিপটি মুছে ফেলবেন? এটি সফ্ট ডিলিট হবে, অডিট লগে থাকবে।" | Dialog, Red "Delete" |
| Delete Expense | "এই খরচটি মুছে ফেলবেন? সংশ্লিষ্ট ফুয়েল রেকর্ডও মুছে যাবে।" | Dialog |
| Restore Backup | "⚠️ এটি আপনার সব ডেটা প্রতিস্থাপন করবে। বর্তমান ডেটার ব্যাকআপ তৈরি হবে।" | 2-step, Red "Restore" |
| Discard Form | "বদলাবাদি সংরক্ষণ করা হয়নি। বাতিল করবেন?" | Dialog |
| App Lock Enable | "অ্যাপ লক চালু করবেন? পিন/বায়োমেট্রিক দরকার হবে।" | Toggle + Dialog |

**Audit History Viewer:** On every financial record detail → "Audit Log" button → bottom sheet with timeline: Field, Old Value, New Value, Time, Action.

---

## 7. Charts & Summary Cards

| Chart | Type (fl_chart) | Data | Colours (Colour-Blind Safe) |
|-------|-----------------|------|------------------------------|
| Income vs Expense by Day | BarChart (grouped) | Daily revenue vs expense (30 days) | Revenue: #2E7D32 (Green), Expense: #C62828 (Red) |
| Expense by Category | PieChart | Monthly expenses by category | 8 distinct hues (Okabe-Ito palette) |
| Per-Van Profit | BarChart | Monthly profit per van (6 months) | Van 1: #1565C0, Van 2: #2E7D32, Van 3: #EF6C00 |
| Cash Flow | LineChart | Daily cash balance (30 days) | Positive: #2E7D32, Negative: #C62828 |

**Labels:** All in active language (bn/en), Bengali digits in bn.
**Empty State:** "No data for this period" + illustration.

---

## 8. Design Tokens (Flutter ThemeData Spec)

### Colour Scheme (Light Theme)

| Role | Hex | Usage | Contrast (AA) |
|------|-----|-------|---------------|
| Primary | #1B5E20 (Deep Green) | Primary buttons, FAB, active tab | 4.5:1 on white |
| Primary Container | #E8F5E9 | Primary button pressed, chips selected | — |
| Secondary | #0D47A1 (Deep Blue) | Cash cards, secondary actions | 4.5:1 on white |
| Secondary Container | #E3F2FD | Cash card background | — |
| Tertiary | #E65100 (Deep Orange) | Warnings, expiry amber | 4.5:1 on white |
| Error | #C62828 | Errors, destructive actions | 4.5:1 on white |
| Error Container | #FDEDEC | Error field background | — |
| Surface | #FFFFFF | Cards, sheets, dialogs | — |
| Surface Variant | #F5F5F5 | Input fields, dividers | — |
| Outline | #BDBDBD | Input borders, dividers | — |
| On Primary | #FFFFFF | Text on primary | — |
| On Surface | #1A1A1A | Primary text | — |
| On Surface Variant | #4A4A4A | Secondary text, hints | — |
| Success | #2E7D32 | Profit, positive numbers | — |
| Warning | #EF6C00 | Expiry 7-30 days, advance warning | — |
| Danger | #C62828 | Expiry ≤7 days, negative cash | — |

### Dark Theme (Full Implementation)

| Role | Hex |
|------|-----|
| Primary | #81C784 |
| Primary Container | #1B5E20 |
| Secondary | #90CAF9 |
| Secondary Container | #0D47A1 |
| Tertiary | #FFB74D |
| Error | #EF9A9A |
| Surface | #1E1E1E |
| Surface Variant | #2C2C2C |
| Outline | #757575 |
| On Primary | #000000 |
| On Surface | #FFFFFF |
| On Surface Variant | #B0B0B0 |
| Success | #A5D6A7 |
| Warning | #FFB74D |
| Danger | #EF9A9A |

**All components (cards, buttons, inputs, chips, dialogs, bottom sheets, nav bar, FAB, snackbars, tooltips) must have explicit dark theme colours.** No hardcoded colours.

### Type Scale

| Style | Font (bn) | Font (en) | Size | Weight | Line Height (bn) | Line Height (en) |
|-------|-----------|-----------|------|--------|------------------|------------------|
| Display Large | Noto Sans Bengali | Roboto | 57sp | Regular | 1.6 | 1.4 |
| Display Medium | Noto Sans Bengali | Roboto | 45sp | Regular | 1.6 | 1.4 |
| Display Small | Noto Sans Bengali | Roboto | 36sp | Regular | 1.6 | 1.4 |
| Headline Large | Noto Sans Bengali | Roboto | 32sp | Medium | 1.5 | 1.4 |
| Headline Medium | Noto Sans Bengali | Roboto | 28sp | Medium | 1.5 | 1.4 |
| Headline Small | Noto Sans Bengali | Roboto | 24sp | Medium | 1.5 | 1.4 |
| Title Large | Noto Sans Bengali | Roboto | 22sp | Medium | 1.5 | 1.4 |
| Title Medium | Noto Sans Bengali | Roboto | 16sp | Medium | 1.5 | 1.4 |
| Title Small | Noto Sans Bengali | Roboto | 14sp | Medium | 1.5 | 1.4 |
| Body Large | Noto Sans Bengali | Roboto | 16sp | Regular | 1.6 | 1.4 |
| Body Medium | Noto Sans Bengali | Roboto | 14sp | Regular | 1.6 | 1.4 |
| Body Small | Noto Sans Bengali | Roboto | 12sp | Regular | 1.6 | 1.4 |
| Label Large | Noto Sans Bengali | Roboto | 14sp | Medium | 1.5 | 1.4 |
| Label Medium | Noto Sans Bengali | Roboto | 12sp | Medium | 1.5 | 1.4 |
| Label Small | Noto Sans Bengali | Roboto | 11sp | Medium | 1.5 | 1.4 |

**Bengali Tuning:** `height: 1.6`, `letterSpacing: 0`, `fontFamilyFallback: ['Noto Sans Bengali']`  
**Conjuncts Test:** "ক্ষ", "স্ত", "দ্ধ", "ত্র", "শ্র" — must not clip at 1.3 font scale.

### Spacing Scale (4dp base)
- 4, 8, 12, 16, 20, 24, 28, 32, 40, 48, 56, 64, 72, 80, 96

### Radius
- Small: 8dp (chips, inputs)
- Medium: 12dp (cards, buttons)
- Large: 16dp (dialogs, bottom sheets)
- Full: 9999dp (pills, FAB)

### Elevation
- Level 0: 0dp (surface)
- Level 1: 1dp (cards)
- Level 2: 3dp (raised buttons, FAB resting)
- Level 3: 6dp (FAB pressed, bottom sheets)
- Level 4: 8dp (dialogs, modals)

### Button Sizes
- Primary: Min 56dp height, 16dp horizontal padding
- Secondary: Min 48dp height
- Icon Button: 48×48dp touch target
- FAB: 56×56dp (standard), 72×72dp (extended)

---

## 9. Bangla Typography

- **Font:** Noto Sans Bengali (Regular, Medium, Bold) — bundled as assets in `assets/fonts/`
- **pubspec.yaml:** Declare under `fonts:` with `asset:` paths
- **ThemeData:** `fontFamily: 'NotoSansBengali'` for `bn` locale, `fontFamily: 'Roboto'` for `en`
- **Line Height:** Bengali 1.6, Latin 1.4 (via `TextStyle.height`)
- **Letter Spacing:** 0 for Bengali, default for Latin
- **Conjuncts:** Test "ক্ষমতা", "স্থান", "দ্ধন", "ত্রিশ", "শ্রেণি" at font scale 1.3 — no clipping
- **Fallback:** System font if asset fails (should not happen)

---

## 10. Text Expansion Plan (Bengali)

| Element | Strategy |
|---------|----------|
| Bottom Nav Labels | Max 2 lines, `maxLines: 2`, `overflow: TextOverflow.ellipsis`, min width 72dp |
| Tab Labels (Reports) | Horizontal scroll if >4 tabs, `TabBar(isScrollable: true)` |
| Button Text | `Flexible` + `FittedBox` for long labels, min width 120dp |
| Table Headers | `TextOverflow.ellipsis`, min column width 80dp, horizontal scroll |
| Card Titles | `maxLines: 2`, wrap, no fixed height |
| Dialog Titles | `maxLines: 2`, wrap |
| Form Labels | Above field (not inline), wrap allowed |
| Snackbar | `maxLines: 3`, action button on new line if needed |

**Rule:** No fixed heights on any container holding text. Use `IntrinsicHeight`/`IntrinsicWidth` where needed.

---

## 11. Components Catalogue

| Component | Variants | States |
|-----------|----------|--------|
| Primary Button | Filled, Filled Tonal, Extended FAB | Enabled, Hover, Focus, Pressed, Disabled, Loading |
| Secondary Button | Outlined, Text | Enabled, Hover, Focus, Pressed, Disabled |
| Summary Card | Figure (3×3), Van Card, Report Total | Default, Positive (green), Negative (red), Warning (amber) |
| List Tile | Standard, Leading Icon, Trailing Badge, Swipe Actions | Default, Pressed, Selected, Disabled |
| Money Text | Positive, Negative, Neutral, Large (dashboard) | — |
| Input Field | Standard, With Prefix (৳), With Suffix, Read-Only | Empty, Filled, Focused, Error, Disabled |
| Dropdown / Picker | Bottom Sheet, Menu, Chips | Closed, Open, Selected, Disabled |
| Chip Filter | Single Select, Multi Select, Category | Default, Selected, Disabled |
| Date Range Picker | Material DateRangePicker (custom Bengali locale) | — |
| Bottom Sheet | Standard, Modal, Draggable | Closed, Half-Open, Full-Open |
| Dialog | Alert, Confirmation, Form | Open, Closing |
| Snackbar | Success, Error, Warning, Info | Showing, Dismissing |
| Empty State | Illustration + Title + Description + Action | — |
| Badge | Expiry (Green/Amber/Red), Count, Status | — |
| Progress/Loading | Linear, Circular, Skeleton | — |
| Divider | Full, Inset | — |
| Tooltip | Standard, Rich | — |

---

## 12. Microcopy — Bengali Glossary (25 Key Terms)

| English | Bengali | Context |
|---------|---------|---------|
| Income / Revenue | আয় | P&L, Dashboard |
| Expense | ব্যয় | P&L, Expenses |
| Profit | লাভ | Dashboard, P&L |
| Loss | নষ্ট | Dashboard, P&L |
| Cash / Cash Balance | নগদ / নগদ ব্যালেন্স | Dashboard, Cash Flow |
| Outstanding / Receivable | বকেয়া | Customer, Trip |
| Advance | অগ্রিম | Trip, Driver |
| Installment | কিস্তি | Loan |
| Principal | মূলধন | Loan |
| Interest | সুদ | Loan, P&L |
| Odometer | ওডোমিটার | Trip, Fuel |
| Fuel | ইন্ধন | Fuel, Expense |
| Consumption | খরচ / মাইলেজ | Fuel Report |
| Trip | ট্রিপ | Trips |
| Customer | গ্রাহক | Customers |
| Driver | ড্রাইভার | Drivers |
| Vehicle | গাড়ি | Vehicles |
| Insurance | বীমা | Vehicle, Expiry |
| Fitness | ফিটনেস | Vehicle, Expiry |
| Tax Token | ট্যাক্স টোকেন | Vehicle, Expiry |
| Backup | ব্যাকআপ | Backup |
| Restore | রিস্টোর | Backup |
| Export | এক্সপোর্ট | Reports |
| Settings | সেটিংস | Settings |
| Language | ভাষা | Settings, App Bar |

**Tone:** Simple, respectful ("আপনি"), everyday words. Avoid formal accounting jargon (e.g., use "বকেয়া" not "প্রাপ্য রাশি").

---

## 13. Accessibility

- **Contrast:** All text ≥ 4.5:1 (AA) on background in both themes
- **Focus Order:** Logical top-to-bottom, left-to-right; `FocusTraversalGroup` on forms
- **TalkBack Labels:** All interactive elements have `semanticsLabel` in Bengali
  - e.g., "ট্রিপ যোগ করুন" for Add Trip FAB, "বাংলা ভাষা নির্বাচন করুন" for language toggle
- **No Colour-Only Meaning:** Profit/Loss also show "+" / "−" prefix and "লাভ" / "নষ্ট" label
- **Reduced Motion:** Respect `MediaQuery.disableAnimations` — no non-essential animations
- **Touch Targets:** Minimum 48dp (prefer 56dp for primary)
- **Font Scale:** Tested at 1.3 — no clipping, no overflow, all touch targets maintained

---

## 14. Expiry & Alert Design

### In-App Badges (Must)
| Location | Trigger | Visual |
|----------|---------|--------|
| Home Dashboard (strip) | Any vehicle expiry ≤30 days | Horizontal scroll chips: 🔴 ≤7d, 🟡 8-30d, 🟢 >30d |
| Vehicle Card (Home) | That vehicle's expiry | Small badge on card corner |
| Vehicle Detail | All 3 expiries | Row with icon, date, days left, coloured badge |
| Vehicles List | Any expiry ≤30d | Badge on list tile trailing |

### Local Notifications (Could — Off by Default)
- **Channels:** "Expiry Alerts" (low priority), "Backup Reminder" (low)
- **Schedule:** 30 days, 7 days, 0 days (expiry day) at 10:00 AM
- **Content:** "গাড়ি WB-1234-এর বীমা ৫ দিনে মেয়াদোত্তীর্ণ হবে।" (Vehicle WB-1234 insurance expires in 5 days.)
- **Action:** Tap → opens Vehicle Detail
- **Permission:** Requested when user enables in Settings

---

## 15. "Wow" Detail (Cheap to Build)

**One-Tap "Today's Trip" Quick Add** on Home:
- Long-press FAB → shows "Add Today's Trip" with pre-filled: Date=today, Vehicle=last used, Driver=last used
- One tap → opens Add Trip with defaults → user only enters Customer + Fare + Advance
- Saves 5-10 seconds per trip entry

**Plain-Language Profit Explanation** under Vehicle P&L:
- "এই মাসে আপনি ৳১৮,০০০ আয় করেছেন এবং ৳২০,৫০০ খরচ করেছেন। লাভ: ৳-২,৫০০ (নষ্ট)। কিন্তু নগদ ব্যালেন্স ৳-৪,৫০০ কারণ ৭,০০০ টাকা এখনো বাকি এবং ৫,০০০ টাকা লোনের মূলধন দিয়েছেন।"
- Generated dynamically from the numbers — helps non-accountant owner understand *why* profit ≠ cash.

---

## 16. Implementation Notes for Developers

- **Theme Switching:** `ThemeMode` provider (Riverpod), persists to `SharedPreferences`, applies instantly via `MaterialApp.themeMode`
- **Language Switching:** `Locale` provider, persists, `AppLocalizations` + `formatters.dart` for numbers/dates
- **Responsive:** `LayoutBuilder` + `MediaQuery` for 360dp min width; `ConstrainedBox` for max width on tablets
- **Font Scale:** Wrap `MaterialApp` with `MediaQuery.clampTextScaleFactor(max: 1.3)` or handle in `TextStyle`
- **RTL:** Not needed (Bengali is LTR)
- **Assets:** Fonts in `assets/fonts/`, illustrations in `assets/images/`, backup files in `Downloads/`
- **Photo Storage:** `path_provider` → `getApplicationDocumentsDirectory()` → `receipts/` subfolder; paths stored in DB

---

## 17. Acceptance Checks for Design Implementation

- [ ] Home dashboard shows 9 figures + 3 van cards, profit card visually distinct from cash card
- [ ] Add Trip flow completes in <30 seconds on cold start (measured)
- [ ] All forms: Bengali digits accepted, validation messages in Bengali, date picker shows Bengali months
- [ ] Dark theme: every screen, dialog, bottom sheet, snackbar, chip, button renders correctly
- [ ] Font scale 1.3: no clipped text, no overflow, all touch targets ≥48dp
- [ ] Language toggle: instant, persists, keeps unsaved form input
- [ ] Expiry badges: red ≤7d, amber 8-30d, green >30d on Home strip, Vehicle card, Vehicle list
- [ ] Charts: render in both themes, labels localized, colour-blind safe palette
- [ ] Backup/Restore: 2-step confirmation, pre-restore snapshot, success toast with path
- [ ] Audit Log: accessible from every financial record detail, shows field-level changes

---

**Next Step:** This design brief is ready for implementation. Proceed to `04-i18n-spec.md` → `docs/I18N_SPEC.md` + `lib/core/formatters.dart` + `lib/core/money.dart` + unit tests + `scripts/check_i18n.dart`.
