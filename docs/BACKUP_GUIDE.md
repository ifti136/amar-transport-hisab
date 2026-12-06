# Amar Transport Hisab - Backup & Restore Guide

## Why backup?

- Protect your books if the phone is lost, damaged or stolen.
- Move data to a new phone.
- Recover from an accidental deletion or a bad edit.
- Keep a copy before updating, uninstalling, or changing the signing key.

**There is no automatic backup.** You create a backup manually and decide where
it goes. Local backups are **plain JSON and are not encrypted**.

## Create a local backup

1. Open **Settings → Local Backup**.
2. Tap **Create Backup**.
3. The app writes
   `AmarTransportHisab_backup_<timestamp>.json` in its documents `backups/`
   folder, then opens the Android share sheet.
4. Share or save the file to Google Drive, email, a computer, or another safe
   location. The copy inside the app's private folder is not a substitute for
   an off-device copy.

### What is in the JSON backup

- Vehicles, drivers, customers, trips and customer payments
- Expenses, fuel records and driver transactions
- Vehicle loans and loan installments
- App settings (including business name and opening balances)
- The audit log

`sync_meta` (local sync bookkeeping) is deliberately excluded. Receipt photo
**binaries are not embedded**; the JSON stores their paths/metadata. Cloud
receipt objects remain in your Supabase project if you uploaded them.

### Where the file is

The file is in the app's private documents folder under `backups/`. Android
does not expose that folder as a normal Downloads file, so use the share sheet
to put a copy somewhere you can find later. The exact visible path depends on
the Android version and the app you share to.

## Restore a local backup

> ⚠️ Restore **replaces all current business data** with the backup. The app
> writes a `pre_restore_<timestamp>.json` snapshot first, but you should still
> keep your own off-device backup.

1. Open **Settings → Local Backup → Restore**.
2. Pick the `.json` backup with the system file picker.
3. The app validates the file and shows a preview with record counts and date.
4. Confirm **"I understand, Restore"**.
5. Wait for completion and verify vehicles, drivers, customers, recent trips
   and totals.

If validation fails, the current data is left unchanged. Try another backup or
check that the file is a complete JSON backup, not a renamed photo or text file.

## Optional cloud backup (bring your own Supabase)

Daily use needs no account. If you want cloud backup/sync, create your own
Supabase project:

1. Open **Settings → Cloud backup → Supabase cloud**.
2. Enter the **Project URL** and the **publishable** key (or a legacy anon
   key). Never use a secret / `service_role` key.
3. Tap **Copy setup SQL** and run it in the Supabase SQL Editor. It creates the
   private `backups` and `receipts` buckets and the sync tables.
4. Create an account and confirm the email if your project requires it.
5. Open **Cloud backups** to upload, list, restore or delete a backup.

Cloud backups are plain JSON in your private bucket
(`backups/<uid>/backup-<timestamp>.json`). They are **not client-side
encrypted**. Credentials and the auth session are stored in Android
Keystore-backed secure storage. Nothing is uploaded automatically; you choose
when to upload or restore.

A free Supabase project can pause after a period of inactivity. Restore it from
the Supabase dashboard if the connection fails.

## Restoring on a new phone

1. On the old phone: **Settings → Local Backup → Create Backup**, then share
   the JSON file off the phone.
2. On the new phone: install the same signed app, open **Settings → Local
   Backup → Restore**, and pick the file.
3. Verify the data before entering new records.

If you also use the optional Supabase cloud, sign in on the new phone and use
**Cloud backups** instead of a file.

## Before uninstalling or changing signing keys

Uninstalling deletes the local database. A debug build and a release build also
have different signing certificates, so the release APK cannot install over a
debug app.

1. Create a backup.
2. Share the JSON file off the phone and confirm it exists there.
3. Uninstall the old app.
4. Install the new signed APK.
5. Restore the backup.

## Best practices

- Create a backup after important entries and before updates.
- Keep at least one copy off the phone (Drive, computer, or another device).
- Keep more than one recent backup.
- Test a restore occasionally on a spare phone or after a clean install.
- Remember that local and cloud backups are unencrypted JSON; treat the files
  as sensitive business records.
- Losing the release signing key does not delete your data, but it blocks
  in-place updates signed with that key. Keep the keystore and its password
  backed up separately.
