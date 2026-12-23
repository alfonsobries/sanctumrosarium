#!/bin/bash
# Prays, leaves and comes back on a simulator, and audits every screen's accessibility.
#   scripts/test-ios-ui.sh ["iPad Pro"]
# With RESULTS=<folder>, a failed run leaves its pictures, recordings and log in its `failures`.
set -euo pipefail
cd "$(dirname "$0")/../ios"
id="$(../scripts/ios-simulator.sh "${1:-}")"
results="${RESULTS:-$(mktemp -d)}"
mkdir -p "$results"
result="$results/screens.xcresult"
xcodebuild test -project SanctumRosarium.xcodeproj -scheme SanctumRosarium -destination "id=$id" \
    -derivedDataPath build/derived -resultBundlePath "$result" -quiet \
    -skip-testing:SanctumRosariumUITests/TourTests -retry-tests-on-failure -test-iterations 2 || {
    echo "What failed:" >&2
    xcrun xcresulttool get test-results summary --path "$result" | python3 -c '
import json, sys
for failure in json.load(sys.stdin).get("testFailures", []):
    print(" ", failure.get("testName"), "-", failure.get("failureText"))
' >&2
    xcrun xcresulttool export attachments --path "$result" --output-path "$results/failures" >/dev/null
    xcrun simctl spawn "$id" log show --last 60m --style compact --predicate \
        'subsystem == "app.sanctamaria" OR (subsystem == "com.apple.UserNotifications" AND eventMessage CONTAINS "app.sanctamaria]")' \
        >"$results/failures/notices.log" 2>/dev/null || true
    exit 1
}
