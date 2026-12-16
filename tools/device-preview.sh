#!/bin/bash
# Builds Mochi for a real device WITHOUT capabilities (no Sign in with Apple, iCloud or App Groups),
# so it signs with a plain team profile before the capabilities are registered.
# Usage: tools/device-preview.sh <device-udid>
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate -q
xcodebuild -project Mochi.xcodeproj -scheme Mochi -configuration Debug -destination "id=$1" -derivedDataPath build/preview \
  MOCHI_APP_ENTITLEMENTS=Mochi/Preview.entitlements MOCHI_WIDGET_ENTITLEMENTS=Widget/Preview.entitlements MOCHI_CONDITIONS=DEVICE_PREVIEW build
echo "App: build/preview/Build/Products/Debug-iphoneos/Mochi.app"
