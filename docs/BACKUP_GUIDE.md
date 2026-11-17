# Amar Transport Hisab - Backup & Restore Guide

## Why Backup?
- Protect your data from phone loss, damage, or theft
- Transfer data to a new phone
- Recover from accidental deletions
- Peace of mind for your business records

## Creating a Backup

### Automatic Backup (Recommended)
1. Open **Amar Transport Hisab**
2. Go to **More** → **Backup & Export** → **Local Backup**
2. Tap **Create Backup**
3. Wait for completion
3. Backup saved to **Downloads/AmarTransportHisab_backup_YYYYMMDD_HHMMSS.json**

### What Gets Backed Up
- All vehicles (registration, expiry dates)
- All drivers (names, salaries, advances, loans)
- All customers (names, opening balances)
- All trips (fares, advances, payments)
- All expenses (categories, receipts, trip links)
- All fuel records (litres, rates, odometer)
- All driver transactions (salary, advances, loans)
- All vehicle loans and installments
- All app settings (language, theme, opening balances)
- Complete audit log

### Backup File Location
- **Android 10+**: `Downloads/AmarTransportHisab_backup_YYYYMMDD_HHMMSS.json`
- **Older Android**: `Internal Storage/Download/AmarTransportHisab_backup_YYYYMMDD_HHMMSS.json`

## Restoring from Backup

### Before You Restore
⚠️ **WARNING**: Restore will **REPLACE ALL YOUR CURRENT DATA** with the backup data. This cannot be undone!

### Restore Process
1. Go to **More** → **Backup & Export** → **Restore**
2. Tap **Select Backup File**
3. Choose your backup file (`.json`)
4. Review the preview:
   - Backup date/time
   - Record counts per category
4. Confirm: **"I understand, Restore"**
5. Wait for completion
5. App will restart automatically

### After Restore
- Verify your data is correct
- Check vehicles, drivers, customers
- Verify opening balances
- Test creating a new trip

## Best Practices

### Backup Frequency
- **Daily**: If you enter data daily
- **Weekly**: If you enter data weekly
- **Before major changes**: Before updating app, factory reset, or changing phones

### Storage Locations
1. **Phone storage** (default) - Good for quick restore
2. **Google Drive / Cloud** - Copy backup file to cloud for extra safety
3. **Computer** - Transfer via USB for offline backup
4. **Another phone** - Share via Bluetooth/Share for transfer

### Backup File Management
- Keep last 3-5 backups
- Delete old backups to save space
- Rename files with descriptive names if needed

## Restoring to a New Phone

### Method 1: Cloud Transfer (Recommended)
1. On old phone: Create backup
2. Upload backup to Google Drive / email to yourself
3. On new phone: Install app
4. Download backup from cloud
5. Restore in app

### Method 2: Direct Transfer
1. On old phone: Create backup
2. Share backup via Bluetooth / Share Nearby / USB cable
4. On new phone: Receive file
5. Open in app → Restore

### Method 3: Computer Transfer
1. Connect old phone to computer
2. Copy backup from `Download/` folder
3. Connect new phone to computer
4. Copy backup to `Download/` folder
5. On new phone: Restore in app

## Troubleshooting

### "Backup file not found"
- Check Downloads folder
- Use file manager to locate `.json` file
- Ensure file ends with `.json`

### "Invalid backup version"
- Backup may be from different app version
- Try creating new backup on current version

### "Restore failed"
- Ensure backup file not corrupted
- Try different backup file
- Check storage space (need ~2x backup size)

### "Permission denied"
- Grant storage permission in Settings → Apps → Amar Transport Hisab → Permissions
- For Android 11+, use file picker to grant access

## Cloud Backup (Optional)
1. Go to **Settings** → **Cloud Backup**
2. Enable **Cloud Backup**
3. Set passphrase (remember this!)
4. Tap **Backup to Cloud**
5. Choose cloud provider (Google Drive, Dropbox, etc.)

### Cloud Backup Security
- Encrypted with AES-256-GCM on device
- Passphrase never stored
- Only encrypted blob leaves device
- Passphrase required for restore

## Verifying Backup Integrity
1. Create backup
2. Immediately restore to verify (on same or different device)
3. Check critical data: vehicles, drivers, recent trips
3. Compare totals with app

## Emergency Recovery
If app crashes and won't open:
1. Uninstall app
2. Reinstall from APK
3. Restore from latest backup
4. If no backup, contact support

## Best Practices Summary
✅ Backup daily/weekly  
✅ Store in multiple locations  
✅ Test restore periodically  
✅ Keep passphrase safe (for cloud)  
✅ Verify after restore  
✅ Don't wait for disaster to test restore