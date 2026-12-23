#!/bin/bash
# Prays, leaves and comes back on a simulator, and audits every screen's accessibility.
#   scripts/test-ios-ui.sh ["iPad Pro"]
set -euo pipefail
cd "$(dirname "$0")/../ios"
id="$(../scripts/ios-simulator.sh "${1:-}")"
xcodebuild test -project SanctumRosarium.xcodeproj -scheme SanctumRosarium -destination "id=$id" \
    -derivedDataPath build/derived -quiet -skip-testing:SanctumRosariumUITests/TourTests \
    -retry-tests-on-failure -test-iterations 2
