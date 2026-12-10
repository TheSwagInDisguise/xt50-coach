import SwiftUI

/// Reading the light without a meter: the bands a photographer learns to recognise, brightest first.
enum LightBand: Int, CaseIterable, Identifiable {
    case sun, hazy, shade, indoorBright, indoorDim, nightStreet, moon

    var id: Int { rawValue }

    static func of(_ ev: Double) -> LightBand {
        switch ev {
        case 14...: return .sun
        case 12..<14: return .hazy
        case 9..<12: return .shade
        case 6..<9: return .indoorBright
        case 3..<6: return .indoorDim
        case 0..<3: return .nightStreet
        default: return .moon
        }
    }

    var title: String {
        switch self {
        case .sun: return "Bright sun"
        case .hazy: return "Hazy sun or bright cloud"
        case .shade: return "Open shade or overcast"
        case .indoorBright: return "Bright indoors or sunset"
        case .indoorDim: return "Dim indoors or blue hour"
        case .nightStreet: return "Lit streets at night"
        case .moon: return "Moonlight or starlight"
        }
    }

    var range: String {
        switch self {
        case .sun: return "EV 14–16"
        case .hazy: return "EV 12–13"
        case .shade: return "EV 9–11"
        case .indoorBright: return "EV 6–8"
        case .indoorDim: return "EV 3–5"
        case .nightStreet: return "EV 0–2"
        case .moon: return "below EV 0"
        }
    }

    var representativeEV: Double {
        switch self {
        case .sun: return 15
        case .hazy: return 13
        case .shade: return 10
        case .indoorBright: return 7
        case .indoorDim: return 4
        case .nightStreet: return 1
        case .moon: return -4
        }
    }
}

enum LightScoring {
    /// 10 for the right band, 5 for a neighbouring one.
    static func score(guess: LightBand, ev: Double) -> Int {
        switch abs(guess.rawValue - LightBand.of(ev).rawValue) {
        case 0: return 10
        case 1: return 5
        default: return 0
        }
    }

    /// The shutter speed for f/16 at ISO 100 (Sunny 16 is EV 15: f/16 at 1/100).
    static func sunny16Shutter(ev: Double) -> Double {
        Scales.nearest(256 / pow(2, ev), in: Scales.shutters)
    }
}

/// Practice reading the light: guess how bright each practice scene is before seeing its EV.
struct LightDrillView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lightDrillBest") private var best = 0
    @State private var index = 0
    @State private var guesses: [Int: LightBand] = [:]

    private var scenario: PracticeScenario { PracticeScenario.all[index] }
    private var guess: LightBand? { guesses[scenario.id] }
    private var total: Int {
        PracticeScenario.all.reduce(0) { sum, s in sum + (guesses[s.id].map { LightScoring.score(guess: $0, ev: s.ev) } ?? 0) }
    }
    private var finished: Bool { guesses.count == PracticeScenario.all.count }
    private var maxScore: Int { PracticeScenario.all.count * 10 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    scoreBar
                    sceneCard
                    if let guess {
                        resultCard(guess)
                    } else {
                        choices
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle("Read the light")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear(perform: applyDemo)
        }
    }

    private var scoreBar: some View {
        HStack {
            Text(String(format: "SCENE %02d / %02d", index + 1, PracticeScenario.all.count))
            Spacer()
            Text("SCORE \(total)")
            if best > 0 { Text("· BEST \(best)").foregroundStyle(Theme.inkMuted) }
        }
        .font(Theme.mono(12, .bold))
        .monospacedDigit()
        .padding(.vertical, 6)
        .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 2) }
        .accessibilityElement(children: .combine)
    }

    private var sceneCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            DemoSceneView(shot: scenario.shot, indoor: scenario.indoor)
                .frame(height: 170)
                .clipped()
                .accessibilityHidden(true)
            Text(scenario.title).font(Theme.mono(15, .bold))
            Text(scenario.detail).font(.callout).foregroundStyle(Theme.inkMuted)
        }
        .card()
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How bright is it?").specHeading()
            Text("No meter: judge it from the scene, as you would before raising the camera.")
                .font(.footnote).foregroundStyle(Theme.inkMuted)
            ForEach(LightBand.allCases) { band in
                Button {
                    withAnimation(.snappy) { guesses[scenario.id] = band }
                    if finished { best = max(best, total) }
                } label: {
                    HStack {
                        Text(band.title)
                        Spacer()
                        Text(band.range).foregroundStyle(Theme.inkMuted)
                    }
                    .font(Theme.mono(13))
                    .padding(.vertical, 10).padding(.horizontal, 12)
                    .frame(maxWidth: .infinity)
                    .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressDimStyle())
                .foregroundStyle(Theme.ink)
            }
        }
        .card()
    }

    private func resultCard(_ guess: LightBand) -> some View {
        let actual = LightBand.of(scenario.ev)
        let points = LightScoring.score(guess: guess, ev: scenario.ev)
        let off = guess.rawValue - actual.rawValue
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("+\(points)").font(Theme.mono(28, .bold)).foregroundStyle(points == 10 ? Theme.ink : Theme.signalText)
                Text("of 10").font(Theme.mono(12)).foregroundStyle(Theme.inkMuted)
            }
            Text("It's EV \(String(format: "%.0f", scenario.ev).replacingOccurrences(of: "-", with: "−")): \(actual.title.lowercased()).")
                .font(.headline)
            if off != 0 {
                Text("You said \(guess.title.lowercased()): \(off < 0 ? "brighter" : "darker") than it is.")
                    .font(.callout)
            }
            Text("Sunny 16 rule: in bright sun, f/16 with the shutter at 1 over the ISO (1/100 at ISO 100). Each step down this list needs about 2–3 stops more light. Here at ISO 100, f/16 would need \(Scales.shutterLabel(LightScoring.sunny16Shutter(ev: scenario.ev))).")
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
            if finished {
                Text("All \(PracticeScenario.all.count) scenes done: \(total) of \(maxScore).")
                    .font(Theme.mono(13, .bold))
                Button("Start again") {
                    guesses = [:]
                    go(to: 0)
                }
                .buttonStyle(SignalButtonStyle())
            } else {
                Button("Next scene") { go(to: nextUnanswered) }
                    .buttonStyle(SignalButtonStyle())
            }
        }
        .card()
    }

    private var nextUnanswered: Int {
        let count = PracticeScenario.all.count
        return (1...count).map { (index + $0) % count }.first { guesses[PracticeScenario.all[$0].id] == nil } ?? 0
    }

    private func go(to i: Int) {
        withAnimation(.snappy) { index = i }
    }

    /// Screenshots: `-demoLightScene N` opens scene N; `-demoLightGuess B` answers it with band B.
    private func applyDemo() {
        guard CameraManager.isDemo else { return }
        let defaults = UserDefaults.standard
        let n = defaults.integer(forKey: "demoLightScene")
        guard n > 0 else { return }
        index = min(n, PracticeScenario.all.count) - 1
        for i in 0..<index {
            let s = PracticeScenario.all[i]
            guesses[s.id] = LightBand.of(s.ev + (i % 3 == 0 ? 3 : 0))
        }
        if let raw = defaults.string(forKey: "demoLightGuess"), let b = Int(raw), let band = LightBand(rawValue: b) {
            guesses[scenario.id] = band
        }
    }
}
