#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -d /Applications/Xcode_16.4.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode_16.4.app/Contents/Developer
fi
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
if ! xcrun --sdk iphoneos metal --version >/dev/null 2>&1; then
  xcodebuild -downloadComponent MetalToolchain
fi
bash Tools/build.sh unsigned 2>&1 | tee build.log
bash Tools/verify-ipa.sh build/AsphaltHorizon-unsigned.ipa
