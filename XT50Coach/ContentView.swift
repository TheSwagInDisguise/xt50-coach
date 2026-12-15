import SwiftUI

/// Viewfinder on top, the instrument panel underneath. Tapping the readout or a dial (or swiping the panel up)
/// opens the coach sheet with the step-by-step guide for that control.
struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @StateObject private var ai = AIAssistant()
    @AppStorage("actionSubject") private var actionSubjectID = ActionSubject.sport.rawValue
    @AppStorage("lensID") private var lensID = Lens.all[0].id
    @AppStorage("lensConfirmed") private var lensConfirmed = false
    @AppStorage("customLenses") private var customLenses = ""
    @AppStorage("walkthroughSeen") private var walkthroughSeen = false
    @AppStorage("journalOnHold") private var journalOnHold = true
    @State private var journalToast = false
    /// Last zoom position per lens, as "lensID=focal;…".
    @AppStorage("zoomPositions") private var zoomPositions = ""
    // Key name predates Gemini support; it now enables Ask AI for either provider.
    @AppStorage("claudeEnabled") private var aiEnabled = false
    @AppStorage("aiProvider") private var providerID = AIProvider.claude.rawValue
    @AppStorage("claudeModel") private var claudeModelID = AIProvider.claude.defaultModel.id
    @AppStorage("geminiModel") private var geminiModelID = AIProvider.gemini.defaultModel.id
    @State private var manualShot: ShotType?
    @State private var lockedEV: Double?
    @State private var lockedShot: ShotType?
    /// The held reading was spot-metered.
    @State private var lockedSpot = false
    @State private var lockedContrast: Double?
    @State private var flashOn = false
    @State private var practiceMode = false
    @State private var revealed = false
    @State private var selectedControl: CameraControl?
    @State private var showCoach = false
    @State private var showCalibration = false
    @State private var modal: Modal?
    @State private var coachModal: Modal?
    @State private var detent: PresentationDetent = .large
    @State private var scrollTarget: String?
    @Environment(\.scenePhase) private var phase

    private var lens: Lens { CustomLens.allLenses(customLenses).first { $0.id == lensID } ?? Lens.all[0] }
    /// The lens at its current zoom position: drives the hand-holding limit, star trails and widest aperture.
    private var zoomedLens: Lens { lens.at(focal.wrappedValue) }
    private var focal: Binding<Double> {
        Binding(
            get: { ZoomMemory.focal(for: lens, in: zoomPositions) },
            set: { zoomPositions = ZoomMemory.storing($0, for: lens, in: zoomPositions) })
    }
    private var ev: Double? { lockedEV ?? camera.ev100 }
    private var actionSubject: ActionSubject { ActionSubject(rawValue: actionSubjectID) ?? .sport }
    private var autoShot: ShotType { lockedShot ?? camera.detectedShot ?? .everyday }
    private var shot: ShotType { manualShot ?? autoShot }
    private var isLocked: Bool { lockedEV != nil }
    private var spotMetered: Bool { isLocked ? lockedSpot : camera.spot != nil }
    private var highContrast: Bool { Bracketing.isHighContrast(isLocked ? lockedContrast : camera.contrast) }
    private var aiModel: AIModel {
        let provider = AIProvider(rawValue: providerID) ?? .claude
        return AIModel.find(provider == .claude ? claudeModelID : geminiModelID, provider: provider)
    }

    private enum Modal: Identifiable {
        case settings, manual, lens, lensEditor, review, walkthrough, journal, drill, lightDrill, challenges, web(URL)
        var id: String {
            switch self {
            case .settings: return "settings"
            case .lensEditor: return "lensEditor"
            case .review: return "review"
            case .walkthrough: return "walkthrough"
            case .journal: return "journal"
            case .drill: return "drill"
            case .lightDrill: return "lightDrill"
            case .challenges: return "challenges"
            case .lens: return "lens"
            case .manual: return "manual"
            case let .web(url): return url.absoluteString
            }
        }
    }

    /// Everything the screen shows for one light reading.
    private struct Plan {
        let baseline: Recommendation
        let rec: Recommendation
        let aiActive: Bool
        let steps: [ControlStep]
    }

    private func plan(ev: Double) -> Plan {
        var baseline = flashOn ? ExposureEngine.recommendFlash(ev: ev, shot: shot, lens: zoomedLens)
                               : ExposureEngine.recommend(ev: ev, shot: shot, lens: zoomedLens, subject: actionSubject)
        // A spot reading only matches the X-T50's meter if the camera spot-meters too.
        if spotMetered && !flashOn && !baseline.ignoresMeter && baseline.metering == nil {
            baseline.metering = "Spot"
        }
        let aiActive = !practiceMode && !flashOn && ai.useAdvice && ai.advice != nil
        let rec = aiActive ? ai.advice!.recommendation(lens: lens) : baseline
        let stepShot = aiActive ? (ai.advice!.shot ?? shot) : shot
        var steps = Guidance.steps(for: rec, shot: stepShot, lens: lens)
        if highContrast, let bracket = Bracketing.step(for: rec) {
            steps.insert(bracket, at: max(steps.count - 1, 0))
        }
        return Plan(baseline: baseline, rec: rec, aiActive: aiActive, steps: steps)
    }

    var body: some View {
        let current = ev.map { plan(ev: $0) }
        VStack(spacing: 0) {
            viewfinder
                .overlay(alignment: .top) {
                    statusBar.padding(.horizontal, 16).padding(.top, 58).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
                .overlay(alignment: .bottom) {
                    if journalToast {
                        Button { modal = .journal } label: {
                            Text("SAVED TO JOURNAL ›")
                                .font(Theme.mono(11, .bold))
                                .foregroundStyle(Theme.onSignal)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Theme.signal)
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityLabel("Saved to the shot journal. Open the journal")
                    }
                }
                .overlay {
                    if camera.permissionDenied {
                        Label("Camera access is off. Turn it on in Settings → X-T50 Coach → Camera.",
                              systemImage: "camera.badge.ellipsis")
                            .font(.callout)
                            .padding()
                            .glassEffect(.regular, in: .rect(cornerRadius: 20))
                            .padding(.horizontal, 24)
                    }
                }
                .clipped()
            panel(current)
        }
        .ignoresSafeArea(edges: .top)
        .background(Theme.ground.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showCoach) {
            coachSheet(current)
                .presentationDetents([.medium, .large], selection: $detent)
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.ground)
                .sheet(item: $coachModal) { modal in
                    if case let .web(url) = modal { SafariView(url: url).ignoresSafeArea() }
                }
        }
        .sheet(item: $modal) { modal in
            switch modal {
            case .settings:
                SettingsView(lensID: $lensID, aiEnabled: $aiEnabled, providerID: $providerID,
                             onCalibrate: { openCalibrationFromSettings() },
                             onWalkthrough: {
                                 self.modal = nil
                                 DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.modal = .walkthrough }
                             })
                .tint(Color.accentColor)
            case .manual:
                NavigationStack { ManualView(showsDoneButton: true) }
            case .lens:
                LensPicker(lensID: $lensID) { lensConfirmed = true }
                    .interactiveDismissDisabled()
            case .lensEditor:
                // Screenshots only: the editor as reached from Settings → Your lenses.
                CustomLensEditor(lens: CustomLens(name: "", shortest: 18, longest: 135, widest: 3.5,
                                                  widestTele: 5.6, hasRing: false), isNew: true) { _ in }
            case .review:
                // Screenshots only: Settings → Review a shot with a built-in example.
                NavigationStack { ShotReviewView(demo: .demo()) }
            case .walkthrough:
                WalkthroughView {
                    walkthroughSeen = true
                    self.modal = nil
                    // The walkthrough ends with the lens question.
                    if !CameraManager.isDemo {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.modal = .lens }
                    }
                }
                .interactiveDismissDisabled()
            case .journal:
                NavigationStack {
                    JournalView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("Done") { self.modal = nil } }
                        }
                }
                .tint(Color.accentColor)
            case .drill:
                PracticeDrillView(lens: zoomedLens)
                    .tint(Color.accentColor)
            case .lightDrill:
                LightDrillView()
                    .tint(Color.accentColor)
            case .challenges:
                NavigationStack {
                    ChallengesView(lens: lens)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("Done") { self.modal = nil } }
                        }
                }
                .tint(Color.accentColor)
            case let .web(url):
                SafariView(url: url).ignoresSafeArea()
            }
        }
        .fullScreenCover(isPresented: $showCalibration) {
            CalibrationModeView(camera: camera)
        }
        .sensoryFeedback(.impact, trigger: isLocked)
        .sensoryFeedback(.selection, trigger: flashOn)
        .onAppear {
            camera.start()
            applyDemoState()
            // First run: the walkthrough, which ends with the lens question.
            if !lensConfirmed && !CameraManager.isDemo { modal = walkthroughSeen ? .lens : .walkthrough }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { camera.start(); ChallengeReminders.refresh() } else if newPhase == .background { camera.stop() }
        }
        .onChange(of: shot) { _, _ in
            revealed = false
            selectedControl = nil
        }
        .onChange(of: flashOn) { _, _ in revealed = false }
    }

    // MARK: Viewfinder

    private var viewfinder: some View {
        GeometryReader { geo in
            ZStack {
                if CameraManager.isDemo {
                    DemoSceneView(shot: shot)
                } else {
                    CameraPreview(session: camera.session, isActive: !showCalibration) { camera.previewLayer = $0 }
                }
                ThirdsGrid()
            }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                meter(at: location, in: geo.size)
            }
            .overlay {
                if let spot = camera.spot, !isLocked {
                    SpotMarker { camera.clearSpot() }
                        .position(x: spot.x * geo.size.width, y: spot.y * geo.size.height)
                        .transition(.scale(scale: 1.4).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: camera.spot)
        }
        .background(.black)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Viewfinder")
        .accessibilityHint("Tap a spot to meter the light there")
    }

    /// Tap to meter: the iPhone exposes for that spot. A new tap also releases a held reading.
    private func meter(at location: CGPoint, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        // Keep the marker clear of the status bar at the top.
        let y = max(location.y, 130)
        if isLocked { toggleLock() }
        camera.meter(atNormalized: CGPoint(x: location.x / size.width, y: y / size.height),
                     layerPoint: CGPoint(x: location.x, y: y))
    }

    /// What Full Auto sees, over the top of the viewfinder.
    private var statusBar: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(isLocked ? Theme.signal : (manualShot == nil ? Color.green : Theme.ink))
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(statusText)
                    .font(Theme.mono(11, .bold))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text((highContrast && !flashOn ? "HIGH CONTRAST · BRACKET · " : "")
                     + (isLocked ? (lockedSpot ? "SPOT READING HELD" : "READING HELD")
                        : (camera.spot != nil ? "SPOT · " : "") + camera.phoneReading))
                    .font(Theme.mono(10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .glassEffect(.regular, in: .rect(cornerRadius: 12))
    }

    private var statusText: String {
        if manualShot != nil { return "Manual · \(shot.title)" }
        let sees = camera.observation?.labels.first.map { " · sees \($0.name)" } ?? ""
        return "Full Auto · \(autoShot.title)\(sees)"
    }

    // MARK: Panel

    private func panel(_ current: Plan?) -> some View {
        VStack(spacing: 14) {
            Capsule().fill(Theme.hairline).frame(width: 36, height: 4)
            MeterPanel(rec: current?.rec, hidden: practiceMode && !revealed, ev: ev, lens: lens, lensID: $lensID,
                       focal: focal,
                       modeTitle: flashOn ? "⚡ \(current?.rec.flash?.role.rawValue ?? "Flash")" : shot.title,
                       fromAI: current?.aiActive == true) { control in
                openCoach(control)
            }
            buttonBar
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 4)
        // The panel is a fixed instrument layout; the coach sheet and Settings take the largest sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background(Theme.ground)
        .overlay(alignment: .top) { Rectangle().fill(Theme.rule).frame(height: 1) }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).onEnded { value in
            if value.translation.height < -40 { openCoach(nil) }
        })
    }

    private var buttonBar: some View {
        HStack(alignment: .top, spacing: 0) {
            Menu {
                Picker("Shot type", selection: $manualShot) {
                    Label("Full Auto (\(autoShot.title))", systemImage: "eye").tag(ShotType?.none)
                    ForEach(ShotType.allCases) { type in
                        Label(type.title, systemImage: type.icon).tag(ShotType?.some(type))
                    }
                }
            } label: {
                PanelButton(icon: manualShot == nil ? "eye" : shot.icon, caption: manualShot == nil ? "AUTO" : "MODE")
            }
            .accessibilityLabel("Shot type: \(manualShot == nil ? "Full Auto" : shot.title)")
            Spacer(minLength: 0)
            Button { flashOn.toggle() } label: {
                PanelButton(icon: flashOn ? "bolt.fill" : "bolt.slash", caption: "FLASH", active: flashOn)
            }
            .accessibilityLabel(flashOn ? "Built-in flash on" : "Built-in flash off")
            Spacer(minLength: 0)
            Button(action: toggleLock) { HoldButton(locked: isLocked) }
                .disabled(camera.ev100 == nil && !isLocked)
                .accessibilityLabel(isLocked ? "Release the held reading" : "Hold this light reading")
            Spacer(minLength: 0)
            Button { openCoach(nil) } label: { PanelButton(icon: "list.number", caption: "STEPS") }
            Spacer(minLength: 0)
            Button { modal = .manual } label: { PanelButton(icon: "book", caption: "MANUAL") }
            Spacer(minLength: 0)
            Button { modal = .settings } label: { PanelButton(icon: "gearshape", caption: "SET UP") }
        }
        .buttonStyle(.plain)
    }

    private func openCoach(_ control: CameraControl?) {
        if let control, let ev, plan(ev: ev).steps.contains(where: { $0.control == control }) {
            selectedControl = control
        } else if control != nil {
            selectedControl = nil
        }
        scrollTarget = nil
        showCoach = true
    }

    private func toggleLock() {
        if isLocked {
            lockedEV = nil
            lockedShot = nil
            lockedSpot = false
            lockedContrast = nil
        } else {
            lockedEV = camera.ev100
            lockedShot = camera.detectedShot
            lockedContrast = camera.contrast
            // Hold keeps the spot reading and puts the meter back on the whole frame.
            lockedSpot = camera.spot != nil
            camera.clearSpot()
            saveToJournal()
        }
    }

    /// Hold also saves the suggestion and a phone snapshot to the shot journal (Settings can turn this off).
    private func saveToJournal() {
        guard journalOnHold, !practiceMode, let ev = lockedEV else { return }
        let rec = plan(ev: ev).rec
        let entry = JournalEntry(date: Date(), ev: ev, shot: shot.rawValue,
                                 lens: lens.isZoom ? "\(lens.name) at \(Int(focal.wrappedValue))mm" : lens.name,
                                 aperture: rec.aperture, shutter: rec.shutter, iso: rec.iso,
                                 flash: rec.flash?.role.rawValue, spot: lockedSpot)
        camera.captureJPEG { data in
            JournalStore.shared.add(entry, snapshot: data)
        }
        withAnimation(.snappy) { journalToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { withAnimation(.snappy) { journalToast = false } }
    }

    // MARK: Coach sheet

    private func coachSheet(_ current: Plan?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let current, let ev {
                        coachContent(current, ev: ev)
                    } else {
                        ProgressView("Metering…").font(Theme.mono(13)).frame(maxWidth: .infinity).padding(.top, 40)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .onChange(of: scrollTarget) { _, target in
                guard var target else { return }
                // Screenshots: "bracket" scrolls to the bracketing step, whose title depends on the settings.
                if target == "bracket", let ev, let id = plan(ev: ev).steps.first(where: { $0.title.hasPrefix("Bracket") })?.id {
                    target = id
                }
                if target == "dof" { target = "dof-\(shot.rawValue)" }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
        .tint(Color.accentColor)
    }

    @ViewBuilder
    private func coachContent(_ p: Plan, ev: Double) -> some View {
        let aiName = ai.answeredBy?.title ?? aiModel.provider.title
        let current = selectedControl ?? p.steps.first?.control

        ReadoutHeader(rec: p.rec, hidden: practiceMode && !revealed, fromAI: p.aiActive)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)

        if shot == .action && !flashOn && !p.aiActive {
            ActionSubjectPicker(subjectID: $actionSubjectID).id("subject")
        }

        if practiceMode {
            QuizView(answer: p.baseline, lens: zoomedLens, revealed: $revealed).id("results")
        }

        if !practiceMode || revealed {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Set it on your X-T50")
                    Spacer()
                    if p.aiActive {
                        Text("◆ \(aiName)").foregroundStyle(Theme.signalText)
                    } else if flashOn {
                        Text("⚡ Flash").foregroundStyle(Theme.signalText)
                    }
                }
                .specHeading()
                Text(lens.isZoom ? "\(lens.name) · at \(Int(focal.wrappedValue))mm" : lens.name)
                    .font(Theme.mono(11)).foregroundStyle(Theme.inkMuted)
                CameraDiagram(highlight: current)
                VStack(spacing: 0) {
                    ForEach(Array(p.steps.enumerated()), id: \.element.id) { index, step in
                        StepRow(number: index + 1, step: step, selected: current == step.control,
                                onManual: { coachModal = .web($0) }) {
                            withAnimation(.snappy) { selectedControl = step.control }
                        }
                    }
                }
            }
            .card()
            .id("steps")

            if !practiceMode {
                RecommendationCard(rec: p.rec, aiName: p.aiActive ? aiName : nil).id("why")
            }

            if shot != .astro {
                DepthOfFieldCard(focal: zoomedLens.focal, aperture: p.rec.aperture, shot: shot)
                    .id("dof-\(shot.rawValue)")
            }

            if shot != .astro && p.rec.flash == nil && !p.rec.ignoresMeter {
                EquivalentExposuresCard(rec: p.rec, lens: zoomedLens, shot: shot).id("equivalents")
            }

            if shot == .landscape && p.rec.flash == nil {
                NDFilterCard(shutter: p.rec.shutter, aperture: p.rec.aperture, iso: p.rec.iso).id("nd")
            }
        }

        if let flash = p.rec.flash, !practiceMode || revealed {
            FlashCard(plan: flash)
        }

        if manualShot == nil && !practiceMode, let observation = camera.observation {
            AutoMonitorCard(observation: observation, current: autoShot, locked: isLocked)
                .id("auto")
        }

        if !practiceMode && !flashOn {
            AIPanel(assistant: ai, enabled: aiEnabled, model: aiModel, lens: lens,
                    onAsk: { note in
                        ai.ask(camera: camera, ev: ev, shot: shot, baseline: p.baseline, lens: lens,
                               note: note, model: aiModel)
                    },
                    openSettings: {
                        showCoach = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { modal = .settings }
                    })
                .id("claude")
        }

        if !practiceMode {
            ChallengeCard {
                showCoach = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { modal = .challenges }
            }
            .id("challenge")
        }

        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $practiceMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Practice mode").font(Theme.mono(14, .bold)).textCase(.uppercase)
                    Text("Guess the settings before you see them").font(.footnote).foregroundStyle(Theme.inkMuted)
                }
            }
            .tint(Theme.signal)
            Button {
                showCoach = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { modal = .drill }
            } label: {
                Text("Practice scenes without the camera →")
            }
            .buttonStyle(OutlineButtonStyle())
            Button {
                showCoach = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { modal = .lightDrill }
            } label: {
                Text("Read the light without a meter →")
            }
            .buttonStyle(OutlineButtonStyle())
        }
        .card()
        .onChange(of: practiceMode) { _, _ in revealed = false }
    }

    // MARK: Screenshot automation (demo mode only)

    /// Settings → Match your X-T50 → Open calibration mode: close Settings, then cover the screen.
    private func openCalibrationFromSettings() {
        modal = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showCalibration = true }
    }

    private func applyDemoState() {
        guard CameraManager.isDemo else { return }
        let defaults = UserDefaults.standard
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // Each screenshot starts from the kit lens at its wide end, whatever the previous launch saved.
            lensID = Lens.all[0].id
            zoomPositions = ""
            customLenses = ""
            actionSubjectID = defaults.string(forKey: "demoSubject") ?? ActionSubject.sport.rawValue
            ChallengeDemo.apply(defaults)
            if defaults.bool(forKey: "demoCustomLens") {
                let demo = CustomLens(id: "custom-demo", name: "Viltrox 75mm f/1.2", shortest: 75, longest: 75,
                                      widest: 1.2, widestTele: 1.2, hasRing: true)
                customLenses = CustomLens.encode([demo])
                lensID = demo.id
            }
            if let id = defaults.string(forKey: "demoLens"), Lens.all.contains(where: { $0.id == id }) { lensID = id }
            if let zoom = defaults.string(forKey: "demoZoom"), let f = Double(zoom) { focal.wrappedValue = f }
            practiceMode = defaults.bool(forKey: "demoPractice")
            flashOn = defaults.bool(forKey: "demoFlash")
            if let spot = defaults.string(forKey: "demoSpot") {
                let xy = spot.split(separator: ",").compactMap { Double($0) }
                if xy.count == 2 { camera.meter(atNormalized: CGPoint(x: xy[0], y: xy[1]), layerPoint: nil) }
            }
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
            case "medium": detent = .medium; showCoach = true
            case "large": detent = .large; showCoach = true
            default: break
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                revealed = defaults.bool(forKey: "demoRevealed")
                if defaults.bool(forKey: "demoSettings") { modal = .settings }
                if defaults.bool(forKey: "demoManual") { modal = .manual }
                if defaults.bool(forKey: "demoLensEditor") { modal = .lensEditor }
                if defaults.bool(forKey: "demoReview") { modal = .review }
                if defaults.bool(forKey: "demoWalkthrough") { modal = .walkthrough }
                if defaults.bool(forKey: "demoDrill") { modal = .drill }
                if defaults.bool(forKey: "demoLightDrill") { modal = .lightDrill }
                if defaults.integer(forKey: "demoChallenges") > 0 || defaults.integer(forKey: "demoJapanDay") > 0,
                   defaults.string(forKey: "demoScroll") == nil { modal = .challenges }
                if defaults.bool(forKey: "demoJournal") {
                    JournalStore.shared.loadDemo()
                    modal = .journal
                }
                if defaults.bool(forKey: "demoCalibration") { showCalibration = true }
                // Screenshots: the same path as Settings → Match your X-T50 → Open calibration mode.
                if defaults.bool(forKey: "demoCalibrationViaSettings") {
                    modal = .settings
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { openCalibrationFromSettings() }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    scrollTarget = defaults.string(forKey: "demoScroll")
                }
            }
        }
    }
}

/// First-run question: which lens is on the camera. It decides aperture ring vs front command dial.
struct LensPicker: View {
    @Binding var lensID: String
    @AppStorage("customLenses") private var customLenses = ""
    let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                SpecSection {
                    ForEach(CustomLens.allLenses(customLenses)) { lens in
                        Button {
                            lensID = lens.id
                            onDone()
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(lens.name).font(Theme.mono(13, .bold)).foregroundStyle(Theme.ink)
                                    Text(lens.hasRing ? "Aperture ring on the lens" : "No aperture ring: front command dial")
                                        .font(.footnote).foregroundStyle(Theme.inkMuted)
                                }
                                Spacer()
                                if lens.id == lensID {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.signalText)
                                }
                            }
                        }
                    }
                } footer: {
                    Text("The model name is printed on the lens barrel. XF lenses with an R in the name have an aperture ring; XC lenses don't. Not listed? Add your own in Settings → Your lenses. You can change this later from the lens button above the aperture scale.")
                }
            }
            .specForm()
            .navigationTitle("Which lens is on your X-T50?")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// What the built-in flash is doing in this plan.
struct FlashCard: View {
    let plan: FlashPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("⚡").font(Theme.mono(13, .bold))
                Text("Built-in flash · \(plan.role.rawValue)").font(Theme.mono(13, .bold)).textCase(.uppercase)
            }
            HStack(spacing: 0) {
                column("Mode", "TTL · \(plan.mode)")
                column("Comp.", plan.compensation == 0 ? "±0" : String(format: "%+.0f", plan.compensation).replacingOccurrences(of: "-", with: "−"))
                column("Reach", plan.reach < 1 ? String(format: "%.1f m", plan.reach) : String(format: "≈%.0f m", plan.reach.rounded()))
            }
            Text("Guide number about 3.9 (ISO 100). It syncs at 1/180 s or slower and doesn't fire with the electronic shutter.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
        .card()
    }

    private func column(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
            Text(value).font(Theme.mono(14, .bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Components

/// Spec-sheet readout of the three settings: heavy rule above, hairline below, ruled columns.
struct ReadoutHeader: View {
    let rec: Recommendation
    let hidden: Bool
    let fromAI: Bool

    var body: some View {
        HStack(spacing: 0) {
            cell(hidden ? "f/?" : Scales.apertureLabel(rec.aperture), "Aperture")
            Rectangle().fill(Theme.rule).frame(width: 1)
            cell(hidden ? "?" : Scales.shutterLabel(rec.shutter), "Shutter")
            Rectangle().fill(Theme.rule).frame(width: 1)
            cell(hidden ? "?" : "\(rec.iso)", "ISO")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 2) }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.rule).frame(height: 1) }
        .overlay(alignment: .topTrailing) {
            if fromAI {
                Text("AI").font(Theme.mono(9, .bold)).foregroundStyle(Theme.onSignal)
                    .padding(.horizontal, 4).padding(.vertical, 1).background(Theme.signal)
            }
        }
        .animation(.snappy, value: rec)
        .animation(.snappy, value: hidden)
    }

    private func cell(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Theme.mono(30, .medium, relativeTo: .largeTitle))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(Theme.label)
                .textCase(.uppercase)
                .foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity)
    }
}

struct RecommendationCard: View {
    let rec: Recommendation
    var aiName: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(aiName != nil ? "AI" : "WHY")
                    .font(Theme.mono(10, .bold))
                    .foregroundStyle(Theme.onSignal)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Theme.signal)
                Text(rec.priority)
                    .font(.headline)
            }
            Text(rec.reasoning)
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
            ForEach(rec.warnings, id: \.self) { warning in
                HStack(alignment: .top, spacing: 8) {
                    Text("!").font(Theme.mono(12, .bold)).foregroundStyle(Theme.onSignal)
                        .frame(width: 18, height: 18).background(Theme.signal)
                    Text(warning).font(.callout)
                }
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
            Text(String(format: "%02d", number))
                .font(Theme.mono(12, .bold))
                .frame(width: 30, height: 24)
                .foregroundStyle(selected ? Theme.onSignal : Theme.ink)
                .background(selected ? Theme.signal : .clear)
                .overlay(Rectangle().strokeBorder(selected ? Theme.signal : Theme.rule, lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title).font(Theme.mono(13, .bold))
                Text(step.detail).font(.footnote).foregroundStyle(Theme.inkMuted)
                if selected, let link = step.link {
                    Button { onManual(link.url) } label: {
                        Text("→ In the manual")
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(selected ? Theme.signal.opacity(0.08) : .clear)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        .contentShape(.rect)
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(number): \(step.title)")
        .accessibilityValue(step.detail)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint("Highlights this control on the drawing")
        .accessibilityAction { onTap() }
        .accessibilityActions {
            if let link = step.link {
                Button("Open in the manual") { onManual(link.url) }
            }
        }
    }
}

/// Square marker where the user tapped to meter. Tapping it goes back to whole-frame metering.
struct SpotMarker: View {
    let onReset: () -> Void

    var body: some View {
        Button(action: onReset) {
            ZStack {
                Rectangle().strokeBorder(Theme.signal, lineWidth: 2).frame(width: 76, height: 76)
                Rectangle().fill(Theme.signal).frame(width: 2, height: 10)
                Rectangle().fill(Theme.signal).frame(width: 10, height: 2)
            }
            .overlay(alignment: .bottom) {
                Text("SPOT · TAP TO RESET")
                    .font(Theme.mono(9, .bold))
                    .foregroundStyle(Theme.onSignal)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Theme.signal)
                    .fixedSize()
                    .offset(y: 20)
            }
            .frame(width: 96, height: 96)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Spot meter point")
        .accessibilityHint("Goes back to metering the whole frame")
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
