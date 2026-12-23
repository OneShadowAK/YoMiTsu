#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Arch Linux prerequisite guide (if Android SDK / Flutter is missing):
#   sudo pacman -S --needed jdk17-openjdk unzip cmake ninja clang gtk3 sqlite \
#     libayatana-appindicator libnotify
#   # Install Android cmdline-tools into ~/Android/Sdk/cmdline-tools/latest
#   export ANDROID_HOME="$HOME/Android/Sdk"
#   export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
#   sdkmanager --licenses
#   sdkmanager "platform-tools" "platforms;android-37.0" "build-tools;37.0.0"

if [ -d "$HOME/development/flutter/bin" ] && ! command -v flutter >/dev/null 2>&1; then
    export PATH="$HOME/development/flutter/bin:$PATH"
fi

if ! command -v flutter >/dev/null 2>&1; then
    echo "ERROR: 'flutter' not found on PATH. Install Flutter and add flutter/bin to PATH."
    exit 1
fi

if [ -z "${ANDROID_HOME:-}" ] && [ -d "$HOME/Android/Sdk" ]; then
    export ANDROID_HOME="$HOME/Android/Sdk"
    export ANDROID_SDK_ROOT="$ANDROID_HOME"
fi

if [ -z "${ANDROID_HOME:-}" ] || [ ! -d "$ANDROID_HOME" ]; then
    echo "ERROR: Android SDK not found. Set ANDROID_HOME (e.g., ~/Android/Sdk)."
    exit 1
fi

flutter pub get
flutter build apk --release

APK_PATH="$SCRIPT_DIR/build/app/outputs/flutter-apk/app-release.apk"
if [ -f "$APK_PATH" ]; then
    echo "SUCCESS: Release APK built at:"
    echo "  $APK_PATH"
    ls -lh "$APK_PATH"
fi
