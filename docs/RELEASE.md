# Release Guide

This document covers the Android release build for Amar Transport Hisab
(current version `1.6.0+31`). It contains no real passwords or keys.

## Signing policy

- Release APKs are signed with a dedicated **PKCS12** release keystore, never
  with the Android debug key.
- Local signing files:
  - `android/app/release-keystore.jks`
  - `android/key.properties`
- Both are gitignored. Never stage, commit or paste them into an issue, chat or
  log.
- `android/app/build.gradle` loads `android/key.properties`. A release task
  without it fails with a clear Gradle error. Debug builds still use debug
  signing and do not need these files.
- The keystore password and the keystore file should be backed up **separately**
  (for example a password manager for the password and an offline/encrypted
  copy for the `.jks`). Losing the key blocks future in-place updates signed
  with the same application id.

## First-time keystore creation

Only do this once per application id. Keep the result safe.

```bash
cd android/app

# Generate a random alphanumeric password with umask 077, then feed it to
# keytool through stdin so it is not typed on the command line.
umask 077
read -r -s -p "Release keystore password: " RELEASE_PASS
echo
printf '%s\n%s\n\n' "$RELEASE_PASS" "$RELEASE_PASS" | keytool -genkeypair \
  -v -keystore release-keystore.jks -storetype PKCS12 \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias transport_hisab \
  -dname "CN=Amar Transport Hisab, OU=Mobile, O=Amar Transport Hisab, L=Dhaka, ST=Dhaka, C=BD"
unset RELEASE_PASS
```

Create `android/key.properties` from `android/key.properties.example`:

```properties
storeFile=release-keystore.jks
storePassword=CHANGE_ME
keyAlias=transport_hisab
keyPassword=CHANGE_ME
```

`storeFile` is resolved relative to `android/app/`.

Set restrictive permissions:

```bash
chmod 600 android/key.properties android/app/release-keystore.jks
```

### Back up the signing material

```bash
mkdir -p "$HOME/.config/transport-hisab/release"
chmod 700 "$HOME/.config/transport-hisab/release"
cp android/app/release-keystore.jks "$HOME/.config/transport-hisab/release/"
cp android/key.properties "$HOME/.config/transport-hisab/release/"
chmod 600 "$HOME/.config/transport-hisab/release/release-keystore.jks" \
          "$HOME/.config/transport-hisab/release/key.properties"

# Verify the backup copy; keytool prompts for the password.
keytool -list -keystore "$HOME/.config/transport-hisab/release/release-keystore.jks" -storetype PKCS12
```

Keep another copy of the keystore and password somewhere separate from this
machine. Do not put either copy in the repository or a cloud folder that is
shared with the source tree.

## Build

From the repository root:

```bash
flutter pub get --offline
flutter gen-l10n
flutter analyze --no-pub
flutter test --no-pub
dart run scripts/check_i18n.dart
flutter build apk --release --no-pub
```

The release build fails closed if `android/key.properties` is missing:

```
Release signing is not configured: android/key.properties is missing. ...
```

The universal APK is written to:

```
build/app/outputs/flutter-apk/app-release.apk
```

Keep a named copy for installation:

```bash
cp build/app/outputs/flutter-apk/app-release.apk \
   build/app/outputs/flutter-apk/Amar-Transport-Hisab-v1.6.0.apk
```

## Verify the artifact

Delete or move the previous `app-release.apk` first, or check its timestamp, so
a stale debug-signed file cannot pass.

```bash
# Use the build-tools directory for your installed Android SDK.
BT="$ANDROID_HOME/build-tools/35.0.0"
"$BT/apksigner" verify --print-certs build/app/outputs/flutter-apk/app-release.apk
"$BT/aapt" dump badging build/app/outputs/flutter-apk/app-release.apk | head -1
```

Acceptance checks:

- `apksigner` shows the release certificate subject (for example
  `CN=Amar Transport Hisab`), **not** `CN=Android Debug`.
- `aapt` shows `versionName='1.6.0'` and `versionCode='31'`.
- The APK installs and launches on a real or emulated Android device.

## Install and upgrade

- Fresh install: copy the APK to the phone and tap it, or use
  `adb install app-release.apk`.
- Same-key release upgrade: install the newer APK over the old one; app data is
  kept.
- Debug → release: the signature changes, so Android refuses an in-place
  install. Create a JSON backup, share it off the phone, uninstall the debug
  app, install the release APK, then restore. See
  [`docs/INSTALL_GUIDE.md`](INSTALL_GUIDE.md).

## Publish

- The deliverable for this phase is the signed universal APK. Do not upload it
  or create a GitHub release unless the owner asks.
- If a GitHub release is actually published, add the APK link to the README at
  that time. Until then the README points to this guide and the local artifact.
- After the release commit, a local tag may be created:

```bash
git tag v1.6.0
# Do not push the tag unless the owner asks.
```

## Secret hygiene checklist

- `git check-ignore -v android/key.properties android/app/release-keystore.jks`
  reports both as ignored.
- `git ls-files` contains no `*.jks`, `*.keystore` or `key.properties`.
- `git status` shows no signing files.
- `android/key.properties.example` contains placeholders only.
- Never print passwords in build logs, screenshots or agent reports.
