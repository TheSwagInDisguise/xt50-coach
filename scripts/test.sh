#!/usr/bin/env bash
# Runs the unit tests (XT50CoachTests) on an iOS Simulator.
# Usage: scripts/test.sh   (after `xcodegen generate`)
set -euo pipefail

UDID=$(scripts/simulator-udid.sh)
set -o pipefail
xcodebuild test \
  -project XT50Coach.xcodeproj -scheme XT50Coach -configuration Debug \
  -sdk iphonesimulator -destination "id=$UDID" -derivedDataPath build-sim \
  -resultBundlePath build-sim/tests.xcresult \
  CODE_SIGNING_ALLOWED=NO 2>&1 | tee xcodebuild-test.log \
  | grep -E "error:|Test Case .*(failed|passed)|XCTAssert|Executed|TEST (SUCCEEDED|FAILED)|\*\* " || true
grep -q "TEST SUCCEEDED" xcodebuild-test.log
