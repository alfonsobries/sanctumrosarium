#!/bin/bash
# Prints the id of a simulator: the one asked for, the one that is on, or the newest iPhone.
#   scripts/ios-simulator.sh ["iPad Pro"]
set -euo pipefail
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
' "${1:-}")"
[ -n "$id" ] || { echo "No such simulator: add one in Xcode, under Devices and Simulators" >&2; exit 1; }
echo "$id"
