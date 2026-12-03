import SwiftUI

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @StateObject private var claude = ClaudeAssistant()
    @AppStorage("claudeEnabled") private var claudeEnabled = false
    @AppStorage("claudeModel") private var claudeModelID = ClaudeModel.opus.rawValue
    @AppStorage("lensID") private var lensID = Lens.all[0].id
    @State private var manualShot: ShotType?
    @State private var lockedEV: Double?
    @State private var lockedShot: ShotType?
    @State private var practiceMode = false
    @State private var revealed = false
    @State private var selectedControl: CameraControl?
    @State private var showSettings = false
    @Environment(\.scenePhase) private var phase

    private var lens: Lens { Lens.all.first { $0.id == lensID } ?? Lens.all[0] }
    private var ev: Double? { lockedEV ?? camera.ev100 }
    private var autoShot: ShotType { lockedShot ?? camera.detectedShot ?? .everyday }
    private var shot: ShotType { manualShot ?? autoShot }
    private var isLocked: Bool { lockedEV != nil }
    private var claudeModel: ClaudeModel { ClaudeModel(rawValue: claudeModelID) ?? .opus }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        preview
                        shotPicker
                        if let ev {
                            results(ev: ev)
                        } else if !camera.permissionDenied {
                            ProgressView("Metering…").frame(maxWidth: .infinity)
                        }
                    }
                    .padding()
                }
                .onAppear { applyDemoState(proxy: proxy) }
            }
            .navigationTitle("X-T50 Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(lensID: $lensID, claudeEnabled: $claudeEnabled, claudeModelID: $claudeModelID)
            }
        }
        .tint(Color.accentColor)
        .sensoryFeedback(.impact, trigger: isLocked)
        .onAppear { camera.start() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { camera.start() } else if newPhase == .background { camera.stop() }
        }
        .onChange(of: shot) { _, _ in
            revealed = false
            selectedControl = nil
        }
    }

    // MARK: Sections

    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottom) {
                Group {
                    if CameraManager.isDemo {
                        DemoSceneView(shot: shot)
                    } else {
                        CameraPreview(session: camera.session)
                    }
                }
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ev.map { String(format: "EV %.1f", $0) } ?? "EV –")
                            .font(.title2.bold().monospacedDigit())
                        Text(isLocked ? "Reading locked" : camera.phoneReading)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        if isLocked {
                            lockedEV = nil
                            lockedShot = nil
                        } else {
                            lockedEV = camera.ev100
                            lockedShot = camera.detectedShot
                        }
                    } label: {
                        Label(isLocked ? "Unlock" : "Lock", systemImage: isLocked ? "lock.fill" : "lock.open")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isLocked ? .orange : .accentColor)
                    .disabled(camera.ev100 == nil)
                }
                .padding(10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(8)
            }
            if camera.permissionDenied {
                Text("Camera access is off. Turn it on in Settings → X-T50 Coach → Camera.")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            Text("Point your phone at the scene from where you'll shoot. Lock the reading, then walk through the steps on your camera.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var shotPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("What are you shooting?").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(title: "Auto · \(autoShot.title)", icon: "sparkles", selected: manualShot == nil) {
                        manualShot = nil
                    }
                    ForEach(ShotType.allCases) { type in
                        chip(title: type.title, icon: type.icon, selected: manualShot == type) {
                            manualShot = type
                        }
                    }
                }
            }
            if manualShot == nil && !camera.detectedReason.isEmpty {
                Text("Auto: \(camera.detectedReason)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func chip(title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(selected ? Color.accentColor : Color(uiColor: .secondarySystemBackground),
                            in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func results(ev: Double) -> some View {
        let baseline = ExposureEngine.recommend(ev: ev, shot: shot, lens: lens)
        let claudeActive = !practiceMode && claude.useAdvice && claude.advice != nil
        let rec = claudeActive ? claude.advice!.recommendation(lens: lens) : baseline
        let stepShot = claudeActive ? (claude.advice!.shot ?? shot) : shot
        let steps = Guidance.steps(for: rec, shot: stepShot, lens: lens)

        Toggle(isOn: $practiceMode) {
            Label("Guess first (practice mode)", systemImage: "graduationcap")
        }
        .onChange(of: practiceMode) { _, _ in revealed = false }

        Group {
            if practiceMode {
                QuizView(answer: baseline, lens: lens, revealed: $revealed)
            } else {
                RecommendationCard(rec: baseline)
            }
        }
        .id("results")

        if !practiceMode {
            ClaudePanel(assistant: claude, enabled: claudeEnabled, model: claudeModel, lens: lens,
                        onAsk: { note in
                            claude.ask(camera: camera, ev: ev, shot: shot, baseline: baseline, lens: lens,
                                       note: note, model: claudeModel)
                        },
                        openSettings: { showSettings = true })
                .id("claude")
        }

        if !practiceMode || revealed {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Set it on your X-T50").font(.headline)
                    if claudeActive {
                        Spacer()
                        Label("Claude", systemImage: "sparkles").font(.caption.bold()).foregroundStyle(Color.accentColor)
                    }
                }
                Text("Lens: \(lens.name)").font(.caption).foregroundStyle(.secondary)
                CameraDiagram(highlight: selectedControl ?? steps.first?.control)
                    .padding(.vertical, 4)
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    StepRow(number: index + 1, step: step,
                            selected: (selectedControl ?? steps.first?.control) == step.control) {
                        withAnimation { selectedControl = step.control }
                    }
                }
            }
            .padding()
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            .id("steps")
        }
    }

    /// Lets CI drive the UI for screenshots via launch arguments (demo mode only).
    private func applyDemoState(proxy: ScrollViewProxy) {
        guard CameraManager.isDemo else { return }
        let defaults = UserDefaults.standard
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if let id = defaults.string(forKey: "demoLens"), Lens.all.contains(where: { $0.id == id }) { lensID = id }
            practiceMode = defaults.bool(forKey: "demoPractice")
            if defaults.bool(forKey: "demoLock") {
                lockedEV = camera.ev100
                lockedShot = camera.detectedShot
            }
            if let step = defaults.string(forKey: "demoStep") { selectedControl = CameraControl(rawValue: step) }
            if defaults.bool(forKey: "demoClaude") {
                claude.advice = .demo
                claude.lastCost = 0.021
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                revealed = defaults.bool(forKey: "demoRevealed")
                showSettings = defaults.bool(forKey: "demoSettings")
                if let target = defaults.string(forKey: "demoScroll") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        proxy.scrollTo(target, anchor: .top)
                    }
                }
            }
        }
    }
}

struct RecommendationCard: View {
    let rec: Recommendation

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                value(Scales.apertureLabel(rec.aperture), "Aperture")
                value(Scales.shutterLabel(rec.shutter), "Shutter")
                value("\(rec.iso)", "ISO")
            }
            Text(rec.priority).font(.subheadline.bold())
            Text(rec.reasoning).font(.callout)
            ForEach(rec.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func value(_ text: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            Text(text).font(.title.bold().monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1)
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct StepRow: View {
    let number: Int
    let step: ControlStep
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 10) {
                Text("\(number)")
                    .font(.caption.bold())
                    .frame(width: 22, height: 22)
                    .background(selected ? Color.orange : Color(uiColor: .systemGray4), in: Circle())
                    .foregroundStyle(selected ? Color.white : Color.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.title).font(.subheadline.bold())
                    Text(step.detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
