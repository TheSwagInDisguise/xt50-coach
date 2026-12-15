# Decisions

Newest first. Each entry: what was decided, the alternatives, and why.

## 0.26.1 — Calibration mode crash and camera setup (user report)

- **Crash:** the user reported that opening calibration mode crashed the app. It couldn't be reproduced: the
  simulator has no camera, and both ways in (straight in, and Settings → Match → Open calibration mode) open
  fine in the screenshots.
  - The only thing that differs on a phone is that calibration mode attached a second live preview layer to the
    capture session while the main viewfinder's preview was still attached. Two previews on one capture
    session is the likely cause.
  - Fix: a preview detaches straight away when it isn't wanted, and attaches on the next run-loop turn, so only
    one preview has the session at a time. The main viewfinder lets go while calibration mode is open.
- **Setting up the camera for matching:** the user asked for instructions on setting the dials. A "Set up the
  X-T50" guide uses the camera drawing and step rows:
  - auto mode selector lever to AUTO;
  - exposure compensation dial to 0;
  - flash down;
  - the same scene, soon after the capture.

  It also notes that P, A or S work too, and M is less exact. It opens the first time calibration mode is used,
  and from links in calibration mode and Settings → Match your X-T50. The wording reuses control descriptions
  already in the app, checked earlier against the manual.

## 0.26.0 — Sydney prep, a challenge a day in Japan, daily reminders (user request)

- **Prep is set in Sydney:** the user practises at home before flying, so the prep briefs now describe Sydney
  summer scenes (café, coastal walk, surf, harbour, arcades, Chinatown, New Year's Eve fireworks). Each one is a
  different kind of scene. Three were added for variety: panning (1/15 to 1/60), silhouettes, and fireworks
  (1 s or longer, f/8 or narrower, ISO 400 or lower). The set is now 22, with "Departure check" last.
- **Japan, 14 to 28 January 2027:** fifteen challenges, one per day, each written to work wherever the user is
  that day, because the itinerary isn't known. The dates default to the user's and can be changed. Day 1 is the
  first day; past day 15 a longer trip gets "free days". Japan challenges can be done on any day, and the coach
  card and the reminder name the day's one.
- **Daily reminders (new permission):** these are local notifications at a time the user picks (default 8:30).
  They need the user's permission, asked once when the toggle is switched on. No Info.plist entry is needed for
  local notifications.
  - Each day's text names that day's challenge, so the app plans one notification per date rather than a single
    repeating one.
  - The plan is rebuilt whenever progress, the trip dates or the reminder settings change, and when the app
    comes to the front. It runs until the trip's last day, capped at 60 (iOS keeps 64 per app).
  - Dates carry no time zone, so a reminder fires at the same clock time in Sydney and in Japan.
- **Old 0.25 departure date dropped:** the 0.25 default of "20 days after first opening" is replaced by the
  trip dates above, stored under new keys.

## 0.25.0 — 20-day challenges (user request)

- **Why:** the user leaves for Japan in about 20 days and wants a reason to shoot every day. Twenty challenges,
  one a day, build from a first manual photo to a hand-held night shot within a third of a stop. Each brief names
  a Japan scene to look forward to.
- **Proof is the photo itself:** a challenge is ticked off only by picking an X-T50 photo whose EXIF settings and
  brightness meet every requirement. This reuses the Review-a-shot reader (aperture, shutter, ISO, focal length,
  flash, brightness against mid grey, blown highlights) and adds the EXIF exposure program to check for M.
  Photos from other cameras are turned away by the camera model in the file.
- **Tolerances:**
  - Shutter, aperture and ISO limits allow about 6% for EXIF rounding.
  - "Wide open" is within ⅓ stop of the lens's widest aperture at the focal length used.
  - Zoom ends are within 10% of the lens's range; primes pass both.
  - Files without an exposure program don't fail the M check.
- **Instructions use only wording already in the app** (mode lever and dials, flash steps, Night (tripod)). New
  menu paths would need the manual, which this environment can't reach.
- **No reminders:** a daily notification would need a new permission; the coach-sheet card and the streak do the
  nudging instead.
- **Order is a suggestion:** challenges can be done in any order; "Today" marks the first one not yet done. The
  departure date defaults to 20 days after the plan is first opened and can be changed.

## 0.24.0 — Consistency pass (user request)

- **Review**: the main screen already has a committed "spec sheet" language (bundled JetBrains Mono, one signal
  orange, square 1px-ruled panels, the drafting-grid drawing), so it was kept rather than redesigned. The gaps were
  the stock iOS list screens and a coach sheet of identically weighted cards.
- **Lists**: one shared `SpecSection` (mono uppercase heading with a 2px rule, paper rows, hairline separators,
  mono row text, footnote footers) replaces `Section`, and `specForm()` switches every list to the square
  full-width `.grouped` style. Forms became Lists so the style applies; behaviour (search, swipe to delete,
  pickers as menus) is unchanged. Navigation titles use JetBrains Mono via the navigation bar appearance.
  Alternative: rebuild each screen as a ScrollView of cards; rejected as riskier for search, swipe actions and
  text fields, for little visual gain.
- **Coach sheet**: depth of field, same light and ND filter are now `FoldingCard`s, folded by default to one line
  with their key number in orange (e.g. "1.0 M – ∞", "7 PAIRS", "ND10 → 3S"). The steps, WHY and controls
  stay open. Screenshots open them with `-demoExpanded YES`.
- System chrome (Done buttons, search field, segmented control) is left as iOS draws it.

## 0.23.0 — Camera drawing orientation (user request)

- The top view was drawn with the lens pointing down, toward the viewer, while the rear view below it is seen from
  behind. The top view is now mirrored vertically at draw time (lens up, back of the camera facing the rear view),
  so both views share the user's perspective; left and right were already as seen from behind and are unchanged.
  Part positions and tags keep their coordinates; only the drawing transform changed.

## 0.23.0 — Read the light (own choice)

- **Why**: shooting manually means judging the light before the meter confirms it. The practice scenes already
  have fixed light levels, so a second drill asks only "how bright is it?" and then teaches the Sunny 16 rule with
  that scene's numbers.
- **Seven bands** from bright sun (EV 14–16) to moonlight (below EV 0), the same thresholds as the auto monitor's
  light description, with names that cover indoor and outdoor scenes (a city at blue hour and a dim room share a
  band). 10 points for the right band, 5 for a neighbour; best total stored.
- The EV badge is hidden in this drill; the scene text still gives the cues a photographer would use.

## 0.22.0 — What's moving? (own choice)

- **Why**: Action always aimed for 1/1000, which needlessly raises ISO for people walking and is too slow for birds
  or cars. Letting the user say what's moving makes the suggestion more accurate and teaches that the shutter speed
  needed depends on the subject's speed.
- **Speeds**: people walking 1/250, kids and pets 1/500, running and sport 1/1000 (the old default, kept as the
  default), cycling/cars/birds in flight 1/2000. Common rule-of-thumb values; they're minimums: in bright light the
  engine still goes faster rather than past f/11.
- A small picker card under the readout for Action shots only (not with flash or an AI answer); the choice is
  remembered. Practice scenes keep the default so their scores stay comparable.

## 0.21.0 — ND filter helper for landscapes (own choice)

- **Why**: long exposures of water and clouds are one of the main reasons landscape photographers go fully manual,
  and the arithmetic (each ND stop doubles the time) is easy to get wrong in the field. Pure maths; no camera facts
  are needed beyond the 30 s longest timed speed the app already uses.
- Shows the suggested shutter with 3, 6 and 10-stop filters (the common strengths), at the same aperture and ISO,
  each with a short note on the look. Times past 30 s are shown in orange with plain advice (time it yourself, or
  close down / use a weaker filter). The app doesn't explain the camera's Bulb/Time operation because those steps
  couldn't be checked against the manual.
- Landscape only (not with flash): that's where ND filters are used; Night already runs long on a tripod.

## 0.20.0 — Equivalent exposures (own choice)

- **Why**: the app gives one answer, but manual shooting is about trading aperture against shutter speed for the
  same light. Listing the other pairs at the same ISO, with what each trades (focus depth, shake, motion), turns
  the suggestion into a lesson and helps when the user prefers a different look. Pure maths, no manual facts.
- **Full-stop apertures** (f/1.4 … f/22) from the lens's widest at the current zoom, plus the suggested aperture if
  it's between stops. Shutter = suggested × (N/N₀)², snapped to the ⅓-stop speeds; pairs needing faster than
  1/4000 or longer than 30 s are left out rather than shown as impossible.
- **Notes are deliberately short**: shallow focus (≤ f/2.8), deep focus (f/8–11), deepest/slightly softer
  (f/16+, diffraction), tripod (slower than the hand-holding limit), motion may blur (Action slower than 1/500),
  freezes motion (1/1000 or faster).
- Not shown for flash (sync speed limits the shutter), Astro (star-trail limit) or when the meter is ignored.

## 0.19.0 — Depth of field and hyperfocal distance (own choice)

- **Why this one**: the backlog's remaining items (white balance, drive/AF steps) need the owner's manual, which
  can't be reached. Depth of field is the main reason the app picks an aperture (f/2.8 for a portrait, f/8 for a
  landscape) but it never shows what that choice does. Showing how much of the scene is sharp, and where to focus
  for a landscape, teaches manual shooting and needs only optics, not camera menu facts.
- **Maths**: thin-lens formulas with the hyperfocal distance H = f²/(N·c) + f, near = s(H−f)/(H+s−2f),
  far = s(H−f)/(H−s) (infinite when s ≥ H). Circle of confusion c = 0.02 mm, the common value for APS-C
  (0.03 mm full frame ÷ 1.5 crop). Uses the focal length at the current zoom and the suggested aperture.
- **Shown as a card in the coach sheet**, with a subject-distance picker (default per shot type: 2 m portrait,
  5 m action, 3 m otherwise). For Landscape it adds the hyperfocal tip: focus about H away and everything from H/2
  to infinity is sharp. Not shown for Astro (focus at infinity) or when the readout is hidden in practice mode.
- **Alternative considered**: a separate DoF calculator screen. Rejected: next to the suggestion it explains the
  choice; a separate tool would be one more place to look.

## 0.18.0 — Practice without the camera

- **Ten fixed scenes** covering every shot type, each with an illustration (the demo scene artwork), a sentence of
  context and a fixed EV; the answer is the engine's suggestion for the lens currently selected (at its zoom).
- **Score out of 100 per scene**: 60 for overall brightness (falls to 0 at 2 stops off) and 40 for the setting
  that matters most for that shot type (aperture for portrait/landscape/everyday/low light, shutter for
  action/astro, ISO for night): full marks within ⅔ stop, half within 1⅓. Brightness alone isn't enough: f/8 for
  a portrait at the right exposure is still the wrong photo.
- Reuses the practice-mode quiz (pickers and per-setting feedback); a running total and a best score (stored).
- Opened from the practice-mode card in the coach sheet.

## 0.17.0 — Bracketing helper

- **Contrast from the phone's frame**: once a second, the 2nd and 98th percentiles of the luma plane (video range
  expanded, gamma ≈ 2.2 to linear, darkest floored at 4/255) give the scene's spread in stops. At 8 stops or more
  the app calls it high contrast. The threshold is a starting point: the phone's own exposure and tone curve
  compress what it sees, so it may need tuning against real scenes; it's one constant (`Bracketing.highContrast`).
- **Manual bracket, not the camera's AE BKT**: the manual couldn't be reached to verify the X-T50's bracketing
  menu path and options, so the app suggests three frames changed with the shutter speed dial and rear command dial
  (controls already in the steps): as set, −2 and +2 stops. Shutter only keeps depth of field the same; where the
  shutter runs out (1/4000 s, 30 s) the ISO takes up the rest. To add once verified: the camera's own BKT setting.
- Shown as a step before the final "half-press and check" (not for flash or Astro), and "HIGH CONTRAST · BRACKET"
  in the status bar. Hold keeps the contrast reading with the light reading.

## 0.16.0 — Shot journal

- **Saved on Hold** (on by default; Settings → Shot journal → "Save when I tap Hold"): the suggested settings,
  shot type, EV, lens (with zoom position), flash role, whether it was spot-metered, the time, and a phone
  snapshot. Not in practice mode. Alternative: a separate Save button. The panel has no room for another button,
  and Hold is already the "this is the scene I'm about to shoot" moment.
- **Storage**: JSON index plus JPEG files in Application Support/Journal, the same pattern as calibration
  references. On device only.
- **Pairing with X-T50 photos** reuses the calibration rule: each photo goes with the latest entry before it
  (a minute of clock slack), limited to 12 hours so a photo from the next day doesn't attach to last night's entry.
  Single entries can be paired by hand from the detail screen. Each pairing runs the Review a shot analysis, so
  the journal shows how far over/under the photo came out and how far the settings used were from the suggestion.
- A short "SAVED TO JOURNAL ›" tag appears over the viewfinder after Hold; tapping it opens the journal.

## 0.15.0 — Accessibility pass

- **VoiceOver**: the orange readout reads as one sentence ("Aperture f/8, shutter 1/250, ISO 125. Light EV 14.0.
  Landscape"); panel buttons read their captions; each step is one element ("Step 3: …") with its detail as the
  value, a selected trait, and an "Open in the manual" action; the camera sketch names the highlighted control.
- **Reduce Motion**: dial and aperture-strip springs are off (values jump), and the drawing's highlight is steady
  instead of pulsing (the TimelineView pauses).
- **Dynamic Type**: the instrument panel and status bar are capped at xxLarge, because they're a fixed layout that
  has to share the screen with the viewfinder; everything that scrolls (coach sheet, Settings, manual, review,
  walkthrough) follows the full range. Alternative: reflow the panel at accessibility sizes. With two dials and a
  readout under a live viewfinder there's no room; the same information is in the coach sheet at full size.
- Screenshots now include the main screen and the steps at accessibility-large text.

## 0.14.0 — First-run walkthrough

- **Four paged cards** (lever off AUTO, the panel is the camera, tap for the steps, Hold), each drawn with the
  app's own components (the camera sketch with the lever highlighted, real dials, a step list, the Hold button),
  ending with "Choose your lens", which opens the existing lens picker.
- **Shown on first run only** (when no lens has been confirmed yet), so people updating from an earlier version
  aren't interrupted; anyone can reopen it from Settings → Show the walkthrough. Skip is always available.
- Text reuses facts already in the app (auto mode selector lever by the shutter speed dial; AUTO ignores the dials).

## 0.13.0 — Review a shot

- **Brightness from the pixels, settings from EXIF.** The photo's mean linear luminance against the 18% a meter
  aims for gives stops over/under (the same maths calibration uses), whatever mode the camera was in.
  Alternative: use the camera's own meter reading. EXIF doesn't record what the meter read, only the settings.
- **Which way to correct**, at the same aperture: too bright → lower ISO first (cleaner), then a faster shutter;
  too dark → a slower shutter down to the hand-holding limit from the photo's focal length (or keep the original
  speed if it was already slower), then raise ISO. Exposures over ½ s count as tripod shots and may go to 30 s.
  When the camera's limits are reached, the stops still missing are shown with what to do (aperture, ND, tripod).
- **Honest about the method**: the screen says that snow, white walls and night scenes are meant to differ from
  average, and shows a histogram plus clipped highlight/shadow percentages to judge by.
- Flash photos get the verdict but no shutter/ISO change; flash compensation is the fix (FLASH FUNCTION SETTING,
  wording already in the app).
- Reached from Settings, next to Match your X-T50. No new permission: PhotosPicker runs out of process.

## 0.12.1 — Focus steps per shot type

- **Only what the app could verify.** The manual couldn't be reached from this environment, so the new steps use
  only facts already in the app from earlier manual checks: the focus mode selector (front of the body, beside
  the lens; S, C, M) and FACE/EYE DETECTION in the Q menu.
  - Action: focus mode selector → C. Portrait: S plus "turn FACE/EYE DETECTION on" (the exact option names under
    it weren't verified, so the step doesn't name one). Landscape, everyday, low light, night: S. Astro keeps M.
- **Left out, to add once the manual can be checked:**
  - Drive mode for action (continuous/burst: CL/CH names, where they're set, whether there's a DRIVE button) and
    the DRIVE button on the camera drawing.
  - Single-point AF for landscapes (AF MODE menu path and option names).
  - Subject detection options for action.
- Focus steps go after the exposure settings (shutter, aperture, ISO, metering) and before the self-timer.

## 0.12.0 — Custom lens

- **Stored as JSON in UserDefaults** (`customLenses`), read through `@AppStorage` wherever lenses are listed so
  every picker updates at once. Alternatives: a file in Application Support (more code for a handful of
  records) or the Keychain (not secret).
- **Fields**: name (optional; a "Custom 18-135mm f/3.5-5.6" name is generated), focal length or range, widest
  aperture at each end, aperture ring yes/no. Values are validated (4–1200mm, f/0.7–f/22, long end not wider than
  the short end) and Save stays disabled until they are.
- The aperture picker offers the ⅓-stop scale plus common in-between values printed on zooms (f/1.7, 3.3, 4.8, 6.7).
- Deleting the lens in use falls back to the kit lens.
- Screenshots: each demo launch now resets the lens, zoom positions and custom lenses first, so one screenshot's
  choices don't leak into the next.

## 0.11.0 — Zoom position

- **Model a zoom as "this lens at X mm"** (`Lens.at(_:)`): a copy whose focal length, star-trail focal length and
  widest aperture all follow the zoom position, so the engine needs no new parameters and every existing rule
  (hand-holding 1/(focal × 1.5), the 300-rule for stars, wide-open apertures) just works. The original range is
  kept in `zoomRange` so Astro can still say "zoom out to 16mm".
- **Widest aperture between the ends**: interpolated on a log scale of focal length, then rounded to the next
  narrower ⅓ stop so the app never asks for an aperture the lens can't reach; the long end returns the printed
  value exactly (e.g. f/4.8 on the XF 16-50mm). Alternative: per-lens tables of the real values at each focal
  length. Those aren't printed on the lenses or in the X-T50 manual, so interpolation it is.
- **In-between apertures are settable** (`Lens.settableApertures` = wide open + the ⅓-stop scale), and the aperture
  strip places them between their neighbours instead of jumping to f/5.6.
- **Zoom positions offered**: both ends plus common marks (18, 23, 27, 35, 50, 70, 100, 135, 200mm) inside the
  range. A free slider was the alternative; discrete marks match what people read off the zoom ring.
- **Remembered per lens** in one `@AppStorage` string (`lensID=focal;…`); a new zoom starts at its wide end.
- The AI request still describes the whole lens (AI code is out of scope for changes).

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
