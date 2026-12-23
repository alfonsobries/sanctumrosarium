#!/bin/bash
# Builds the app for a simulator, installs it with its watch app inside and opens it.
#   scripts/run-ios.sh                      the simulator that is on, or the first iPhone
#   scripts/run-ios.sh "iPad Pro" [args]    another one, with arguments for the app
set -euo pipefail
cd "$(dirname "$0")/../ios"

wanted="${1:-}"
[ $# -eq 0 ] || shift
id="$(../scripts/ios-simulator.sh "$wanted")"

xcodebuild build -project SanctumRosarium.xcodeproj -scheme SanctumRosarium -destination "id=$id" \
    -derivedDataPath build/derived -quiet
xcrun simctl bootstatus "$id" -b >/dev/null
# Its window comes from one app or the other, depending on the version of Xcode.
apps="$(xcode-select -p)/../Applications"
for viewer in "$apps/DeviceHub.app" "$(xcode-select -p)/Applications/Simulator.app"; do
    if [ -d "$viewer" ]; then
        open "$viewer"
        break
    fi
done
xcrun simctl install "$id" build/derived/Build/Products/Debug-iphonesimulator/SanctumRosarium.app
xcrun simctl launch --terminate-running-process "$id" app.sanctamaria "$@"
