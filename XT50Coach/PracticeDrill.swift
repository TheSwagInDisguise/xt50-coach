import SwiftUI

/// A practice scene with a fixed light level, for practising without the camera.
struct PracticeScenario: Identifiable, Equatable {
    let id: Int
    let title: String
    let detail: String
    let shot: ShotType
    let ev: Double
    var indoor = false

    static let all: [PracticeScenario] = [
        .init(id: 1, title: "Mountain lake at midday", detail: "Bright sun, everything from the rocks at your feet to the peaks should be sharp.", shot: .landscape, ev: 15),
        .init(id: 2, title: "Friend in open shade", detail: "Under a tree on a sunny day. You want them sharp and the background soft.", shot: .portrait, ev: 12),
        .init(id: 3, title: "Football in late-afternoon sun", detail: "Players sprinting across the pitch. Freeze them.", shot: .action, ev: 12),
        .init(id: 4, title: "Street market, cloudy", detail: "Stalls and passers-by; you're walking and shooting quickly.", shot: .everyday, ev: 11),
        .init(id: 5, title: "Café interior", detail: "Warm lamps, no tripod, a friend across the table.", shot: .lowLight, ev: 6, indoor: true),
        .init(id: 6, title: "City skyline after dusk", detail: "Camera on a tripod, the buildings lit up against a deep blue sky.", shot: .night, ev: 4),
        .init(id: 7, title: "Milky Way, no moon", detail: "Far from town on a clear night. Tripod, widest lens setting.", shot: .astro, ev: -6),
        .init(id: 8, title: "Dog on a sunny beach", detail: "Sand, sea and a dog chasing a ball at full speed.", shot: .action, ev: 15),
        .init(id: 9, title: "Portrait by a window", detail: "Soft daylight from the side, indoors.", shot: .portrait, ev: 8, indoor: true),
        .init(id: 10, title: "Forest trail under the canopy", detail: "Dappled, dim light between the trees. Hand-held.", shot: .landscape, ev: 9),
    ]
}

enum PracticeScoring {
    /// The setting that matters most for each kind of shot.
    enum Key: String { case aperture, shutter, iso }

    static func key(for shot: ShotType) -> Key {
        switch shot {
        case .portrait, .landscape, .everyday, .lowLight: return .aperture
        case .action, .astro: return .shutter
        case .night: return .iso
        }
    }

    /// 0…100: up to 60 for the overall brightness (nothing at 2 stops off) and up to 40 for getting the setting
    /// that matters most for this kind of shot close to the suggestion (full marks within ⅔ stop, half within 1⅓).
    static func score(n: Double, t: Double, iso: Int, answer: Recommendation, shot: ShotType) -> Int {
        let total = ExposureEngine.stops((n, t, Double(iso)), vs: (answer.aperture, answer.shutter, Double(answer.iso)))
        let brightness = 60 * max(0, 1 - abs(total) / 2)
        let keyStops: Double
        switch key(for: shot) {
        case .aperture: keyStops = abs(2 * log2(n / answer.aperture))
        case .shutter: keyStops = abs(log2(t / answer.shutter))
        case .iso: keyStops = abs(log2(Double(iso) / Double(answer.iso)))
        }
        let keyPoints: Double = keyStops <= 0.7 ? 40 : (keyStops <= 1.4 ? 20 : 0)
        return Int((brightness + keyPoints).rounded())
    }
}

/// Practice without the camera: illustrated scenes with fixed light, a guess for each and a running score.
struct PracticeDrillView: View {
    let lens: Lens
    @Environment(\.dismiss) private var dismiss
    @AppStorage("drillBest") private var best = 0
    @State private var index = 0
    @State private var revealed = false
    @State private var scores: [Int: Int] = [:]

    private var scenario: PracticeScenario { PracticeScenario.all[index] }
    private var answer: Recommendation { ExposureEngine.recommend(ev: scenario.ev, shot: scenario.shot, lens: lens) }
    private var total: Int { scores.values.reduce(0, +) }
    private var finished: Bool { scores.count == PracticeScenario.all.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    scoreBar
                    sceneCard
                    if !revealed {
                        Text("Settings for this scene with \(lens.shortName)? Pick them as you would on the camera.")
                            .font(.footnote).foregroundStyle(Theme.inkMuted)
                    } else {
                        ReadoutHeader(rec: answer, hidden: false, fromAI: false)
                    }
                    QuizView(answer: answer, lens: lens, revealed: $revealed, onCheck: { n, t, iso in
                        scores[scenario.id] = PracticeScoring.score(n: n, t: t, iso: iso, answer: answer, shot: scenario.shot)
                        if finished { best = max(best, total) }
                    }, allowsRetry: false)
                    .id(scenario.id)
                    if revealed, let points = scores[scenario.id] {
                        resultCard(points)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle("Practice scenes")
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
                .overlay(alignment: .topLeading) {
                    Text(String(format: "EV %.0f", scenario.ev).replacingOccurrences(of: "-", with: "−"))
                        .font(Theme.mono(11, .bold)).foregroundStyle(Theme.onSignal)
                        .padding(.horizontal, 5).padding(.vertical, 2).background(Theme.signal)
                        .padding(8)
                }
                .accessibilityHidden(true)
            Text(scenario.title).font(Theme.mono(15, .bold))
            Text(scenario.detail).font(.callout).foregroundStyle(Theme.inkMuted)
            Text("\(scenario.shot.title) · the setting that matters most: \(PracticeScoring.key(for: scenario.shot).rawValue)")
                .font(Theme.mono(11)).foregroundStyle(Theme.signalText)
        }
        .card()
    }

    private func resultCard(_ points: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("+\(points)").font(Theme.mono(28, .bold)).foregroundStyle(points >= 80 ? Theme.ink : Theme.signalText)
                Text("of 100").font(Theme.mono(12)).foregroundStyle(Theme.inkMuted)
            }
            if finished {
                Text("All \(PracticeScenario.all.count) scenes done: \(total) of \(PracticeScenario.all.count * 100).")
                    .font(Theme.mono(13, .bold))
                Button("Start again") {
                    scores = [:]
                    go(to: 0)
                }
                .buttonStyle(SignalButtonStyle())
            } else {
                Button("Next scene") { go(to: nextUnscored) }
                    .buttonStyle(SignalButtonStyle())
            }
        }
        .card()
    }

    private var nextUnscored: Int {
        let count = PracticeScenario.all.count
        return (1...count).map { (index + $0) % count }.first { scores[PracticeScenario.all[$0].id] == nil } ?? 0
    }

    private func go(to i: Int) {
        withAnimation(.snappy) {
            index = i
            revealed = false
        }
    }

    /// Screenshots: `-demoDrillScene N` opens scene N with a few earlier scenes already scored.
    private func applyDemo() {
        guard CameraManager.isDemo else { return }
        let n = UserDefaults.standard.integer(forKey: "demoDrillScene")
        guard n > 0 else { return }
        index = min(n, PracticeScenario.all.count) - 1
        for i in 0..<index { scores[PracticeScenario.all[i].id] = [84, 100, 62, 91, 73, 88][i % 6] }
        if UserDefaults.standard.bool(forKey: "demoRevealed") {
            // QuizView's starting guess, so the score matches the feedback it shows.
            scores[scenario.id] = PracticeScoring.score(n: max(5.6, lens.widest), t: 1.0 / 125, iso: 400,
                                                        answer: answer, shot: scenario.shot)
            revealed = true
        }
    }
}
