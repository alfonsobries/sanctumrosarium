#!/bin/bash
# Builds, signs and checks the bundle for Google Play. It uploads nothing.
#   scripts/release-android.sh 2.0.0 100
. "$(dirname "$0")/release-lib.sh"
load "${ROSARIUM_SIGNING:-$HOME/.config/aikit/sanctumrosarium-signing.env}"
need ROSARIUM_UPLOAD_STORE ROSARIUM_UPLOAD_KEY ROSARIUM_UPLOAD_PASSWORD

fresh android

cd android
./gradlew -q :core:test :app:lintRelease :app:bundleRelease :app:assembleRelease \
    -Prosarium.version="$version" -Prosarium.build="$build"
bundle=app/build/outputs/bundle/release/app-release.aab
apk=app/build/outputs/apk/release/app-release.apk

sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tools="$(ls -d "$sdk"/build-tools/* | sort -V | tail -1)"
badging="$("$tools/aapt2" dump badging "$apk")"
grep -q "name='app.sanctamaria' versionCode='$build' versionName='$version'" <<<"$badging" || fail "The version inside is another one"
if grep -q "application-debuggable" <<<"$badging"; then
    fail "It is a debug build"
fi
"$tools/apksigner" verify --print-certs "$apk" >/dev/null || fail "The app is not signed"
# In English, whatever the machine speaks: some of its translations fail.
keytool=("${JAVA_HOME:+$JAVA_HOME/bin/}keytool" -J-Duser.language=en)
print() { grep -m1 "SHA256:" | tr -d '[:space:]'; }
signer="$("${keytool[@]}" -printcert -jarfile "$bundle" | print)"
expected="$("${keytool[@]}" -list -v -keystore "$ROSARIUM_UPLOAD_STORE" -alias "$ROSARIUM_UPLOAD_KEY" \
    -storepass:env ROSARIUM_UPLOAD_PASSWORD | print)"
[ -n "$expected" ] && [ "$signer" = "$expected" ] || fail "The bundle is not signed with the upload key"
if unzip -p "$apk" 'classes*.dex' | has "demo-|DemoLaunch"; then
    fail "It carries the demo mode"
fi
made android
echo "$PWD/$bundle"
