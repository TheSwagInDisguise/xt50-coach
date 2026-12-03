# X-T50 Coach

An iPhone app that teaches you how to shoot in full manual on a Fujifilm X-T50.

Point your phone at what you want to photograph. The app:

1. **Meters the light**: it reads the exposure the iPhone camera picks and converts it to a scene brightness (EV).
2. **Works out what you're shooting** (portrait, landscape, action, everyday, low light or night) using Apple's on-device Vision framework. You can also pick the type yourself.
3. **Suggests aperture, shutter speed and ISO**, and explains which one matters most for that kind of shot and why.
4. **Shows where each setting lives on the X-T50**, step by step, on a top-view diagram of the camera.
5. **Practice mode**: guess the settings first, then see how many stops off you were and what each difference would change.
6. **Ask Claude (optional)**: for tricky light such as backlight, snow, sunsets or stage lighting, tap **Ask Claude**. It looks at the frame and the light reading and suggests adjusted settings, a metering mode and a focus tip, which can drive the camera steps.

Everything except Ask Claude runs on your phone, with no account and no network.

### Ask Claude: cost and privacy

- Off by default. Turn it on in Settings and paste an Anthropic API key (create one in the Claude Console at platform.claude.com). The key is stored in the iPhone Keychain and only sent to `api.anthropic.com`.
- Nothing is sent unless you tap the button. Each tap is one request: a photo downscaled to 1024px plus the light reading, at low effort with a short structured answer.
- Pick the model in Settings. Rough cost per ask: Opus 5.5 about 3¢, Sonnet 5.5 about 1.5¢, Haiku 5.5 under 0.1¢. The app shows the actual cost of each answer and a running total.

## Screenshots

| Meter & suggestion | Where to set it | Practice mode |
|---|---|---|
| <img src="docs/screenshots/01-meter-landscape.png" width="240"> | <img src="docs/screenshots/02-camera-steps.png" width="240"> | <img src="docs/screenshots/03-practice-mode.png" width="240"> |
| **Night on a tripod** | **Settings** | **Low light (dark mode)** |
| <img src="docs/screenshots/04-night-tripod.png" width="240"> | <img src="docs/screenshots/05-settings.png" width="240"> | <img src="docs/screenshots/06-low-light-dark.png" width="240"> |
| **Ask Claude (tricky light)** | | |
| <img src="docs/screenshots/07-ask-claude.png" width="240"> | | |

Screenshots come from the iOS Simulator in demo mode (it has no camera, so the app shows an illustrated scene and a fixed light reading). CI regenerates them on every build: see the `screenshots` artifact, or run `scripts/screenshots.sh` on a Mac.

## Installing

Every tagged release has an **unsigned** `.ipa` attached ([Releases](../../releases)). iOS won't install an unsigned app directly, so sign and install it with a sideloading tool such as AltStore, SideStore or Sideloadly, using your own Apple ID.

## Building

CI (`.github/workflows/build.yml`) runs on macOS, generates the Xcode project with [XcodeGen](https://github.com/yonaskolb/XcodeGen), builds without code signing and packages `Payload/XT50Coach.app` into an `.ipa`.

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
