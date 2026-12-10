#!/usr/bin/env bash
# Builds the app for the iOS Simulator and captures screenshots in demo mode.
# Usage: scripts/screenshots.sh [output-dir]
set -euo pipefail

OUT="${1:-screenshots}"
BUNDLE_ID="com.xt50coach.app"
mkdir -p "$OUT"

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
def version(rt):
    m = re.search(r"iOS-(\d+)-(\d+)", rt)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
runtimes = sorted((rt for rt, ds in devices.items() if "iOS" in rt and any(d["name"].startswith("iPhone") for d in ds)),
                  key=version)
if not runtimes or version(runtimes[-1])[0] < 26:
    sys.exit("No iOS 26+ simulator runtime available")
rt = runtimes[-1]
phones = [d for d in devices[rt] if d["name"].startswith("iPhone")]
preferred = ["iPhone 18 Pro Max", "iPhone 17 Pro Max", "iPhone 18 Pro", "iPhone 17 Pro", "iPhone 16 Pro Max"]
phones.sort(key=lambda d: preferred.index(d["name"]) if d["name"] in preferred else len(preferred))
phone = phones[0]
print(phone["udid"])
print("Using", phone["name"], rt, file=sys.stderr)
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
shot 01-viewfinder      -demoShot landscape -demoEV 14
shot 02-camera-steps    -demoShot portrait -demoEV 12 -demoLock YES -demoDetent large -demoScroll steps -demoStep apertureRing
shot 03-practice-mode   -demoShot action -demoEV 11 -demoPractice YES -demoRevealed YES -demoDetent large -demoScroll results
shot 04-night-tripod    -demoShot night -demoManualShot night -demoEV 1 -demoLens xc1545
shot 05-settings        -demoShot everyday -demoEV 12 -demoSettings YES -claudeEnabled YES
shot 07-ask-claude      -demoShot portrait -demoEV 13 -claudeEnabled YES -demoClaude YES -demoDetent large -demoScroll claude
shot 08-full-auto       -demoShot landscape -demoEV 13 -demoDetent large -demoScroll auto
shot 09-astro           -demoShot astro -demoManualShot astro -demoEV m6 -demoDetent large -demoStep focusSelector
shot 10-manual          -demoShot everyday -demoEV 12 -demoManual YES
shot 11-ask-gemini      -demoShot portrait -demoEV 13 -claudeEnabled YES -aiProvider gemini -demoClaude YES -demoDetent large -demoScroll claude
shot 12-manual-search   -demoShot everyday -demoEV 12 -demoManual YES -demoManualQuery dial
shot 13-flash           -demoShot portrait -demoManualShot portrait -demoEV 7 -demoFlash YES
shot 15-calibration     -demoShot everyday -demoEV 7 -demoCalibration YES
shot 14-flash-steps     -demoShot portrait -demoManualShot portrait -demoEV 7 -demoFlash YES -demoDetent large -demoStep flashLever
xcrun simctl ui "$UDID" appearance dark
shot 06-low-light-dark  -demoShot lowLight -demoEV 5 -demoLens xf35 -demoDetent medium
xcrun simctl ui "$UDID" appearance light
