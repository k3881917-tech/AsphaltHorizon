#!/bin/bash
set -euo pipefail
ipa=${1:-build/AsphaltHorizon-unsigned.ipa}
unzip -tq "$ipa"
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
unzip -q "$ipa" -d "$dir"
app="$dir/Payload/AsphaltHorizon.app"
for file in Info.plist Assets.car default.metallib road.jpg normal.jpg arm.jpg atlas.png barrier0.mesh vector{0,1,2,3}.mesh; do
    test -s "$app/$file" || { echo "Missing file: $file" >&2; exit 1; }
done
plutil -lint "$app/Info.plist"
exe=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Info.plist")
test -x "$app/$exe"
test "$(/usr/libexec/PlistBuddy -c 'Print :DTPlatformName' "$app/Info.plist")" = iphoneos
xcrun lipo -verify_arch arm64 "$app/$exe"
xcrun vtool -show-build "$app/$exe" | grep -E 'platform[[:space:]]+IOS[[:space:]]*$'
shasum -a 256 "$ipa"
