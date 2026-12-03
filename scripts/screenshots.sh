#!/usr/bin/env bash
# Builds the app for the iOS Simulator and captures screenshots in demo mode.
# Usage: scripts/screenshots.sh [output-dir]
set -euo pipefail

OUT="${1:-screenshots}"
BUNDLE_ID="com.xt50coach.app"
mkdir -p "$OUT"

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
cands = sorted((rt, d["name"], d["udid"]) for rt, ds in devices.items() if "iOS" in rt
               for d in ds if d["name"].startswith("iPhone"))
preferred = [c for c in cands if c[1] in ("iPhone 16 Pro", "iPhone 17 Pro", "iPhone 16", "iPhone 15 Pro")]
rt, name, udid = (preferred or cands)[-1]
print(udid)
print(f"Using {name} ({rt})", file=sys.stderr)
')

xcodebuild \
  -project XT50Coach.xcodeproj -scheme XT50Coach -configuration Debug \
  -sdk iphonesimulator -destination "id=$UDID" -derivedDataPath build-sim \
  CODE_SIGNING_ALLOWED=NO build -quiet

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$UDID" build-sim/Build/Products/Debug-iphonesimulator/XT50Coach.app

shot() {
  local name="$1"; shift
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  xcrun simctl launch "$UDID" "$BUNDLE_ID" "$@" >/dev/null
  sleep 5
  xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null
  echo "captured $name"
}

xcrun simctl ui "$UDID" appearance light
shot 01-meter-landscape -demoShot landscape -demoEV 14
shot 02-camera-steps    -demoShot portrait -demoEV 12 -demoLock YES -demoScroll steps -demoStep apertureRing
shot 03-practice-mode   -demoShot action -demoEV 11 -demoPractice YES -demoRevealed YES -demoScroll results
shot 04-night-tripod    -demoShot night -demoEV 1 -demoScroll results
shot 05-settings        -demoShot everyday -demoEV 12 -demoSettings YES -claudeEnabled YES
shot 07-ask-claude      -demoShot portrait -demoEV 13 -claudeEnabled YES -demoClaude YES -demoScroll claude
xcrun simctl ui "$UDID" appearance dark
shot 06-low-light-dark  -demoShot lowLight -demoEV 5 -demoLens xf35
xcrun simctl ui "$UDID" appearance light
