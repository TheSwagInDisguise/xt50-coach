# X-T50 Coach

An iPhone app that teaches you how to shoot in full manual on a Fujifilm X-T50.

<p align="center">
  <img src="docs/screenshots/01-viewfinder.png" width="250" alt="Viewfinder with suggested settings">
  <img src="docs/screenshots/02-camera-steps.png" width="250" alt="Step-by-step guide with X-T50 reference drawing">
  <img src="docs/screenshots/09-astro.png" width="250" alt="Astro mode steps">
</p>

Point your phone at what you want to photograph. The viewfinder fills the top of the screen; underneath sits an instrument panel with the suggested settings on an orange readout and the camera's own controls drawn as dials (aperture ring, ISO, shutter speed dial) turned to the right positions. Tap the readout or a dial, or swipe the panel up, for step-by-step instructions on setting that control on the camera. The app:

1. **Meters the light**: it reads the exposure the iPhone camera picks and converts it to a scene brightness (EV). **Tap the viewfinder to spot-meter** a face, a bright sky or a dark doorway: a square marker shows the spot, and the steps suggest SPOT metering on the X-T50 so its exposure scale agrees. Tap the marker to go back to the whole frame; **Hold** keeps the spot reading.
2. **Knows your lens and zoom**: pick the lens on the panel; for a zoom, set where the zoom ring is (e.g. **@ 35MM**). The focal length decides the slowest hand-held shutter, how long stars can be exposed before they trail, and the widest aperture the lens can open to at that zoom (an f/2.8-4.8 zoom is f/4.8 at the long end). It's remembered for each lens. Lens not in the list? Add your own in **Settings → Your lenses** (focal length or range, widest aperture at each end, aperture ring or not); it's kept on your phone.
3. **Full Auto** watches the scene with Apple's on-device Vision framework and shows what it sees: brightness, faces and recognised objects. It picks the shot type (portrait, landscape, action, everyday, low light, night or astro), switching only after it has seen the same thing a few times in a row so it doesn't flicker. You can also pick the type yourself.
4. **Suggests aperture, shutter speed and ISO**, and explains which one matters most for that kind of shot and why. Night-time shooting has three separate modes:
   - **Low light**: handheld, wide open, ISO as high as needed.
   - **Night (tripod)**: low ISO and a long exposure.
   - **Astro**: wide open, the longest shutter before stars trail at your lens's widest focal length, high ISO, manual focus on a star.
5. **Shows where each setting lives on the X-T50**, step by step, on a concept-sketch drawing of the camera (top and rear views, pencil linework, construction lines and numbered callouts) with the right control highlighted in orange. A **depth of field** card shows how much of the scene will be sharp at the suggested aperture and your zoom, for a subject distance you pick, and for landscapes where to focus (the hyperfocal distance) so everything from there to the horizon is sharp. **Same light, other choices** lists the other aperture and shutter pairs that give the same brightness at that ISO, and what each trades: depth of field, shake or motion blur. For landscapes, an **ND filter** table shows the shutter time with 3, 6 and 10-stop filters for silky water and streaking clouds. For Action, pick **what's moving** (people walking, kids and pets, sport, cars and birds) and the shutter speed follows, so ISO stays as low as it can. In high-contrast scenes (bright sky, deep shadow) it also suggests a three-shot bracket: as set, two stops darker and two stops brighter, changed with the shutter speed only. The steps include focus: the focus mode selector on C for action, S with face/eye detection for portraits, S for still subjects and M for stars. Menu paths follow the owner's manual, and each step links to the relevant manual page.
6. **Learn manual mode**: tap **Manual** for a one-page **cheat sheet** (how to set shutter speed, aperture and ISO on the X-T50, and a table of the in-between shutter speeds you get by setting the big dial and clicking the rear dial) and six short hands-on lessons: switching to manual, shutter speed, aperture, ISO, reading the exposure scale, and putting it together. Each lesson explains the idea, points to the controls on the camera drawing, gives the steps and a small task to try, and is ticked off when done. The wording follows your lens: front command dial or aperture ring, and how a zoom's widest aperture changes.
7. **X-T50 manual in the app**: open Fujifilm's online manual, download the official PDF to your phone for offline reading (searchable), and work through a setup checklist for manual shooting. **Search** finds controls, checklist items and, once the PDF is downloaded, every page of the manual, and jumps to the match.
8. **Built-in flash**: tap **Flash** for settings that use the X-T50's pop-up flash: fill flash in daylight (held at the 1/180 s sync speed), flash as the main light indoors, or slow sync for people in front of night scenes. It shows how far the small flash reaches (guide number about 3.9) and walks you through raising it and setting TTL, the flash mode and the mechanical shutter.
9. **Review a shot**: in Settings, pick one photo from your X-T50. The app reads the settings saved in it and how bright it came out, says how many stops over or under it was, and shows the shutter speed and ISO that would have been right at the same aperture, with a histogram and the share of clipped highlights and shadows.
10. **Shot journal**: every Hold saves the suggestion, the scene type, the time and a snapshot from the phone. Later, pick your X-T50 photos and each is paired with the entry before it, showing how it came out and how far your settings were from the suggestion. Settings → Shot journal; on your phone only.
11. **Practice mode**: guess the settings first, then see how many stops off you were and what each difference would change. **Read the light** asks only how bright each practice scene is, before any meter, and teaches the Sunny 16 rule with that scene's numbers. **Practice scenes** work without the camera: ten illustrated scenes with fixed light, a score out of 100 for each (brightness plus the setting that matters most) and a running total.
12. **Trip challenges**: photo assignments to master the camera before and during a trip to Japan. **Before you go**: 22 challenges around Sydney, each a different kind of scene, from a first photo in M through surf, panning, silhouettes, neon and fireworks to a hand-held night shot exposed to within a third of a stop. **In Japan**: one challenge for each day of the trip (14–28 January by default; change the dates in the app). Take the shot on the X-T50, pick it in the app, and it checks the settings and shooting mode saved in the photo and how bright it came out, requirement by requirement. A countdown, progress ticks and a day streak keep you going, the coach sheet shows today's challenge, and an optional **daily reminder** names it at a time you choose. Settings → Challenges.
13. **Ask AI (optional)**: for tricky light such as backlight, snow, sunsets or stage lighting, tap **Ask Claude** or **Ask Gemini**. It looks at the frame and the light reading and suggests adjusted settings, a metering mode and a focus tip, which can drive the camera steps.

On first launch a short walkthrough (four cards: the auto mode lever, the panel and dials, tapping for steps, Hold) ends with the lens question. Reopen it from Settings → Show the walkthrough.

Everything except Ask AI and the manual runs on your phone, with no account and no network.

### Accessibility

VoiceOver reads the suggested settings as one sentence, each dial and button by name, and each step with its detail (plus an action to open the manual page). With Reduce Motion on, the dials and the aperture strip stop springing and the camera drawing's highlight stops pulsing. Text follows Dynamic Type everywhere that scrolls; the instrument panel under the viewfinder stops growing at the largest standard size so it still fits.

### Design

The look is a "spec sheet": aluminium and paper backgrounds, black ink with 1px rules, square-cut panels, monospace type for anything the camera would engrave, and one signal orange for the active control. Readouts and labels use [JetBrains Mono](https://www.jetbrains.com/lp/mono/) (SIL Open Font License, bundled in `XT50Coach/Fonts`).

### Ask AI: cost and privacy

- Off by default. Turn it on in Settings, choose Claude or Gemini, and paste that provider's API key. Get a Claude key from the Claude Console (platform.claude.com) and a Gemini key from Google AI Studio (aistudio.google.com). Keys are stored in the iPhone Keychain and only sent to `api.anthropic.com` or `generativelanguage.googleapis.com`.
- Nothing is sent unless you tap the button. Each tap is one request: a photo downscaled to 1024px plus the light reading, with low thinking effort and a short structured answer. Gemini requests are sent with storage turned off.
- Pick the model in Settings. Rough cost per ask:
  - Claude: Opus 5.5 about 3¢, Sonnet 5.5 about 1.5¢, Haiku 5.5 under 0.1¢.
  - Gemini: 4 Carbon about 3¢, 4 Neon about 2¢, 4 Hydrogen about 1¢, 3.5 Flash-Lite about 0.3¢.
  - Hydrogen and Flash-Lite also work on Google's free tier, but Google may use free-tier requests to improve its products.
  - The app shows the cost of each answer and a running total per provider.

### The manual

The app doesn't include or copy Fujifilm's manual. It opens the official pages from fujifilm-dsc.com. "Download PDF" fetches Fujifilm's PDF straight to your phone. The setup checklist and step text are the app's own wording.

## Screenshots

| Viewfinder | Full Auto | Where to set it |
|:---:|:---:|:---:|
| <img src="docs/screenshots/01-viewfinder.png" width="250"> | <img src="docs/screenshots/08-full-auto.png" width="250"> | <img src="docs/screenshots/02-camera-steps.png" width="250"> |
| **Astro** | **Night on a tripod** | **Low light, dark mode** |
| <img src="docs/screenshots/09-astro.png" width="250"> | <img src="docs/screenshots/04-night-tripod.png" width="250"> | <img src="docs/screenshots/06-low-light-dark.png" width="250"> |
| **Ask Claude** | **Ask Gemini** | **Practice mode** |
| <img src="docs/screenshots/07-ask-claude.png" width="250"> | <img src="docs/screenshots/11-ask-gemini.png" width="250"> | <img src="docs/screenshots/03-practice-mode.png" width="250"> |
| **Manual and setup checklist** | **Searching the manual** | **Settings** |
| <img src="docs/screenshots/10-manual.png" width="250"> | <img src="docs/screenshots/12-manual-search.png" width="250"> | <img src="docs/screenshots/05-settings.png" width="250"> |
| **Built-in flash** | **Flash setup steps** | **Tap to meter** |
| <img src="docs/screenshots/13-flash.png" width="250"> | <img src="docs/screenshots/14-flash-steps.png" width="250"> | <img src="docs/screenshots/16-spot-meter.png" width="250"> |
| **Zoom position** | **Your own lens** | **Adding a lens** |
| <img src="docs/screenshots/17-zoom.png" width="250"> | <img src="docs/screenshots/18-custom-lens.png" width="250"> | <img src="docs/screenshots/19-lens-editor.png" width="250"> |
| **Review a shot** | **First-run walkthrough** | **Large text** |
| <img src="docs/screenshots/20-review-shot.png" width="250"> | <img src="docs/screenshots/21-walkthrough.png" width="250"> | <img src="docs/screenshots/23-large-text.png" width="250"> |
| **Shot journal** | **Bracketing** | **Practice scenes** |
| <img src="docs/screenshots/25-journal.png" width="250"> | <img src="docs/screenshots/26-bracketing.png" width="250"> | <img src="docs/screenshots/27-practice-scenes.png" width="250"> |
| **Depth of field** | **Depth of field, portrait** | **Same light, other choices** |
| <img src="docs/screenshots/29-depth-of-field.png" width="250"> | <img src="docs/screenshots/30-depth-portrait.png" width="250"> | <img src="docs/screenshots/31-equivalents.png" width="250"> |
| **ND filter** | **What's moving?** | **Read the light** |
| <img src="docs/screenshots/32-nd-filter.png" width="250"> | <img src="docs/screenshots/33-action-subject.png" width="250"> | <img src="docs/screenshots/34-read-the-light.png" width="250"> |
| **Read the light: result** | **Teaching cards, folded** | **Challenges** |
| <img src="docs/screenshots/35-light-result.png" width="250"> | <img src="docs/screenshots/36-folded-cards.png" width="250"> | <img src="docs/screenshots/37-challenges.png" width="250"> |
| **Checking a challenge photo** | **Today's challenge** | **A day in Japan** |
| <img src="docs/screenshots/38-challenge-check.png" width="250"> | <img src="docs/screenshots/39-challenge-card.png" width="250"> | <img src="docs/screenshots/40-japan-challenges.png" width="250"> |
| **Japan day on the coach sheet** | **Setting up for calibration** | **Learn manual mode** |
| <img src="docs/screenshots/41-japan-card.png" width="250"> | <img src="docs/screenshots/43-calibration-setup.png" width="250"> | <img src="docs/screenshots/44-learn.png" width="250"> |
| **Cheat sheet** | **Lesson: shutter speed** | **Lesson: aperture** |
| <img src="docs/screenshots/45-cheat-sheet.png" width="250"> | <img src="docs/screenshots/46-lesson-shutter.png" width="250"> | <img src="docs/screenshots/47-lesson-aperture.png" width="250"> |

Taken in the iOS Simulator in demo mode: there's no camera there, so the app shows an illustrated scene and a fixed light reading. CI regenerates them on every build (see the `screenshots` artifact), or run `scripts/screenshots.sh` on a Mac.

## Installing

Requires iOS 26 or later. Every release has an **unsigned** `.ipa` attached ([Releases](../../releases)). iOS won't install an unsigned app directly, so sign and install it with a sideloading tool such as AltStore, SideStore or Sideloadly, using your own Apple ID.

## Building

CI (`.github/workflows/build.yml`) runs on macOS, generates the Xcode project with [XcodeGen](https://github.com/yonaskolb/XcodeGen), runs the unit tests on an iOS Simulator (`scripts/test.sh`), builds without code signing and packages `Payload/XT50Coach.app` into an `.ipa`. A failing test stops the build, so nothing is released.

The tests (`XT50CoachTests`) cover the exposure engine (every shot type, very bright and very dark scenes, astro, flash sync speed, reach and roles), the camera steps (shutter dial position, T, aperture ring vs front command dial, flash steps) and the maths that reads X-T50 photos for calibration.

- Push to `main`: the IPA is attached to the workflow run as an artifact.
- Every build also produces simulator screenshots (`screenshots` artifact).
- When `MARKETING_VERSION` in `project.yml` changes (e.g. to `0.2.0`), the next push to `main` creates the release `v0.2.0` with the IPA attached. Pushing a `v*` tag also publishes a release.

To build locally:

```sh
brew install xcodegen
xcodegen generate
open XT50Coach.xcodeproj
```

## Caveats

- The phone meters the scene from where *it* is, much like the camera's average metering. Backlit subjects, snow and night skies can still fool it. Check the histogram after a test shot.
- The control positions on the diagram are a schematic. If anything differs from your camera, follow the X-T50 manual.
