#!/bin/bash
# Builds the app, installs it on the emulator or phone that is connected and opens it.
#   scripts/run-android.sh [extras for `am start`]
# With several connected, choose one with ANDROID_SERIAL.
set -euo pipefail
cd "$(dirname "$0")/../android"

adb="$(command -v adb || echo "${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb")"
"$adb" get-state >/dev/null || { echo "Start an emulator from Android Studio, or choose one with ANDROID_SERIAL" >&2; exit 1; }
./gradlew -q :app:installDebug
"$adb" shell am start -S -n app.sanctamaria/.MainActivity "$@"
