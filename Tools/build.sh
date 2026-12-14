#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-check}
name=AsphaltHorizon
root="$PWD/build"
common=(-project "$name.xcodeproj" -scheme "$name" -configuration Release -destination "generic/platform=iOS")
mkdir -p "$root"
case "$mode" in
 check)
    xcodebuild "${common[@]}" -derivedDataPath "$root/DerivedData" CODE_SIGNING_ALLOWED=NO build
    ;;
 unsigned)
    dir=$(mktemp -d)
    trap 'rm -rf "$dir"' EXIT
    xcodebuild "${common[@]}" -derivedDataPath "$root/DerivedData" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
    mkdir "$dir/Payload"
    ditto "$root/DerivedData/Build/Products/Release-iphoneos/$name.app" "$dir/Payload/$name.app"
    (cd "$dir" && ditto -c -k --keepParent Payload "$root/$name-unsigned.ipa")
    unzip -tq "$root/$name-unsigned.ipa"
    ;;
 signed)
    : "${TEAM_ID:?Set TEAM_ID to your Apple development team ID}"
    : "${BUNDLE_ID:?Set BUNDLE_ID to a unique App ID in your team}"
    [[ "$TEAM_ID" =~ ^[A-Za-z0-9]{10}$ ]] || { echo "Invalid TEAM_ID" >&2; exit 2; }
    build="$root/$(date +%Y%m%d-%H%M%S)"
    mkdir "$build"
    archive="$build/$name.xcarchive"
    opts="$build/ExportOptions.plist"
    cp Tools/ExportOptions.plist "$opts"
    /usr/bin/plutil -insert teamID -string "$TEAM_ID" "$opts"
    xcodebuild "${common[@]}" -archivePath "$archive" -allowProvisioningUpdates \
        DEVELOPMENT_TEAM="$TEAM_ID" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" CODE_SIGN_STYLE=Automatic archive
    xcodebuild -exportArchive -archivePath "$archive" -exportPath "$build/Export" \
        -exportOptionsPlist "$opts" -allowProvisioningUpdates
    find "$build/Export" -name '*.ipa' -print
    ;;
 *) echo "Usage: $0 check|signed|unsigned" >&2; exit 2;;
esac
