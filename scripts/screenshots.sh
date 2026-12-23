#!/usr/bin/env bash
# Builds the app for the iOS Simulator and captures screenshots in demo mode.
# Usage: scripts/screenshots.sh [output-dir]
set -euo pipefail

OUT="${1:-screenshots}"
BUNDLE_ID="com.xt50coach.app"
mkdir -p "$OUT"

UDID=$(scripts/simulator-udid.sh)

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
shot 16-spot-meter     -demoShot landscape -demoEV 14 -demoSpot 0.32,0.74
shot 17-zoom           -demoShot lowLight -demoEV 7 -demoZoom 50
shot 18-custom-lens    -demoShot portrait -demoEV 10 -demoCustomLens YES
shot 19-lens-editor    -demoShot everyday -demoEV 12 -demoLensEditor YES
shot 20-review-shot    -demoShot everyday -demoEV 12 -demoReview YES
shot 21-walkthrough    -demoShot everyday -demoEV 12 -demoWalkthrough YES
shot 22-walkthrough-2  -demoShot everyday -demoEV 12 -demoWalkthrough YES -demoWalkPage 1
shot 25-journal        -demoShot everyday -demoEV 12 -demoJournal YES
shot 26-bracketing     -demoShot landscape -demoEV 14 -demoContrast 10 -demoDetent large -demoScroll bracket
shot 27-practice-scenes -demoShot everyday -demoEV 12 -demoDrill YES -demoDrillScene 3
shot 28-practice-result -demoShot everyday -demoEV 12 -demoDrill YES -demoDrillScene 5 -demoRevealed YES
shot 29-depth-of-field  -demoShot landscape -demoEV 14 -demoDetent large -demoScroll dof -demoExpanded YES
shot 30-depth-portrait  -demoShot portrait -demoManualShot portrait -demoEV 12 -demoDetent large -demoScroll dof -demoExpanded YES
shot 31-equivalents     -demoShot landscape -demoEV 14 -demoDetent large -demoScroll equivalents -demoExpanded YES
shot 32-nd-filter       -demoShot landscape -demoEV 14 -demoDetent large -demoScroll nd -demoExpanded YES
shot 33-action-subject  -demoShot action -demoManualShot action -demoEV 12 -demoSubject walking -demoDetent large
shot 34-read-the-light  -demoShot everyday -demoEV 12 -demoLightDrill YES -demoLightScene 4
shot 35-light-result    -demoShot everyday -demoEV 12 -demoLightDrill YES -demoLightScene 6 -demoLightGuess 3
shot 36-folded-cards    -demoShot landscape -demoEV 14 -demoDetent large -demoScroll why
shot 37-challenges      -demoShot landscape -demoEV 14 -demoChallenges 6 -demoReminder YES
shot 38-challenge-check -demoShot landscape -demoEV 14 -demoChallenges 6 -demoChallenge 8 -demoChallengeCheck YES
shot 39-challenge-card  -demoShot landscape -demoEV 14 -demoChallenges 6 -demoDetent large -demoScroll challenge
shot 40-japan-challenges -demoShot landscape -demoEV 14 -demoJapanDay 4 -demoReminder YES
shot 41-japan-card      -demoShot landscape -demoEV 14 -demoJapanDay 4 -demoDetent large -demoScroll challenge
shot 42-calibration-via-settings -demoShot everyday -demoEV 7 -demoCalibrationViaSettings YES
shot 43-calibration-setup -demoShot everyday -demoEV 7 -demoCalibrationViaSettings YES -demoCalibrationSetup YES
shot 44-learn           -demoShot everyday -demoEV 12 -demoManual YES -demoLens xc1545
shot 45-cheat-sheet     -demoShot everyday -demoEV 12 -demoManual YES -demoLens xc1545 -demoLearn cheat
shot 46-lesson-shutter  -demoShot everyday -demoEV 12 -demoManual YES -demoLens xc1545 -demoLearn 2
shot 47-lesson-aperture -demoShot everyday -demoEV 12 -demoManual YES -demoLens xc1545 -demoLearn 3
shot 14-flash-steps     -demoShot portrait -demoManualShot portrait -demoEV 7 -demoFlash YES -demoDetent large -demoStep flashLever
xcrun simctl ui "$UDID" appearance dark
shot 06-low-light-dark  -demoShot lowLight -demoEV 5 -demoLens xf35 -demoDetent medium
xcrun simctl ui "$UDID" appearance light
xcrun simctl ui "$UDID" content_size accessibility-large || true
shot 23-large-text       -demoShot landscape -demoEV 14
shot 24-large-text-steps -demoShot portrait -demoEV 12 -demoDetent large -demoStep apertureRing
xcrun simctl ui "$UDID" content_size large || true
