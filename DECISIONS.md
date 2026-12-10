# Decisions

Newest first. Each entry: what was decided, the alternatives, and why.

## 0.10.0 — Tap to meter

- **The iPhone does the spot metering**: a tap sets `exposurePointOfInterest` (converted with the preview layer's
  `captureDevicePointConverted`) and re-applies continuous auto exposure, so the existing EV maths reads the spot.
  Alternative: compute brightness of a patch of pixels ourselves. The phone's AE already handles its own tone
  curve and sensor response; a pixel patch would need its own calibration.
- **"Tap the marker or Hold to reset"**: tapping the marker goes back to whole-frame metering. Hold keeps the spot
  reading and resets the meter to the whole frame at the same moment, so the marker disappears and the status bar
  says SPOT READING HELD. Tapping the viewfinder while a reading is held releases it and meters the new spot.
- **Suggest SPOT on the camera too** (Q → PHOTOMETRY → SPOT, wording already in the app's guidance), because a
  spot reading only agrees with the X-T50's exposure scale if the camera spot-meters as well. Not for flash or
  Astro, where the scale isn't the reference.
- The marker stays below the status bar (taps higher up are placed at its lower edge).
- In demo mode a spot in the sky reads 1 EV brighter and on the ground 1.7 EV darker, so screenshots show a change.

## 0.9.0 — Unit tests

- **XCTest, hosted by the app.** A `bundle.unit-test` target that depends on the app and uses
  `@testable import XT50Coach`. Alternative: Swift Testing (`import Testing`). XCTest is the most predictable with
  XcodeGen and older Xcode images on the CI runner, and there's no local toolchain to try things on.
- **Tests run before the IPA build** (`scripts/test.sh`, a new CI step), so a failing test stops the job before
  anything is packaged or released. The simulator picker moved to `scripts/simulator-udid.sh`, shared with
  `scripts/screenshots.sh`; tests and screenshots share the `build-sim` derived data.
- **Invariants plus a few exact cases.** Exact expected values were worked out with a Python port of the engine;
  sweeps check every lens × shot type × EV −10…22 for settable values and a correct exposure (±0.6 stop for ⅓-stop
  rounding) unless the recommendation warns that it can't reach one.
- **Engine fixes found by the sweep:**
  - Night (tripod) in very bright light overexposed silently at 1/4000; it now closes the aperture and warns if
    even f/22 isn't enough.
  - Night (tripod) below about EV −9 came out dark at 30 s and ISO 12800 without saying so; it now warns.
  - Action in extreme dark (shutter beyond 30 s) and extreme bright (past f/22 at 1/4000) now warn too.
- **PhotoCalibrator maths made testable**: `settingsEV`, `stops(fromMeanLuminance:)`, `linear`, `timeZone`,
  `captureDate` and `brightnessError` are internal instead of private; tests build flat grey JPEGs with EXIF to
  exercise `analyse` end to end.

## Environment constraints

- The owner's manual (fujifilm-dsc.com) can't be reached from this environment: direct downloads get a 403 from
  the network policy and the web fetcher can't resolve the host (checked 2026-12-10). Camera facts must still come
  from the manual, so features that need new menu paths only use wording already in the app (written from the
  manual in earlier versions); anything new that can't be checked is left out and listed under that release.
