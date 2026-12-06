# Amar Transport Hisab - Installation Guide

## Requirements

- Android 7.0 (API 24) or newer
- Free storage for the app and your backups
- A universal APK: `app-release.apk` (there are no separate per-ABI APKs)

The release build is signed with the project's release keystore. A debug build
uses the Android debug key and is **not** interchangeable with the release
build: Android rejects an in-place install when the signing certificate changes.

## Install a release APK

1. Copy `Amar-Transport-Hisab-v1.6.0.apk` (or
   `build/app/outputs/flutter-apk/app-release.apk`) to the phone by USB,
   Telegram/WhatsApp document, Google Drive, or a browser download.
2. Open **Settings → Security** (or **Apps → Special app access**) and allow
   **Install unknown apps** for the file manager or browser you will use.
3. Tap the APK, tap **Install**, then **Open**.
4. If Google Play Protect warns about an unknown developer, tap **More
   details → Install anyway** only if you built or trust this APK.
5. On first launch, complete onboarding: choose Bengali (default) or English,
   optionally enter opening balances, then add your vans and drivers.

## First launch and permissions

- The app has no broad storage permission. Backups are written inside the app's
  documents folder and shared through the system share sheet/file picker.
- The optional cloud backup path uses the **INTERNET** permission and only
  talks to the Supabase project you configure.
- Receipt photos use the system camera/gallery picker; the app does not request
  a camera permission itself.
- App lock uses the device biometric/PIN prompt through Android.

## Moving from a debug build to the release build

The debug and release APKs have different signing certificates, so Android will
refuse to install the release APK over the debug app. Uninstalling deletes all
local app data. Do this in order:

1. Open the debug build and create a backup: **Settings → Local Backup → Create
   Backup**.
2. Share the JSON file off the phone (Drive, email, computer). Confirm the file
   is actually saved somewhere else.
3. Uninstall the debug app.
4. Install the signed release APK.
5. Open the app and restore the JSON backup from **Settings → Local Backup →
   Restore**.
6. Verify vehicles, drivers, customers, recent trips and totals.

Do not skip the backup. There is no automatic backup and no way to recover app
data after uninstall without a backup file.

## Updating between release builds

Release builds signed with the same release keystore install over each other
and keep app data:

1. Create a backup anyway (recommended).
2. Install the newer APK over the existing app.
3. Open the app and verify the data.

If Android reports a signature mismatch, the APK was signed with a different
key. Do not uninstall until you have a backup. See
[`docs/RELEASE.md`](RELEASE.md) for the keystore policy.

## Troubleshooting

### "App not installed"

- Check free storage.
- Confirm you are installing the universal APK, not a partial/downloaded file.
- If you are moving from a debug build, follow the backup → uninstall → install
  → restore procedure above.
- If a newer build has the same or lower `versionCode`, Android may refuse the
  downgrade.

### "Parse error"

- Download/copy the APK again; the file may be incomplete.
- Confirm Android 7.0+ (API 24+).

### App crashes on startup

- Reinstall the same signed APK.
- If it still fails, restore a known-good backup on a clean install.
- Do not clear app data unless you have a backup.

### Cloud backup cannot connect

- Check the Project URL and publishable key.
- A free Supabase project can pause after inactivity; restore it from the
  Supabase dashboard.
- The app works fully offline without cloud backup.

## Uninstalling

Uninstalling removes the app and its local database. Create and share a JSON
backup first. Then long-press the app icon → **Uninstall**, or use **Settings →
Apps → Amar Transport Hisab → Uninstall**.
