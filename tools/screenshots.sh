#!/bin/bash
# App Store screenshots from the simulators, using demo data that never touches disk.
# Usage: tools/screenshots.sh   (needs a Debug simulator build in build/dd)
set -uo pipefail
cd "$(dirname "$0")/.."
APP=build/dd/Build/Products/Debug-iphonesimulator/Mochi.app
shoot() { # device-id folder
  local D=$1 OUT=media/appstore/$2
  mkdir -p "$OUT"
  xcrun simctl boot "$D" 2>/dev/null; xcrun simctl bootstatus "$D" -b >/dev/null
  xcrun simctl install "$D" "$APP"
  xcrun simctl status_bar "$D" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  local n=0
  snap() { # appearance name args...
    local look=$1 name=$2; shift 2
    xcrun simctl ui "$D" appearance "$look"
    xcrun simctl terminate "$D" dev.zangeel.mochi 2>/dev/null
    xcrun simctl launch "$D" dev.zangeel.mochi -shotDemo YES -onboarded YES "$@" >/dev/null
    sleep 6
    n=$((n+1)); xcrun simctl io "$D" screenshot "$OUT/$(printf %02d $n)-$name.png" >/dev/null 2>&1
  }
  snap light today -shot today
  snap light predict -shot today -shotSession 0 -shotAnswer 9
  snap light bug -shot today -shotSession 1 -shotAnswer 9
  snap light lesson -shot practice -shotLesson merge_delivery_windows -shotHints 2
  snap dark progress -shot progress
  snap dark today-dark -shot today
  xcrun simctl status_bar "$D" clear
  xcrun simctl ui "$D" appearance light
}
shoot B30040A8-46FD-4665-923E-6841AD79E68B iphone-6.9
shoot C05C94F4-36EC-4564-A534-B7892AFE4C45 ipad-13
ls media/appstore/*
