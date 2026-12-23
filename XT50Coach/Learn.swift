import SwiftUI

/// Where the Learn section on the manual screen leads.
enum LearnRoute: Hashable, Identifiable {
    case cheatSheet
    case lesson(Int)

    var id: String {
        switch self {
        case .cheatSheet: return "cheat"
        case let .lesson(n): return "lesson\(n)"
        }
    }
}

/// The lens selected on the main screen, read from the same settings.
private struct CurrentLens {
    let lens: Lens

    init(lensID: String, custom: String) {
        lens = CustomLens.allLenses(custom).first { $0.id == lensID } ?? Lens.all[0]
    }
}

// MARK: - Learn section (top of the manual screen)

struct LearnSection: View {
    @AppStorage("lessonsDone") private var doneRaw = ""
    let open: (LearnRoute) -> Void

    private var done: Set<Int> { Set(doneRaw.split(separator: ",").compactMap { Int($0) }) }

    var body: some View {
        SpecSection {
            Button { open(.cheatSheet) } label: {
                row(icon: "list.bullet.rectangle", title: "Cheat sheet", detail: "Shutter, aperture and ISO on one page")
            }
            ForEach(Lesson.all) { lesson in
                Button { open(.lesson(lesson.number)) } label: {
                    HStack(spacing: 12) {
                        Text(String(format: "%02d", lesson.number))
                            .font(Theme.mono(11, .bold))
                            .frame(width: 26, height: 20)
                            .foregroundStyle(done.contains(lesson.number) ? Theme.onSignal : Theme.ink)
                            .background(done.contains(lesson.number) ? Theme.signal : .clear)
                            .overlay(Rectangle().strokeBorder(done.contains(lesson.number) ? Theme.signal : Theme.rule, lineWidth: 1))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lesson.title).font(Theme.mono(13, .bold)).foregroundStyle(Theme.ink)
                            Text(lesson.summary).font(.footnote).foregroundStyle(Theme.inkMuted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: done.contains(lesson.number) ? "checkmark" : "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(done.contains(lesson.number) ? Theme.signalText : Theme.inkMuted)
                    }
                }
                .accessibilityLabel("Lesson \(lesson.number): \(lesson.title)\(done.contains(lesson.number) ? ", done" : "")")
            }
        } header: {
            HStack {
                Text("Learn manual mode")
                Spacer()
                Text("\(done.count)/\(Lesson.all.count)").font(Theme.mono(12, .bold))
            }
        } footer: {
            Text("Six short lessons with the camera in your hands, a few minutes each. The cheat sheet is the one-page version.")
        }
    }

    private func row(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 26).foregroundStyle(Theme.signalText)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.mono(13, .bold)).foregroundStyle(Theme.ink)
                Text(detail).font(.footnote).foregroundStyle(Theme.inkMuted)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.inkMuted)
        }
    }
}

struct LearnDestination: View {
    let route: LearnRoute

    var body: some View {
        switch route {
        case .cheatSheet: CheatSheetView()
        case let .lesson(n): LessonView(number: n)
        }
    }
}

// MARK: - Cheat sheet

struct CheatSheetView: View {
    @AppStorage("lensID") private var lensID = Lens.all[0].id
    @AppStorage("customLenses") private var customLenses = ""

    private var lens: Lens { CurrentLens(lensID: lensID, custom: customLenses).lens }

    /// Printed dial speeds with the ⅓-stop values one and two clicks either side.
    private static let dialRows: [Double] = [15, 30, 60, 125, 250, 500].map { 1 / $0 }

    var body: some View {
        List {
            SpecSection {
                cheatRow("Auto mode lever", "Off AUTO. Next to the shutter speed dial.")
                cheatRow("Exposure comp. dial", "At 0. Top plate, far right.")
                cheatRow("Check", "The screen shows M when the shutter dial and the aperture are both set by hand, not on A.")
            } header: {
                Text("First, once")
            }

            SpecSection {
                cheatRow("Shutter speed",
                         "Big dial, top right: pick the printed number closest to what you want. Then the rear command dial (under your thumb, next to AF ON) gives the in-between values, ⅓ stop per click, a click or two either side of the dial.")
                cheatRow("Aperture", apertureText)
                cheatRow("ISO",
                         "Press Q (back, right of the screen), highlight ISO and turn the rear command dial. Pick a number, not AUTO. Also MENU/OK → SHOOTING SETTING → ISO.")
            } header: {
                Text("The three settings")
            } footer: {
                Text("Lens: \(lens.name). Change it with the lens button on the main screen.")
            }

            SpecSection {
                HStack {
                    Text("Slower").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Big dial").frame(width: 70)
                    Text("Faster").frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(Theme.mono(10, .bold))
                .foregroundStyle(Theme.inkMuted)
                ForEach(Self.dialRows, id: \.self) { dial in
                    let (slower, faster) = Self.neighbours(dial)
                    HStack {
                        Text(slower.map(Scales.shutterLabel).joined(separator: "  "))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(Int((1 / dial).rounded()))")
                            .font(Theme.mono(14, .bold))
                            .frame(width: 70)
                            .padding(.vertical, 2)
                            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                        Text(faster.map(Scales.shutterLabel).joined(separator: "  "))
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .font(Theme.mono(12))
                    .monospacedDigit()
                }
            } header: {
                Text("In-between shutter speeds")
            } footer: {
                Text("Set the big dial to the middle number, then click the rear command dial towards the value you want. The camera shows only the bottom of the fraction: 25 means 1/25. A smaller number is slower and lets in more light. If the screen won't reach a value, move the big dial one number.")
            }

            SpecSection {
                cheatRow("Longer than 1 s", "Big dial to T, then set the time with the rear command dial.")
                cheatRow("Before you shoot", "Half-press the shutter button. The exposure scale on the left edge of the screen should sit near 0.")
                if !lens.hasRing {
                    cheatRow("Front dial does nothing?", "MENU/OK → SET UP → BUTTON/DIAL SETTING → APERTURE SETTING → MANUAL (or AUTO + MANUAL).")
                }
                cheatRow("Brighter / darker", "Each step is one stop: shutter 1/60 → 1/30, aperture f/5.6 → f/4, or ISO 400 → 800 all double the light.")
            } header: {
                Text("Good to know")
            }
        }
        .specForm()
        .navigationTitle("Cheat sheet")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var apertureText: String {
        let control = lens.hasRing
            ? "Aperture ring on the lens: turn it off A to the f-number you want."
            : "Front command dial (front of the grip, under the shutter button). This lens has no aperture ring."
        guard lens.isZoom, let tele = lens.widestTele, tele > lens.widest + 0.01 else { return control }
        return control + " Zoom first: it opens to \(Scales.apertureLabel(lens.widest)) at \(Int(lens.shortest))mm but only \(Scales.apertureLabel(tele)) at \(Int(lens.focal))mm."
    }

    private func cheatRow(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(Theme.mono(13, .bold)).foregroundStyle(Theme.ink)
            Text(text).font(.subheadline).foregroundStyle(Theme.inkMuted)
        }
        .padding(.vertical, 2)
    }

    /// The ⅓-stop speeds two and one click slower, and one and two clicks faster, than a dial position.
    static func neighbours(_ dial: Double) -> (slower: [Double], faster: [Double]) {
        let list = Scales.shutters   // longest first
        guard let i = list.firstIndex(where: { abs(log2($0 / dial)) < 0.05 }) else { return ([], []) }
        let slower = (1...2).reversed().compactMap { i - $0 >= 0 ? list[i - $0] : nil }
        let faster = (1...2).compactMap { i + $0 < list.count ? list[i + $0] : nil }
        return (slower, faster)
    }
}

// MARK: - Lessons

struct Lesson: Identifiable {
    let number: Int
    let title: String
    let summary: String
    /// Plain explanation of the idea.
    let idea: String
    /// Controls to point at on the drawing, in order.
    let controls: [CameraControl]
    /// How to do it on the X-T50. The lens decides some of the wording.
    let how: (Lens) -> [String]
    /// A small task with the camera.
    let tryIt: (Lens) -> [String]
    /// What should happen if it worked.
    let check: String

    var id: Int { number }

    static let all: [Lesson] = [
        Lesson(
            number: 1, title: "Switch to manual",
            summary: "Get the camera listening to your dials.",
            idea: "In AUTO the X-T50 ignores the dials. Off AUTO, each dial you take off A becomes yours: shutter dial and aperture both off A is full manual, shown as M on the screen.",
            controls: [.autoLever, .shutterDial, .expCompDial],
            how: { lens in
                [
                    "Move the auto mode lever (beside the shutter speed dial) off AUTO.",
                    "Turn the shutter speed dial off A, to any number.",
                    lens.hasRing ? "Turn the aperture ring off A." : "Turn the front command dial until the screen shows an f-number instead of A.",
                    "Set the exposure compensation dial (far right) to 0.",
                ]
            },
            tryIt: { _ in
                [
                    "Look at the bottom left of the screen and find the M.",
                    "Optional: MENU/OK → SET UP → SCREEN SET-UP → PREVIEW EXP./WB IN MANUAL MODE → PREVIEW EXP./WB, so the screen gets brighter or darker as you change settings.",
                ]
            },
            check: "The screen shows M. If it shows A, S or P, one of the dials is still on A."),

        Lesson(
            number: 2, title: "Shutter speed: time",
            summary: "How long light gets in, and what moves.",
            idea: "Shutter speed is how long the sensor sees the scene. Halve the time (1/60 → 1/125) and you get half the light: one stop darker. Fast speeds freeze movement; slow ones blur it, including your own shake. Hand-held, about 1/(focal length × 1.5) is safe; the X-T50's stabiliser lets you go a bit slower.",
            controls: [.shutterDial, .rearDial],
            how: { _ in
                [
                    "The big shutter speed dial gives the printed speeds: …15, 30, 60, 125, 250….",
                    "The rear command dial (under your thumb) adds the in-between values in ⅓-stop clicks, a click or two either side of the dial.",
                    "The screen shows only the bottom of the fraction: 25 means 1/25 s.",
                    "For more than a second, set the dial to T and choose the time with the rear command dial.",
                ]
            },
            tryIt: { _ in
                [
                    "Set the dial to 30, then click the rear dial once towards slower: the screen should say 25.",
                    "Now set 250 and watch the screen get darker (with exposure preview on).",
                    "Photograph something moving at 1/30, then at 1/500, and compare.",
                ]
            },
            check: "You can reach any speed the app suggests: big dial to the nearest printed number, then the rear dial."),

        Lesson(
            number: 3, title: "Aperture: depth",
            summary: "How wide the lens opens, and how much is sharp.",
            idea: "The f-number is the size of the opening: a smaller number is a bigger opening, more light and a blurrier background. Each full step (f/4 → f/5.6 → f/8) halves the light. Wide open suits portraits and low light; around f/8 keeps a landscape sharp front to back.",
            controls: [.apertureRing, .frontDial],
            how: { lens in
                var steps = [lens.hasRing
                    ? "Turn the aperture ring on the lens; the screen shows the f-number."
                    : "Turn the front command dial (front of the grip, under the shutter button); this lens has no aperture ring."]
                if lens.isZoom, let tele = lens.widestTele, tele > lens.widest + 0.01 {
                    steps.append("On this zoom the widest opening changes: \(Scales.apertureLabel(lens.widest)) at \(Int(lens.shortest))mm, \(Scales.apertureLabel(tele)) at \(Int(lens.focal))mm. Zoom first, then set it.")
                }
                if !lens.hasRing {
                    steps.append("If the dial does nothing: MENU/OK → SET UP → BUTTON/DIAL SETTING → APERTURE SETTING → MANUAL.")
                }
                return steps
            },
            tryIt: { lens in
                [
                    "Focus on something close with a background a few metres behind it.",
                    "Shoot at \(Scales.apertureLabel(lens.widest)), then at f/11, keeping the brightness similar with the shutter speed.",
                    "Compare the backgrounds on playback.",
                ]
            },
            check: "The wide-open shot has a soft background; at f/11 the background is much sharper."),

        Lesson(
            number: 4, title: "ISO: brightness",
            summary: "The sensor's boost, and its cost.",
            idea: "ISO brightens the picture after the light has come in. Double it (400 → 800) for one stop brighter, at the cost of grain. Set shutter speed and aperture for the photo you want first, then use ISO to make up the brightness. The X-T50's base is ISO 125.",
            controls: [.qButton, .rearDial],
            how: { _ in
                [
                    "Press Q (back, right of the screen) and highlight ISO.",
                    "Turn the rear command dial to choose a number, not AUTO, so it stays where you put it.",
                    "Also in MENU/OK → SHOOTING SETTING → ISO.",
                ]
            },
            tryIt: { _ in
                [
                    "Indoors, shoot the same scene at ISO 400 and at ISO 6400, changing the shutter speed to keep the brightness the same.",
                    "Zoom in on playback and compare the grain in the dark areas.",
                ]
            },
            check: "You can change ISO in a few seconds, and you've seen how much grain a high ISO adds."),

        Lesson(
            number: 5, title: "Read the exposure scale",
            summary: "What the camera's meter thinks of your settings.",
            idea: "In manual the camera still measures the light. The exposure scale on the left edge of the screen shows how your settings compare: a marker at 0 is what the meter thinks is right, below is darker, above is brighter, in stops. It's a guide, not the law: snow, night skies and backlight fool it.",
            controls: [.shutterButton, .rearDial],
            how: { _ in
                [
                    "Half-press the shutter button and look at the scale on the left edge of the screen.",
                    "Change any one setting and watch the marker move: one stop is three ⅓-stop clicks.",
                    "After the shot, check the histogram on playback; it's more honest than the scale.",
                ]
            },
            tryIt: { _ in
                [
                    "Set the app's suggested settings and half-press: the marker should be near 0.",
                    "Click the rear dial three times towards faster: the marker drops about one stop.",
                    "Click back three times to return to 0.",
                ]
            },
            check: "You can tell at a glance whether a shot will be darker or brighter than the meter suggests."),

        Lesson(
            number: 6, title: "Put it together",
            summary: "The order that makes manual quick.",
            idea: "Decide what matters most, set that first, set the next for the light, and use ISO last to bring the scale to 0. Moving things: shutter speed first. Background blur or depth: aperture first. Then follow the app until reading the light becomes second nature.",
            controls: [.autoLever, .shutterDial, .frontDial, .qButton, .shutterButton],
            how: { lens in
                [
                    "1. The priority setting: shutter speed for motion, aperture for depth.",
                    "2. The other one, as far as hand-holding and the lens allow\(lens.hasRing ? "" : " (front command dial for aperture)").",
                    "3. ISO last, until the exposure scale sits near 0.",
                    "4. Take the shot, check it, and adjust by a stop if needed.",
                ]
            },
            tryIt: { _ in
                [
                    "Point the app at a scene, set its three values on the camera and take the photo.",
                    "Then try one setting of your own choosing for the same scene, and compare.",
                    "Use Review a shot (Settings) to see how many stops off each one was.",
                ]
            },
            check: "You can set a shot from scratch in under a minute and know why each value is what it is."),
    ]
}

struct LessonView: View {
    let number: Int
    @AppStorage("lessonsDone") private var doneRaw = ""
    @AppStorage("lensID") private var lensID = Lens.all[0].id
    @AppStorage("customLenses") private var customLenses = ""
    @State private var highlight: CameraControl?

    private var lesson: Lesson { Lesson.all.first { $0.number == number } ?? Lesson.all[0] }
    private var lens: Lens { CurrentLens(lensID: lensID, custom: customLenses).lens }
    private var done: Set<Int> { Set(doneRaw.split(separator: ",").compactMap { Int($0) }) }
    /// Controls that apply to this lens (aperture ring or front dial, not both).
    private var controls: [CameraControl] {
        lesson.controls.filter { control in
            switch control {
            case .apertureRing: return lens.hasRing
            case .frontDial: return !lens.hasRing || !lesson.controls.contains(.apertureRing)
            default: return true
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Lesson \(String(format: "%02d", lesson.number)) of \(String(format: "%02d", Lesson.all.count))")
                        .font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.signalText)
                    Text(lesson.title).font(Theme.mono(22, .bold, relativeTo: .title2))
                    Text(lesson.idea).font(.body).foregroundStyle(Theme.inkMuted)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Where it is").specHeading()
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(controls, id: \.self) { control in
                                Button { withAnimation(.snappy) { highlight = control } } label: {
                                    SpecChip(title: Self.name(control), selected: (highlight ?? controls.first) == control)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    CameraDiagram(highlight: highlight ?? controls.first, showsLegend: false)
                }
                .card()

                block("How", lesson.how(lens), numbered: true)
                block("Try it", lesson.tryIt(lens), numbered: false)

                HStack(alignment: .top, spacing: 10) {
                    Text("✓").font(Theme.mono(13, .bold)).foregroundStyle(Theme.onSignal)
                        .frame(width: 22, height: 22).background(Theme.signal)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("You've got it when").font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
                        Text(lesson.check).font(.subheadline)
                    }
                }
                .card()

                if done.contains(lesson.number) {
                    Button("Mark as not done") { setDone(false) }
                        .buttonStyle(OutlineButtonStyle())
                } else {
                    Button("I've done this") { setDone(true) }
                        .buttonStyle(SignalButtonStyle())
                }
                if let next = Lesson.all.first(where: { $0.number == lesson.number + 1 }) {
                    NavigationLink(value: LearnRoute.lesson(next.number)) {
                        HStack {
                            Text("Next: \(next.title)").font(Theme.mono(13, .bold))
                            Spacer()
                            Image(systemName: "arrow.right")
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(14)
                        .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(Theme.ground)
        .navigationTitle("Lesson \(lesson.number)")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: number) { _, _ in highlight = nil }
    }

    private func block(_ title: String, _ lines: [String], numbered: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).specHeading()
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(numbered ? String(format: "%02d", index + 1) : "→")
                        .font(Theme.mono(11, .bold))
                        .foregroundStyle(numbered ? Theme.ink : Theme.signalText)
                        .frame(width: 22, alignment: .leading)
                    Text(line).font(.subheadline)
                }
            }
        }
        .card()
    }

    private func setDone(_ value: Bool) {
        var set = done
        if value { set.insert(lesson.number) } else { set.remove(lesson.number) }
        doneRaw = set.sorted().map(String.init).joined(separator: ",")
    }

    static func name(_ control: CameraControl) -> String {
        switch control {
        case .shutterDial: return "Shutter dial"
        case .apertureRing: return "Aperture ring"
        case .frontDial: return "Front dial"
        case .rearDial: return "Rear dial"
        case .expCompDial: return "Exp. comp."
        case .filmSimDial: return "Film sim"
        case .qButton: return "Q button"
        case .shutterButton: return "Shutter button"
        case .autoLever: return "Auto lever"
        case .focusSelector: return "Focus mode"
        case .menuButton: return "MENU/OK"
        case .flashLever: return "Flash lever"
        }
    }
}
