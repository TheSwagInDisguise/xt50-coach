import SwiftUI

/// Full-screen viewfinder with floating Liquid Glass controls and a draggable coach sheet.
struct ContentView: View {
    static let compactDetent = PresentationDetent.height(220)

    @StateObject private var camera = CameraManager()
    @StateObject private var ai = AIAssistant()
    @AppStorage("lensID") private var lensID = Lens.all[0].id
    // Key name predates Gemini support; it now enables Ask AI for either provider.
    @AppStorage("claudeEnabled") private var aiEnabled = false
    @AppStorage("aiProvider") private var providerID = AIProvider.claude.rawValue
    @AppStorage("claudeModel") private var claudeModelID = AIProvider.claude.defaultModel.id
    @AppStorage("geminiModel") private var geminiModelID = AIProvider.gemini.defaultModel.id
    @State private var manualShot: ShotType?
    @State private var lockedEV: Double?
    @State private var lockedShot: ShotType?
    @State private var practiceMode = false
    @State private var revealed = false
    @State private var selectedControl: CameraControl?
    @State private var modal: Modal?
    @State private var detent: PresentationDetent = ContentView.compactDetent
    @State private var scrollTarget: String?
    @Environment(\.scenePhase) private var phase

    private var lens: Lens { Lens.all.first { $0.id == lensID } ?? Lens.all[0] }
    private var ev: Double? { lockedEV ?? camera.ev100 }
    private var autoShot: ShotType { lockedShot ?? camera.detectedShot ?? .everyday }
    private var shot: ShotType { manualShot ?? autoShot }
    private var isLocked: Bool { lockedEV != nil }
    private var aiModel: AIModel {
        let provider = AIProvider(rawValue: providerID) ?? .claude
        return AIModel.find(provider == .claude ? claudeModelID : geminiModelID, provider: provider)
    }

    private enum Modal: Identifiable {
        case settings, manual, web(URL)
        var id: String {
            switch self {
            case .settings: return "settings"
            case .manual: return "manual"
            case let .web(url): return url.absoluteString
            }
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            viewfinder
                .ignoresSafeArea()
            topBar
                .padding(.horizontal, 16)
                .padding(.top, 4)
            if camera.permissionDenied {
                Label("Camera access is off. Turn it on in Settings → X-T50 Coach → Camera.",
                      systemImage: "camera.badge.ellipsis")
                    .font(.callout)
                    .padding()
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
                    .padding(.horizontal, 24)
                    .frame(maxHeight: .infinity)
            }
        }
        .sheet(isPresented: .constant(true)) {
            coachSheet
                .presentationDetents([Self.compactDetent, .medium, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled()
                .sheet(item: $modal) { modal in
                    switch modal {
                    case .settings:
                        SettingsView(lensID: $lensID, aiEnabled: $aiEnabled, providerID: $providerID)
                            .tint(Color.accentColor)
                    case .manual:
                        NavigationStack { ManualView(showsDoneButton: true) }
                    case let .web(url):
                        SafariView(url: url).ignoresSafeArea()
                    }
                }
        }
        .sensoryFeedback(.impact, trigger: isLocked)
        .onAppear {
            camera.start()
            applyDemoState()
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { camera.start() } else if newPhase == .background { camera.stop() }
        }
        .onChange(of: shot) { _, _ in
            revealed = false
            selectedControl = nil
        }
    }

    // MARK: Viewfinder

    @ViewBuilder
    private var viewfinder: some View {
        ZStack {
            if CameraManager.isDemo {
                DemoSceneView(shot: shot)
            } else {
                CameraPreview(session: camera.session)
            }
            ThirdsGrid()
        }
        .background(.black)
    }

    private var topBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ev.map { String(format: "EV %.1f", $0) } ?? "EV –")
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.snappy, value: ev.map { ($0 * 10).rounded() })
                    Text(isLocked ? "Reading locked" : camera.phoneReading)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .capsule)

                if isLocked {
                    Button(action: toggleLock) {
                        Image(systemName: "lock.fill").font(.title3).frame(width: 30, height: 34)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .tint(.orange)
                    .accessibilityLabel("Unlock reading")
                } else {
                    Button(action: toggleLock) {
                        Image(systemName: "lock.open").font(.title3).frame(width: 30, height: 34)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .disabled(camera.ev100 == nil)
                    .accessibilityLabel("Lock reading")
                }

                Button { modal = .manual } label: {
                    Image(systemName: "book").font(.title3).frame(width: 30, height: 34)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("X-T50 manual")

                Button { modal = .settings } label: {
                    Image(systemName: "gearshape").font(.title3).frame(width: 30, height: 34)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Settings")
            }
        }
    }

    private func toggleLock() {
        if isLocked {
            lockedEV = nil
            lockedShot = nil
        } else {
            lockedEV = camera.ev100
            lockedShot = camera.detectedShot
        }
    }

    // MARK: Coach sheet

    private var coachSheet: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let ev {
                        coachContent(ev: ev)
                    } else {
                        ProgressView("Metering…").frame(maxWidth: .infinity).padding(.top, 40)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
        .tint(Color.accentColor)
    }

    @ViewBuilder
    private func coachContent(ev: Double) -> some View {
        let baseline = ExposureEngine.recommend(ev: ev, shot: shot, lens: lens)
        let aiActive = !practiceMode && ai.useAdvice && ai.advice != nil
        let aiName = ai.answeredBy?.title ?? aiModel.provider.title
        let rec = aiActive ? ai.advice!.recommendation(lens: lens) : baseline
        let stepShot = aiActive ? (ai.advice!.shot ?? shot) : shot
        let steps = Guidance.steps(for: rec, shot: stepShot, lens: lens)
        let current = selectedControl ?? steps.first?.control

        ReadoutHeader(rec: rec, hidden: practiceMode && !revealed, fromAI: aiActive)
        shotChips

        if manualShot == nil && !practiceMode, let observation = camera.observation {
            AutoMonitorCard(observation: observation, current: autoShot, locked: isLocked)
                .id("auto")
        }

        Group {
            if practiceMode {
                QuizView(answer: baseline, lens: lens, revealed: $revealed)
            } else {
                RecommendationCard(rec: rec, aiName: aiActive ? aiName : nil)
            }
        }
        .id("results")

        Toggle(isOn: $practiceMode) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Practice mode")
                    Text("Guess the settings before you see them").font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "graduationcap")
            }
        }
        .card()
        .onChange(of: practiceMode) { _, _ in revealed = false }

        if !practiceMode {
            AIPanel(assistant: ai, enabled: aiEnabled, model: aiModel, lens: lens,
                    onAsk: { note in
                        ai.ask(camera: camera, ev: ev, shot: shot, baseline: baseline, lens: lens,
                               note: note, model: aiModel)
                    },
                    openSettings: { modal = .settings })
                .id("claude")
        }

        if !practiceMode || revealed {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Set it on your X-T50").font(.title3.bold())
                    Spacer()
                    if aiActive {
                        Label(aiName, systemImage: "sparkles")
                            .font(.caption.bold())
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text(lens.name).font(.caption).foregroundStyle(.secondary)
                CameraDiagram(highlight: current)
                VStack(spacing: 4) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        StepRow(number: index + 1, step: step, selected: current == step.control,
                                onManual: { modal = .web($0) }) {
                            withAnimation(.snappy) { selectedControl = step.control }
                        }
                    }
                }
            }
            .card()
            .id("steps")
        }
    }

    private var shotChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip(title: "Full Auto · \(autoShot.title)", icon: "eye", selected: manualShot == nil) {
                        manualShot = nil
                    }
                    ForEach(ShotType.allCases) { type in
                        chip(title: type.title, icon: type.icon, selected: manualShot == type) {
                            manualShot = type
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -20)
            if manualShot == nil && (practiceMode || camera.observation == nil) && !camera.detectedReason.isEmpty {
                Text("Full Auto: \(camera.detectedReason)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func chip(title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        if selected {
            Button(action: action) { Label(title, systemImage: icon).font(.subheadline.weight(.semibold)) }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        } else {
            Button(action: action) { Label(title, systemImage: icon).font(.subheadline.weight(.medium)) }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(.secondary)
        }
    }

    // MARK: Screenshot automation (demo mode only)

    private func applyDemoState() {
        guard CameraManager.isDemo else { return }
        let defaults = UserDefaults.standard
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if let id = defaults.string(forKey: "demoLens"), Lens.all.contains(where: { $0.id == id }) { lensID = id }
            practiceMode = defaults.bool(forKey: "demoPractice")
            if defaults.bool(forKey: "demoLock") {
                lockedEV = camera.ev100
                lockedShot = camera.detectedShot
            }
            if let step = defaults.string(forKey: "demoStep") { selectedControl = CameraControl(rawValue: step) }
            if let id = defaults.string(forKey: "demoManualShot") { manualShot = ShotType(rawValue: id) }
            if defaults.bool(forKey: "demoClaude") {
                ai.advice = .demo
                ai.answeredBy = aiModel.provider
                ai.lastCost = aiModel.provider == .claude ? 0.021 : 0.008
            }
            switch defaults.string(forKey: "demoDetent") {
            case "medium": detent = .medium
            case "large": detent = .large
            default: break
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                revealed = defaults.bool(forKey: "demoRevealed")
                if defaults.bool(forKey: "demoSettings") { modal = .settings }
                if defaults.bool(forKey: "demoManual") { modal = .manual }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    scrollTarget = defaults.string(forKey: "demoScroll")
                }
            }
        }
    }
}

// MARK: - Components

extension View {
    /// Rounded grouped surface used inside the coach sheet.
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.fill.quaternary, in: .rect(cornerRadius: 24, style: .continuous))
    }
}

/// Big camera-style readout of the three settings.
struct ReadoutHeader: View {
    let rec: Recommendation
    let hidden: Bool
    let fromAI: Bool

    var body: some View {
        HStack(spacing: 0) {
            cell(hidden ? "f/?" : Scales.apertureLabel(rec.aperture), "Aperture", "camera.aperture")
            Divider().frame(height: 40)
            cell(hidden ? "?" : Scales.shutterLabel(rec.shutter), "Shutter", "timer")
            Divider().frame(height: 40)
            cell(hidden ? "?" : "\(rec.iso)", "ISO", "sun.max")
        }
        .animation(.snappy, value: rec)
        .animation(.snappy, value: hidden)
        .overlay(alignment: .topTrailing) {
            if fromAI {
                Image(systemName: "sparkles")
                    .font(.caption.bold())
                    .foregroundStyle(Color.accentColor)
                    .offset(x: 2, y: -10)
            }
        }
    }

    private func cell(_ value: String, _ caption: String, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Label(caption, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct RecommendationCard: View {
    let rec: Recommendation
    var aiName: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(rec.priority, systemImage: aiName != nil ? "sparkles" : "scope")
                .font(.headline)
            Text(rec.reasoning)
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(rec.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
        .card()
    }
}

struct StepRow: View {
    let number: Int
    let step: ControlStep
    let selected: Bool
    var onManual: (URL) -> Void = { _ in }
    let onTap: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.bold().monospacedDigit())
                .frame(width: 28, height: 28)
                .background(selected ? Color.orange : Color.secondary.opacity(0.18), in: Circle())
                .foregroundStyle(selected ? Color.white : Color.primary)
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title).font(.subheadline.weight(.semibold))
                Text(step.detail).font(.footnote).foregroundStyle(.secondary)
                if selected, let link = step.link {
                    Button { onManual(link.url) } label: {
                        Label("In the manual", systemImage: "book")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(selected ? Color.orange.opacity(0.10) : Color.clear,
                    in: .rect(cornerRadius: 16, style: .continuous))
        .contentShape(.rect)
        .onTapGesture(perform: onTap)
        .accessibilityAddTraits(.isButton)
    }
}

/// Rule-of-thirds overlay, like a camera viewfinder.
struct ThirdsGrid: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                for i in 1...2 {
                    let x = geo.size.width * CGFloat(i) / 3
                    let y = geo.size.height * CGFloat(i) / 3
                    path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: geo.size.height))
                    path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: geo.size.width, y: y))
                }
            }
            .stroke(.white.opacity(0.22), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}
