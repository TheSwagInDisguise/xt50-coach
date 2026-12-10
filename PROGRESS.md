# Progress

## Released

| Version | Features |
|---|---|
| 0.8.2 | Calibration: no time limit, choose the matching snapshot by hand |
| 0.8.1 | Fix shadowed modal in the settings sheet |
| 0.8.0 | Learn a meter correction from X-T50 photos; calibration mode; stop HDR skewing readings; lens question on first run |
| 0.7.x | Viewfinder-first meter panel with dials; built-in flash mode |
| 0.6.x | Spec-sheet design language, concept-sketch camera drawing, manual search |
| 0.5.x | Gemini, in-app manual, Astro and Full Auto modes |
| 0.4.0 | iOS 26 redesign and X-T50 reference drawing |

## In progress

- **0.9.0 — Unit tests.** `XT50CoachTests` target (XCTest), run in CI by `scripts/test.sh` before the IPA build.
  Covers ExposureEngine (every shot type, bright/dark extremes, astro, flash sync/reach/roles), Guidance
  (dial position, T, front dial vs aperture ring, flash steps) and PhotoCalibrator maths.

## Next (backlog order)

1. Tap to meter (spot metering on the iPhone, square marker, tap marker or Hold to reset)
2. Zoom position for zoom lenses
3. Custom lens
4. Focus and drive steps per shot type
5. White balance suggestion
6. Review a shot
7. First-run walkthrough
8. Accessibility pass
9. Shot journal
10. Exposure bracketing helper
11. Practice without the camera
