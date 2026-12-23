#!/bin/bash
# Prays, leaves and comes back on a simulator, and audits every screen's accessibility.
#   scripts/test-ios-ui.sh ["iPad Pro"]
# With RESULTS=<folder>, the pictures and recordings of what failed stay in its `failures`.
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
    xcrun xcresulttool export attachments --only-failures --path "$result" --output-path "$results/failures" >/dev/null
    exit 1
}
