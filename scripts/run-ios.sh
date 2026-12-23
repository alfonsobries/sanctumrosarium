#!/bin/bash
# Builds the app for a simulator, installs it with its watch app inside and opens it.
#   scripts/run-ios.sh                      the simulator that is on, or the first iPhone
#   scripts/run-ios.sh "iPad Pro" [args]    another one, with arguments for the app
set -euo pipefail
cd "$(dirname "$0")/../ios"

wanted="${1:-}"
[ $# -eq 0 ] || shift
id="$(xcrun simctl list devices available --json | python3 -c '
import json, sys
wanted = sys.argv[1]
devices = [d for r, l in json.load(sys.stdin)["devices"].items() if "iOS" in r for d in l]
if wanted:
    named = [d for d in devices if wanted in (d["udid"], d["name"])] or [d for d in devices if wanted in d["name"]]
else:
    phones = [d for d in devices if "iPhone" in d["deviceTypeIdentifier"]]
    named = [d for d in phones if d["state"] == "Booted"] or phones[::-1]
print(named[0]["udid"] if named else "")
' "$wanted")"
[ -n "$id" ] || { echo "No such simulator: add one in Xcode, under Devices and Simulators" >&2; exit 1; }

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
