# I18N Spec: Amar Transport Hisab

## Languages
- `bn` (বাংলা, **DEFAULT** and template language)
- `en` (English)

**Initial language order:**
1. Saved choice (`SharedPreferences` key `locale`)
2. `bn` (Bengali) — do NOT follow phone language automatically

---

## Files and Tooling

| File | Purpose |
|------|---------|
| `lib/l10n/app_bn.arb` | Template ARB (source of truth) |
| `lib/l10n/app_en.arb` | English translations |
| `l10n.yaml` | Flutter gen-l10n config |
| `lib/l10n/app_localizations.dart` | Generated (do not edit) |
| `lib/core/formatters.dart` | **Single source** for all number/date/currency formatting |
| `lib/core/money.dart` | `Money` class (integer paisa) |
| `scripts/check_i18n.dart` | ARB parity + hardcoded string scanner |

### l10n.yaml
```yaml
arb-dir: lib/l10n
template-arb-file: app_bn.arb
output-localization-file: app_localizations.dart
output-class: AppLocalizations
nullable-getter: false
```

### ARB Key Rules
- Every key has `@key` description with typed placeholders: `{count}`, `{name}`, `{amount}`, `{date}`
- **Money and dates are NOT passed as pre-formatted placeholders** by UI code — they go through `core/formatters.dart`
- Category names (Diesel, Toll, ...) stored as stable keys (`diesel`, `toll`) and displayed via l10n
- User-entered text (names, notes) stored as typed, never translated

---

## Public API

### Locale Provider (Riverpod)
```dart
// lib/core/localization/locale_provider.dart
final localeProvider = StateNotifierProvider<LocaleNotifier, Locale>((ref) => LocaleNotifier());

class LocaleNotifier extends StateNotifier<Locale> {
  LocaleNotifier() : super(const Locale('bn')) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('locale') ?? 'bn';
    state = Locale(code);
  }

  Future<void> setLocale(Locale locale) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('locale', locale.languageCode);
    state = locale;
  }
}
```

### Extension for Easy Access
```dart
// lib/core/localization/context_ext.dart
extension LocalizationContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;
}
```

### Formatters (lib/core/formatters.dart) — **ONLY place digits/grouping decided**

| Function | Signature | Behaviour |
|----------|-----------|-----------|
| `formatMoney` | `String formatMoney(Money m, {bool symbol = true, BuildContext? context})` | BDT with lakh/crore grouping. **bn**: `১২,৩৪,৫৬৭ ৳` (symbol after). **en**: `৳12,34,567` (symbol before). Negative: leading minus + label where used. |
| `formatNumber` | `String formatNumber(num n, {int? decimals})` | Grouping only, no symbol. bn: Bengali digits. en: Latin digits. |
| `formatLitres` | `String formatLitres(double litres)` | 1 decimal, grouped. bn: `১২.৩ লি` en: `12.3 L` |
| `formatKm` | `String formatKm(int km)` | Grouped. bn: `১,২৩,৪৫৬ কিমি` en: `1,23,456 km` |
| `formatPercent` | `String formatPercent(double p)` | 1 decimal + `%`. bn: `১২.৫%` en: `12.5%` |
| `formatDate` | `String formatDate(DateTime d, {bool short = false})` | bn: `২২ অক্টোবর ২০২৬` / `২২ অক্টো` en: `22 Oct 2026` / `22 Oct` |
| `formatMonth` | `String formatMonth(DateTime d)` | bn: `অক্টোবর ২০২৬` en: `Oct 2026` |
| `formatDateRange` | `String formatDateRange(DateTime start, DateTime end)` | bn: `২২ অক্টোবর – ২৮ অক্টোবর ২০২৬` en: `22–28 Oct 2026` |
| `parseMoneyInput` | `Result<Money, String> parseMoneyInput(String s)` | Accepts Bengali **AND** Latin digits, commas, decimal point (`.`). Returns `Money` (paisa) or validation error. Rejects >2 decimals. |

### Digit Conversion Helpers (unit-tested)
```dart
String toBnDigits(String s)  // 0-9 → ০-৯
String toEnDigits(String s)  // ০-৯ → 0-9
```

---

## UI Contract

1. **All user-visible text** uses `context.l10n.*`: labels, hints, errors, dialogs, snackbars, empty states, chart titles/axis labels, notification text, report headers.
2. **Reports (PDF/Excel):** Headers/footers use active language. PDF embeds Noto Sans Bengali. Excel cell values stay numeric (not text) with number format; labels follow language.
3. **Category keys:** Stored as `diesel`, `toll`, `repair`, `maintenance`, `insurance`, `fitness`, `tax_token`, `other`. Displayed via `context.l10n.category_diesel` etc.
4. **Language toggle:** Settings screen **AND** quick toggle in Home app bar. Switching is instant, keeps navigation and unsaved form input, persists.
5. **Number input fields:** Use `parseMoneyInput` for validation + formatting on blur.

---

## Rules

1. **Zero hardcoded user-visible strings** in Dart outside ARB files. Allowed exceptions marked `// i18n-ignore` (e.g., debug logs).
2. **Identical key sets and identical placeholders** in both ARB files.
3. **No sentence building by string concatenation** — use placeholders (word order differs in Bengali).
4. **Plurals/gender:** Avoid count-dependent grammar; if needed use ICU `{count, plural, ...}` carefully in Bengali.
5. **Natural Bengali, not word-for-word.** Use glossary from `docs/DESIGN.md`. Flag uncertain strings with `"@key": {"description": "REVIEW: ..."}`.
6. **Dates are Gregorian** (Bengali calendar out of scope).
7. **Layout survives Bengali text length and system font scale 1.3** with no clipping or overflow.

---

## Acceptance Tests

- [ ] Default first launch is Bengali
- [ ] Toggle to English: every visible word is English (except user-entered data); toggle back: no stale text
- [ ] Restart: language remembered
- [ ] `formatMoney` and `parseMoneyInput` pass unit tests:
  - Values: 0, 5, 999, 1000, 12345, 1234567, 12345678
  - Grouping: `1,000` / `12,345` / `12,34,567` / `1,23,45,678`
  - Negatives, paisa (`.50`), Bengali-digit input, invalid input
- [ ] Bengali PDF export shows all conjuncts correctly (ক্ষ, স্ত, দ্ধ) and Bengali digits
- [ ] Charts and report headers are localized
- [ ] `dart run scripts/check_i18n.dart` exits 0
- [ ] No clipped text at 360dp width with Bengali and font scale 1.3

---

## ARB Key Inventory (Initial Set for M0)

### App Bar & Navigation
| Key | Bengali | English | Placeholders |
|-----|---------|---------|--------------|
| `appTitle` | আমার ট্রান্সপোর্ট হিসাব | Amar Transport Hisab | — |
| `homeTab` | হোম | Home | — |
| `tripsTab` | ট্রিপ | Trips | — |
| `moneyTab` | খরচ | Money | — |
| `moreTab` | আরও | More | — |
| `languageToggle` | ভাষা | Language | — |
| `themeToggle` | থিম | Theme | — |

### Common Actions
| Key | Bengali | English |
|-----|---------|---------|
| `save` | সংরক্ষণ | Save |
| `cancel` | বাতিল | Cancel |
| `delete` | মুছুন | Delete |
| `edit` | সম্পাদনা | Edit |
| `add` | যোগ করুন | Add |
| `search` | খুঁজুন | Search |
| `filter` | ফিল্টার | Filter |
| `export` | এক্সপোর্ট | Export |
| `backup` | ব্যাকআপ | Backup |
| `restore` | রিস্টোর | Restore |
| `confirm` | নিশ্চিত করুন | Confirm |
| `discard` | বাতিল করুন | Discard |

### Validation & Errors
| Key | Bengali | English | Placeholders |
|-----|---------|---------|--------------|
| `errorRequired` | এই ফিল্ডটি আবশ্যক | This field is required | — |
| `errorPositiveAmount` | পরিমাণ ০-র চেয়ে বড় হতে হবে | Amount must be greater than 0 | — |
| `errorAdvanceExceedsFare` | অগ্রিম ফেয়ারের চেয়ে বেশি হতে পারে না | Advance cannot exceed fare | — |
| `errorOdometerDecreased` | ওডোমিটার কমতে পারবে না | Odometer cannot decrease | — |
| `errorInvalidNumber` | সঠিক সংখ্যা লিখুন | Enter a valid number | — |
| `errorMaxTwoDecimals` | দশমিকের পর সর্বোচ্চ ২ অঙ্ক | Maximum 2 decimal places | — |

### Money & Numbers (via formatters, not ARB)
- No ARB keys for formatted money — always use `formatMoney(money, context: context)`

### Date & Time
| Key | Bengali | English |
|-----|---------|---------|
| `today` | আজ | Today |
| `yesterday` | গতকাল | Yesterday |
| `thisMonth` | এই মাস | This Month |
| `lastMonth` | গত মাস | Last Month |

### Forms — Add Trip
| Key | Bengali | English | Placeholders |
|-----|---------|---------|--------------|
| `addTripTitle` | নতুন ট্রিপ | New Trip |
| `customerLabel` | গ্রাহক | Customer |
| `vehicleLabel` | গাড়ি | Vehicle |
| `driverLabel` | ড্রাইভার | Driver |
| `dateLabel` | তারিখ | Date |
| `fareLabel` | ফেয়ার | Fare |
| `advanceLabel` | অগ্রিম | Advance |
| `startOdoLabel` | শুরুর ওডোমিটার | Start Odometer |
| `endOdoLabel` | শেষের ওডোমিটার | End Odometer |
| `outstandingLabel` | বকেয়া | Outstanding |
| `outstandingValue` | {amount} | {amount} | `{amount}` |

### Forms — Expense / Fuel
| Key | Bengali | English |
|-----|---------|---------|
| `addExpenseTitle` | নতুন খরচ | New Expense |
| `addFuelTitle` | নতুন ইন্ধন | New Fuel |
| `categoryLabel` | ক্যাটাগরি | Category |
| `amountLabel` | পরিমাণ | Amount |
| `litresLabel` | লিটার | Litres |
| `rateLabel` | হার (প্রতি লিটার) | Rate (per litre) |
| `totalLabel` | মোট | Total |
| `odometerLabel` | ওডোমিটার | Odometer |
| `tripLabel` | ট্রিপ (ঐচ্ছিক) | Trip (optional) |
| `noteLabel` | নোট | Note |
| `receiptPhotoLabel` | রসিদের ছবি | Receipt Photo |
| `category_diesel` | ডিজেল | Diesel |
| `category_toll` | টোল | Toll |
| `category_repair` | মেরামত | Repair |
| `category_maintenance` | রক্ষণাবেক্ষণ | Maintenance |
| `category_insurance` | বীমা | Insurance |
| `category_fitness` | ফিটনেস | Fitness |
| `category_tax_token` | ট্যাক্স টোকেন | Tax Token |
| `category_other` | অন্যান্য | Other |

### Dashboard Figures
| Key | Bengali | English |
|-----|---------|---------|
| `totalRevenue` | মোট আয় | Total Revenue |
| `totalExpense` | মোট ব্যয় | Total Expense |
| `profit` | লাভ | Profit |
| `loss` | নষ্ট | Loss |
| `cashReceived` | নগদ প্রাপ্তি | Cash Received |
| `cashPaid` | নগদ প্রদান | Cash Paid |
| `cashBalance` | নগদ ব্যালেন্স | Cash Balance |
| `totalOutstanding` | মোট বকেয়া | Total Outstanding |
| `loanOutstanding` | লোনের বকেয়া | Loan Outstanding |
| `driverBalance` | ড্রাইভার ব্যালেন্স | Driver Balance |

### Van Card
| Key | Bengali | English | Placeholders |
|-----|---------|---------|--------------|
| `vanCardTitle` | গাড়ি {regNo} | Vehicle {regNo} | `{regNo}` |
| `vanTrips` | ট্রিপ: {count} | Trips: {count} | `{count}` |
| `vanProfit` | লাভ: {amount} | Profit: {amount} | `{amount}` |
| `vanCash` | নগদ: {amount} | Cash: {amount} | `{amount}` |
| `vanOutstanding` | বকেয়া: {amount} | Outstanding: {amount} | `{amount}` |
| `expiryInsurance` | বীমা: {days} দিন | Insurance: {days} days | `{days}` |
| `expiryFitness` | ফিটনেস: {days} দিন | Fitness: {days} days | `{days}` |
| `expiryTax` | ট্যাক্স: {days} দিন | Tax: {days} days | `{days}` |

### Reports
| Key | Bengali | English |
|-----|---------|---------|
| `reportTripRegister` | ট্রিপ রেজিস্টার | Trip Register |
| `reportCustomerLedger` | গ্রাহক লেজার | Customer Ledger |
| `reportDriverLedger` | ড্রাইভার লেজার | Driver Ledger |
| `reportExpenseRegister` | খরচ রেজিস্টার | Expense Register |
| `reportFuelRegister` | ইন্ধন রেজিস্টার | Fuel Register |
| `reportVehiclePL` | গাড়ির লাভ-নষ্ট | Vehicle P&L |
| `reportCashFlow` | নগদ প্রবাহ | Cash Flow |
| `reportLoanSchedule` | লোন শিডিউল | Loan Schedule |
| `reportExpiryAlerts` | মেয়াদোত্তীর্ণ সতর্কতা | Expiry Alerts |
| `dateRangeLabel` | তারিখ পরিসর | Date Range |
| `vehicleFilterLabel` | গাড়ি ফিল্টার | Vehicle Filter |
| `allVehicles` | সব গাড়ি | All Vehicles |
| `exportExcel` | এক্সেল এক্সপোর্ট | Export Excel |
| `exportPdf` | পিডিএফ এক্সপোর্ট | Export PDF |

### Settings
| Key | Bengali | English |
|-----|---------|---------|
| `settingsTitle` | সেটিংস | Settings |
| `languageLabel` | ভাষা | Language |
| `themeLabel` | থিম | Theme |
| `themeLight` | লাইট | Light |
| `themeDark` | ডার্ক | Dark |
| `themeSystem` | সিস্টেম | System |
| `appLockLabel` | অ্যাপ লক | App Lock |
| `appLockDesc` | পিন বা বায়োমেট্রিক দিয়ে অ্যাপ লক করুন | Lock app with PIN or biometric |
| `notificationsLabel` | মেয়াদোত্তীর্ণ সতর্কতা | Expiry Notifications |
| `notificationsDesc` | বীমা, ফিটনেস, ট্যাক্সের মেয়াদোত্তীর্ণের সতর্কতা পান | Get alerts for insurance, fitness, tax expiry |
| `cloudBackupLabel` | ক্লাউড ব্যাকআপ | Cloud Backup |
| `cloudBackupDesc` | Drive, ইমেইল বা অন্য অ্যাপে এনক্রিপ্ট না করা ব্যাকআপ ফাইল শেয়ার করুন | Share an unencrypted backup file via Drive, email, or another app |
| `openingBalancesLabel` | ওপেনিং ব্যালেন্স | Opening Balances |
| `openingCashLabel` | ওপেনিং নগদ | Opening Cash |
| `customerOpeningLabel` | গ্রাহকের ওপেনিং ব্যালেন্স | Customer Opening Balance |
| `driverOpeningLabel` | ড্রাইভারের ওপেনিং ব্যালেন্স | Driver Opening Balance |

### Backup/Restore
| Key | Bengali | English | Placeholders |
|-----|---------|---------|--------------|
| `backupTitle` | লোকাল ব্যাকআপ | Local Backup |
| `createBackup` | ব্যাকআপ তৈরি করুন | Create Backup |
| `backupSuccess` | ব্যাকআপ সফল: {path} | Backup successful: {path} | `{path}` |
| `restoreTitle` | রিস্টোর | Restore |
| `selectBackupFile` | ব্যাকআপ ফাইল বেছে নিন | Select backup file |
| `restorePreview` | প্রিভিউ: {count} রেকর্ড, {date} | Preview: {count} records, {date} | `{count}`, `{date}` |
| `restoreConfirm` | ⚠️ এটি আপনার সব ডেটা প্রতিস্থাপন করবে। বর্তমান ডেটার ব্যাকআপ তৈরি হবে। | ⚠️ This will replace ALL your data. A backup of current data will be created first. |
| `restoreButton` | আমি বুঝলাম, রিস্টোর করুন | I understand, Restore |
| `restoreSuccess` | রিস্টোর সফল। অ্যাপ রিস্টার্ট হবে। | Restore successful. App will restart. |

### Audit Log
| Key | Bengali | English | Placeholders |
|-----|---------|---------|--------------|
| `auditLogTitle` | অডিট লগ | Audit Log |
| `auditField` | ফিল্ড | Field |
| `auditOldValue` | পুরনো মান | Old Value |
| `auditNewValue` | নতুন মান | New Value |
| `auditAction` | অ্যাকশন | Action |
| `auditTime` | সময় | Time |
| `actionInsert` | যোগ | Insert |
| `actionUpdate` | আপডেট | Update |
| `actionDelete` | মুছে ফেলা | Delete |

### Expiry Badges
| Key | Bengali | English |
|-----|---------|---------|
| `expiryExpired` | মেয়াদোত্তীর্ণ | Expired |
| `expiryDaysLeft` | {days} দিন বাকি | {days} days left | `{days}` |
| `expiryToday` | আজ মেয়াদোত্তীর্ণ | Expires today |

---

## Gate

**Do not start 05 (implementation plan) until:**
- Bengali and English toggling works on the skeleton app
- `formatMoney` / `parseMoneyInput` unit tests pass
- `dart run scripts/check_i18n.dart` exits 0