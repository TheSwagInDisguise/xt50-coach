# Decisions

Newest first. Each entry: what was decided, the alternatives, and why.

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

- The owner's manual (fujifilm-dsc.com) can't be fetched directly from the build container (network policy).
  Camera facts must still come from the manual; when one can't be checked, it's left out and logged here.
