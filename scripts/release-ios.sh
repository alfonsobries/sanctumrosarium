#!/bin/bash
# Archives, signs and checks the app for the App Store, with its watch app. It uploads nothing.
#   scripts/release-ios.sh 2.0.0 100
. "$(dirname "$0")/release-lib.sh"
load "${APP_STORE_CONNECT:-$HOME/.config/aikit/app-stores.env}"
need ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH
key="${ASC_KEY_PATH/#\~/$HOME}"
[ -f "$key" ] || fail "The App Store Connect key is not at ASC_KEY_PATH"

fresh ios

out="ios/build/release/$version-$build"
[ ! -e "$out" ] || fail "$out is there already: use another build number or remove it"
mkdir -p "$out"
auth=(-allowProvisioningUpdates -authenticationKeyPath "$key" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

run() {
    local log="$out/$1.log"
    shift
    "$@" >"$log" 2>&1 || {
        grep -E "error:" "$log" | sort -u | head -20 >&2
        fail "It failed: $log"
    }
}

run archive xcodebuild archive -project ios/SanctumRosarium.xcodeproj -scheme SanctumRosarium \
    -configuration Release -destination generic/platform=iOS -derivedDataPath ios/build/release/derived \
    -archivePath "$out/SanctumRosarium.xcarchive" CODE_SIGN_STYLE=Automatic \
    MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" "${auth[@]}"

plist="$out/export.plist"
plutil -create xml1 "$plist"
plutil -insert method -string app-store-connect "$plist"
plutil -insert destination -string export "$plist"
plutil -insert signingStyle -string automatic "$plist"
plutil -insert manageAppVersionAndBuildNumber -bool false "$plist"
run export xcodebuild -exportArchive -archivePath "$out/SanctumRosarium.xcarchive" \
    -exportOptionsPlist "$plist" -exportPath "$out" "${auth[@]}"

# Xcode names it after the app's display name.
mv "$out"/*.ipa "$out/app.ipa"
ditto -xk "$out/app.ipa" "$out/contents"
app="$out/contents/Payload/SanctumRosarium.app"
for part in "$app" "$app"/PlugIns/*.appex "$app"/Watch/*.app "$app"/Watch/*.app/PlugIns/*.appex; do
    codesign --verify --strict "$part" || fail "Bad signature: $part"
    [ "$(plutil -extract CFBundleShortVersionString raw "$part/Info.plist")" = "$version" ] || fail "Another version: $part"
    [ "$(plutil -extract CFBundleVersion raw "$part/Info.plist")" = "$build" ] || fail "Another build: $part"
    entitlements="$(codesign -d --entitlements - --xml "$part" 2>/dev/null)"
    grep -q "group.app.sanctamaria" <<<"$entitlements" || fail "Without the shared group: $part"
    if grep -A1 "get-task-allow" <<<"$entitlements" | grep -q "<true/>"; then
        fail "Signed for development: $part"
    fi
done
if strings - "$app/SanctumRosarium" | has "DemoLaunch|demoWatch"; then
    fail "It carries the demo mode"
fi
made ios
echo "$ROOT/$out/app.ipa"
