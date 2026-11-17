#!/bin/bash
# Build script for Amar Transport Hisab release APK

set -e

echo "Building Amar Transport Hisab Release APK..."

# Clean previous builds
flutter clean

# Get dependencies
flutter pub get

# Generate code
dart run build_runner build --delete-conflicting-outputs

# Generate localizations
flutter gen-l10n

# Run tests
flutter test

# Analyze code
flutter analyze

# Build release APK
flutter build apk --release --split-per-abi

echo "Build completed successfully!"
echo "APKs located in build/app/outputs/flutter-apk/"
ls -la build/app/outputs/flutter-apk/