# Amar Transport Hisab (আমার ট্রান্সপোর্ট হিসাব) 🚚📊

[![Flutter](https://img.shields.io/badge/Flutter-3.24.4-02569B?logo=flutter)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Version](https://img.shields.io/badge/Version-1.6.0%2B31-blue.svg)](docs/RELEASE.md)
[![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android)](https://developer.android.com)

**Amar Transport Hisab** is an offline-first Android accounting app for a
covered-van owner in Bangladesh. It replaces the paper *খাতা* with a local
SQLite ledger, strict integer-paisa arithmetic, Bengali-first typography, and
per-van Profit & Loss reporting that keeps **profit** and **cash** separate.

Daily entry works without internet. The optional cloud backup/sync path uses a
Supabase project that the owner creates and controls; nothing is uploaded
unless the owner configures it and triggers an action.

---

## 🚀 What's New in 1.6.0+31 (M8 release readiness)

- **Signed release APK:** release builds use a dedicated release keystore.
  `android/app/build.gradle` loads `android/key.properties`, signs release
  builds with it, and fails closed with a clear error if the file is missing.
  Debug builds still use debug signing. Keystore and properties are never
  committed.
- **Real version display:** About and Settings read the installed version and
  build from `package_info_plus` (`1.6.0`, build `31`) through a shared
  localized widget, with Bengali digits and loading/error fallbacks.
- **Truthful docs:** README, install and backup guides, and project docs now
  describe the app as it is: plain JSON backups, no automatic backup, no
  backup encryption/passphrase, optional Supabase sync, and one universal
  signed APK.
- **Audit retention deferred:** D5 remains open; safe retention needs remote
  tombstone/deletion semantics and is not part of this release-stability phase.
- **No schema change** (schema v7), no accounting change, no sync behavior
  change.

See [`CHANGELOG.md`](CHANGELOG.md) for the full history.

---

## 🌟 Key Features (প্রধান সুবিধাসমূহ)

- 🇧🇩 **Bengali-first interface:** Bengali default with an English toggle,
  Bengali numerals, and lakh/crore BDT grouping (`৳ ১২,৩৪,৫৬৭.৮৯`).
- 📴 **Offline-first:** trips, fuel, driver salaries, customer dues, loans and
  audit history live in a local SQLite (Drift) database. No account or internet
  is needed for daily entry.
- 💰 **Exact money:** every amount is stored and calculated as 64-bit integer
  paisa (১ টাকা = ১০০ পয়সা). No `double` money arithmetic.
- 🚛 **Per-van P&L:** monthly and yearly Profit & Loss per vehicle, with
  operating profit, salary, loan interest and net profit shown separately.
- 📊 **Profit ≠ cash:** accrual profit and actual cash are always reported
  separately; loan principal is not an operating expense.
- ⛽ **Fuel register:** diesel litres, rate, total, mileage (km/L) and cost per
  kilometre; a fuel entry creates exactly one linked Diesel expense.
- 👥 **Driver accounts:** monthly salary accrual, salary paid, advances and
  driver loans without double counting.
- 📑 **Customer dues:** advances, later payments, outstanding and overpayment
  credit computed from ledger rows.
- 🏦 **Vehicle loans:** principal and interest split per installment; only
  interest is a finance cost.
- ⚠️ **Document expiry alerts:** insurance, fitness, tax token and route permit
  warnings.
- 🧾 **Receipt photos:** attach a photo to an expense; optional cloud receipt
  upload when cloud sync is configured.
- 📄 **PDF & Excel exports:** statement PDFs with embedded Bengali fonts and
  numeric Excel cells.
- 💾 **Local JSON backup/restore:** manual, validated, with a pre-restore
  snapshot. Backups are plain JSON and are **not encrypted**.
- ☁️ **Optional Supabase backup/sync:** bring your own project for private
  cloud backups, receipt objects and multi-device sync. Manual only; no
  automatic backup.
- 🔐 **Privacy & security:** biometric/PIN app lock, soft deletes, an audit
  trail, and no analytics, ads or bundled secrets.

---

## 🏗️ Architecture & Technology Stack

- **Framework:** Flutter (Android only, minSdk 24)
- **State management:** Riverpod 2.x
- **Database:** Drift on SQLite, local, versioned migrations
- **Navigation:** GoRouter
- **Localization:** Flutter `gen-l10n` with `bn` (template/default) and `en`
- **Money/formatting:** pure Dart accounting module plus Bengali/Latin
  formatters in `lib/core/formatters.dart`
- **Security:** `local_auth` for app lock, `flutter_secure_storage` for
  optional Supabase credentials/session
- **Reporting:** `pdf`, `printing`, `excel`, `fl_chart`
- **Version:** `package_info_plus`

The accounting rules live only in `lib/domain/accounting/` and are covered by
unit tests. UI and DAOs do not re-implement profit, cash or balance formulas.

---

## 📲 Installation

The release artifact is a **universal signed APK**:

```
build/app/outputs/flutter-apk/app-release.apk
```

See [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md) for installing on a phone,
including the required backup/uninstall/restore procedure when moving from a
debug-signed build to the release-signed build. See
[`docs/RELEASE.md`](docs/RELEASE.md) for building, signing and verifying the
APK. There is no published GitHub release for this version unless one is added
later.

### First-run setup

1. Choose Bengali (default) or English.
2. Enter opening cash, customer receivables and driver balances if you are
   migrating mid-business.
3. Add your covered vans and their document expiry dates.
4. Add drivers and monthly salaries.
5. Create a manual backup from **Settings → Local Backup** and share it off the
   phone.

---

## 💾 Backup & Restore (ব্যাকআপ ও রিস্টোর)

Local backup is **manual**:

1. Open **Settings → Local Backup**.
2. Tap **Create Backup**. The app writes
   `AmarTransportHisab_backup_<timestamp>.json` in its documents `backups/`
   folder and opens the system share sheet.
3. Save or share the JSON file to Drive, email, a computer, or another safe
   location.

Restore:

1. Open **Settings → Local Backup → Restore**.
2. Pick the `.json` backup.
3. Review the validated preview and confirm. Restore replaces current data and
   writes a `pre_restore_<timestamp>.json` snapshot first.

Local backups are plain JSON and are **not encrypted**. Receipt photo binaries
are not embedded in the JSON; cloud receipt objects remain in your Supabase
project. See [`docs/BACKUP_GUIDE.md`](docs/BACKUP_GUIDE.md).

### Optional cloud backup (bring your own Supabase)

Daily use needs no account. To use cloud backup/sync, create your own free
Supabase project and open **Settings → Cloud backup → Supabase cloud**:

1. Create a project at supabase.com.
2. Copy its **Project URL** and **publishable** key (or a legacy anon key).
   Never paste a secret / `service_role` key.
3. Tap **Copy setup SQL**, run it in the Supabase SQL Editor, then save the
   URL/key.
4. Create an account and confirm the email if your project requires it.
5. Open **Cloud backups** to upload, list, restore or delete a backup.

Cloud backups are plain JSON in your private Storage bucket
(`backups/<uid>/backup-<timestamp>.json`) and are not client-side encrypted.
Credentials and the auth session are stored in Android Keystore-backed secure
storage. Nothing is uploaded unless you configure the project and choose an
action; there is no automatic backup.

---

## 🛠️ Development & Building from Source

### Prerequisites

- Flutter 3.24.4 / Dart 3.5.4 (the pinned `package_info_plus 8.3.1` supports
  this toolchain)
- Android SDK with compileSdk 35, minSdk 24
- JDK 17 or newer

### Commands

```bash
flutter pub get --offline        # or: flutter pub get
flutter gen-l10n
flutter analyze --no-pub
flutter test --no-pub
dart run scripts/check_i18n.dart

# Debug APK (debug signing; no release keystore needed)
flutter build apk --debug --no-pub

# Release APK (requires android/key.properties + release keystore)
flutter build apk --release --no-pub
```

Release signing setup is documented in [`docs/RELEASE.md`](docs/RELEASE.md).
Copy `android/key.properties.example` to `android/key.properties` and place
your keystore at `android/app/release-keystore.jks`. Both are gitignored.
`flutter build apk --release` fails with a clear Gradle error if
`android/key.properties` is missing; debug builds are unaffected.

The compiled release APK is written to:

```
build/app/outputs/flutter-apk/app-release.apk
```

---

## 📄 License

This project is licensed under the [MIT License](LICENSE) — see the
[LICENSE](LICENSE) file for details.
Copyright (c) 2026 Iftekharul Islam (ifti136).
