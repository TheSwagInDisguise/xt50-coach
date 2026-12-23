# Progress

## Released

| Version | Features |
|---|---|
| 0.27.0 | Learn manual mode, on the Manual screen: a one-page cheat sheet (setting shutter speed, aperture and ISO, with a table of in-between shutter speeds from the big dial plus rear-dial clicks) and six hands-on lessons (switch to manual, shutter speed, aperture, ISO, the exposure scale, putting it together), each with the controls on the drawing, steps, a task to try and a done tick. Wording follows the selected lens |
| 0.26.1 | Fix: calibration mode crashed when opened (two live camera previews on one session); calibration mode now explains how to set up the X-T50 for the matching shots (AUTO, exposure compensation 0, flash down), shown the first time and from Settings → Match your X-T50 |
| 0.26.0 | Challenges reworked for the trip: 22 prep challenges set around Sydney, each a different kind of scene (panning, silhouettes and fireworks added); one challenge for each day in Japan (14–28 January, editable); optional daily reminders naming the day's challenge |
| 0.25.0 | 20-day challenges for the Japan trip: twenty photo assignments from a first manual shot to a hand-held night shot within ⅓ stop, each ticked off by picking the X-T50 photo (settings, M mode and brightness read from the file); countdown, progress ticks, streak, and a "today's challenge" card in the coach sheet |
| 0.24.0 | Consistency pass: every list screen (Settings, manual, journal, review, lenses, calibration) in the spec-sheet style with mono ruled headings and square groups; mono navigation titles; depth of field, same-light and ND cards fold to one line with their key number; practice guesses shown like the panel |
| 0.23.0 | Read the light: a drill for judging light levels without a meter, with the Sunny 16 rule. The camera drawing's top view is mirrored so the lens points up, seen from behind like the rear view |
| 0.22.0 | What's moving? Action shots set the shutter by subject: walking 1/250, kids and pets 1/500, sport 1/1000, fast 1/2000 |
| 0.21.0 | ND filter helper for landscapes: shutter times with 3, 6 and 10-stop filters and the look each gives |
| 0.20.0 | Equivalent exposures: the other aperture/shutter pairs for the same light at that ISO, with what each trades |
| 0.19.0 | Depth of field card: sharp zone at a chosen subject distance on a distance scale; hyperfocal tip for landscapes; zoom-in hint for deep portrait zones |
| 0.18.1 | Fix: indoor practice scenes (café, window portrait) get an indoor illustration instead of the outdoor ones; README screenshots for the journal, bracketing and practice scenes |
| 0.18.0 | Practice without the camera: ten illustrated scenes with fixed EV, a score per scene and a running total |
| 0.17.0 | Bracketing helper: measures scene contrast; in high contrast suggests a ±2 stop manual bracket with the shutter speed. Fix: at accessibility text sizes the drawing legend goes to one column and the coach readout is capped |
| 0.16.0 | Shot journal: Hold saves the suggestion, scene type, time and phone snapshot; browse on device; pair X-T50 photos by time |
| 0.15.0 | Accessibility: VoiceOver labels for the readout, dials, steps and buttons; Reduce Motion stops dial springs and the drawing pulse; large-text screenshots. Fix: stray separators on the Review a shot cards |
| 0.14.0 | First-run walkthrough: four cards (auto mode lever, panel and dials, tap for steps, Hold) ending with the lens picker; reopen from Settings |
| 0.13.0 | Review a shot: pick an X-T50 photo; see stops over/under, histogram, clipping, and the right shutter/ISO at the same aperture |
| 0.12.1 | Focus steps per shot type: focus mode selector C for action, S plus FACE/EYE DETECTION for portraits, S for still subjects |
| 0.12.0 | Custom lenses: add your own (focal range, widest aperture at each end, aperture ring yes/no) in Settings → Your lenses, stored on device |
| 0.11.0 | Zoom position for zoom lenses: focal length drives the hand-holding limit, star-trail limit and widest aperture; remembered per lens |
| 0.10.0 | Tap to meter: tap the viewfinder to spot-meter with the iPhone (square marker; tap it or Hold to reset); suggests SPOT metering on the camera |
| 0.9.0 | Unit tests (XT50CoachTests) run in CI before every build: exposure engine, camera steps, photo calibration maths. Night and Action now warn at the extremes instead of silently mis-exposing |
| 0.8.2 | Calibration: no time limit, choose the matching snapshot by hand |
| 0.8.1 | Fix shadowed modal in the settings sheet |
| 0.8.0 | Learn a meter correction from X-T50 photos; calibration mode; stop HDR skewing readings; lens question on first run |
| 0.7.x | Viewfinder-first meter panel with dials; built-in flash mode |
| 0.6.x | Spec-sheet design language, concept-sketch camera drawing, manual search |
| 0.5.x | Gemini, in-app manual, Astro and Full Auto modes |
| 0.4.0 | iOS 26 redesign and X-T50 reference drawing |

## In progress

- Nothing in progress.

## Next

- White balance suggestion (backlog 5): blocked. Needs WB menu paths from the owner's manual, which can't be
  reached from this environment (see DECISIONS.md). Not started.
- Drive mode and single-point AF steps (rest of backlog 4): blocked for the same reason.
- After the backlog: own choices, logged in DECISIONS.md before starting.
- Known small issue: the "City skyline after dusk" practice scene uses the night landscape artwork (mountains), not a skyline.
