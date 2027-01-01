# Amar Transport Hisab (আমার ট্রান্সপোর্ট হিসাব) 🚚📊

**Offline-first transport accounting app for covered-van owners in Bangladesh.**

**Tech Stack:** Flutter · Dart · Riverpod · Drift (SQLite) · go_router · fl_chart · pdf · excel · Supabase (optional) · Android (minSdk 24)

[![Flutter](https://img.shields.io/badge/Flutter-3.24.4-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.5.4-0175C2?logo=dart)](https://dart.dev)
[![License](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Version](https://img.shields.io/badge/Version-1.6.3%2B34-blue.svg)](https://github.com/ifti136/amar-transport-hisab/releases/tag/v1.6.3)
[![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android)](https://developer.android.com)

## ⬇️ Download APK

### [**Download Amar Transport Hisab v1.6.3 APK**](https://github.com/ifti136/amar-transport-hisab/releases/download/v1.6.3/Amar-Transport-Hisab-v1.6.3.apk)

> **Android 7.0+ (minSdk 24)** · Universal signed APK · ~89 MB
>
> [View all releases](https://github.com/ifti136/amar-transport-hisab/releases) · [Installation guide](docs/INSTALL_GUIDE.md)

**Quick links:** [Features](#-key-features-প্রধান-সুবিধাসমূহ) · [Installation](#-installation) · [Backup & Restore](#-backup--restore-ব্যাকআপ-ও-রিস্টোর) · [Development](#️-development--building-from-source)

---

**Amar Transport Hisab** is an offline-first Android accounting app for a
covered-van owner in Bangladesh. It replaces the paper *খাতা* with a local
SQLite ledger, strict integer-paisa arithmetic, Bengali-first typography, and
per-van Profit & Loss reporting that keeps **profit** and **cash** separate.

Daily entry works without internet. The optional cloud backup/sync path uses a
Supabase project that the owner creates and controls; nothing is uploaded
unless the owner configures it and triggers an action.

---

## 🚀 What's New in 1.6.3+34 (audit fixes)

- **Trip and ledger integrity (1.6.1+32):** editing a trip moves its payments,
  expenses and linked fuel rows with it; old mismatches repair at startup;
  cancelled-trip refunds are reflected in customer and van figures.
- **Sync, salary and loan safeguards (1.6.2+33):** deterministic salary accrual
  IDs, server receive-time sync cursors, and all-time caps for back-dated salary
  payments, advance deductions and loan principal repayments.
- **Corrections and edit precision (1.6.3+34):** fuel litres and driver salary
  edit accurately, wrong payments/driver entries/installments can be soft-deleted
  with audit, restore can upload to the cloud, and fuel/expense deletes are atomic.
- **Supabase update required:** re-run `supabase/schema.sql` before syncing with
  this version so the `server_updated_at` columns and triggers exist.
- **Drift schema unchanged** (schema v7).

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

| Layer | Technology |
| --- | --- |
| **Framework** | Flutter (Android only, minSdk 24) |
| **Language** | Dart |
| **State management** | Riverpod 2.x |
| **Database** | Drift on SQLite, local, versioned migrations |
| **Navigation** | go_router |
| **Localization** | Flutter `gen-l10n` with `bn` (template/default) and `en` |
| **Money/formatting** | Pure Dart accounting module plus Bengali/Latin formatters in `lib/core/formatters.dart` |
| **Security** | `local_auth` for app lock, `flutter_secure_storage` for optional Supabase credentials/session |
| **Reporting** | `pdf`, `printing`, `excel`, `fl_chart` |
| **Optional cloud sync** | Supabase (user-supplied project) |
| **Version** | `package_info_plus` |

The accounting rules live only in `lib/domain/accounting/` and are covered by
unit tests. UI and DAOs do not re-implement profit, cash or balance formulas.

---

## 📲 Installation

### [⬇️ Download the latest APK](https://github.com/ifti136/amar-transport-hisab/releases/download/v1.6.3/Amar-Transport-Hisab-v1.6.3.apk)

The release artifact is a **universal signed APK** for Android 7.0+ (minSdk 24).

See [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md) for installing on a phone,
including the required backup/uninstall/restore procedure when moving from a
debug-signed build to the release-signed build. See
[`docs/RELEASE.md`](docs/RELEASE.md) for building, signing and verifying the
APK.

The signed release APKs are published on the
[GitHub Releases page](https://github.com/ifti136/amar-transport-hisab/releases).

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
