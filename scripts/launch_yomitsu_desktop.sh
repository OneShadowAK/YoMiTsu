#!/usr/bin/env bash
set -euo pipefail

# Linux Desktop (Waydroid) launcher for YoMiTsu Android APK.
# Usage: ./scripts/launch_yomitsu_desktop.sh [optional/path/to/yomitsu-android.apk]

APP_ID="io.github.yomitsuapp.yomitsu"
APK_PATH="${1:-}"

if ! command -v waydroid >/dev/null 2>&1; then
  echo "Waydroid is not installed. Install Waydroid to run YoMiTsu on Linux desktop."
  echo "For headless JVM parser integration, use yomitsu-parsers-1.0.jar from:"
  echo "  https://github.com/YoMitsuApp/yomitsu-parsers"
  exit 1
fi

waydroid status | grep -q "RUNNING" || waydroid session start >/dev/null 2>&1 &
sleep 1

if [ -n "${APK_PATH}" ]; then
  if [ ! -f "${APK_PATH}" ]; then
    echo "APK not found: ${APK_PATH}"
    exit 1
  fi
  echo "Installing ${APK_PATH} into Waydroid..."
  waydroid app install "${APK_PATH}"
fi

echo "Launching ${APP_ID}..."
waydroid app launch "${APP_ID}"
