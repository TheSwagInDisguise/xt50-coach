import SwiftUI

/// Practice mode: guess the settings, then compare with the suggestion.
struct QuizView: View {
    let answer: Recommendation
    let lens: Lens
    @Binding var revealed: Bool
    /// Called with the guess (aperture, shutter, ISO) when the user checks it.
    var onCheck: ((Double, Double, Int) -> Void)? = nil
    /// Hides "Try again" (the scenario drill moves on instead).
    var allowsRetry = true

    @State private var guessN: Double = 5.6
    @State private var guessT: Double = 1.0 / 125
    @State private var guessISO: Int = 400

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What would you set?").font(Theme.mono(13, .bold)).textCase(.uppercase)
            HStack(alignment: .top) {
                guessColumn("Aperture") {
                    guessMenu(Scales.apertureLabel(guessN)) {
                        Picker("Aperture", selection: $guessN) {
                            ForEach(lens.settableApertures, id: \.self) {
                                Text(Scales.apertureLabel($0)).tag($0)
                            }
                        }
                    }
                }
                guessColumn("Shutter") {
                    guessMenu(Scales.shutterLabel(guessT)) {
                        Picker("Shutter", selection: $guessT) {
                            ForEach(Scales.shutters, id: \.self) { Text(Scales.shutterLabel($0)).tag($0) }
                        }
                    }
                }
                guessColumn("ISO") {
                    guessMenu("\(guessISO)") {
                        Picker("ISO", selection: $guessISO) {
                            ForEach(Scales.isos, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                }
            }
            .disabled(revealed)

            if !revealed {
                Button {
                    onCheck?(guessN, guessT, guessISO)
                    withAnimation(.snappy) { revealed = true }
                } label: {
                    Text("Check my guess")
                }
                .buttonStyle(SignalButtonStyle())
            } else {
                Text(answer.reasoning).font(.callout).foregroundStyle(Theme.inkMuted)
                feedback
                if allowsRetry {
                    Button("Try again") { withAnimation { revealed = false } }
                        .buttonStyle(OutlineButtonStyle())
                }
            }
        }
        .card()
        .onAppear {
            if guessN < lens.widest { guessN = lens.widest }
        }
    }

    /// A guess as the panel shows a setting: the value in mono, with a small chevron to change it.
    private func guessMenu<P: View>(_ value: String, @ViewBuilder picker: () -> P) -> some View {
        Menu {
            picker()
        } label: {
            HStack(spacing: 3) {
                Text(value).font(Theme.mono(20, .bold)).monospacedDigit()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(revealed ? Theme.inkMuted : Theme.signalText)
        }
    }

    private func guessColumn<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 2) {
            content()
            Text(title).font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity)
    }

    private var feedback: some View {
        let total = ExposureEngine.stops((guessN, guessT, Double(guessISO)),
                                         vs: (answer.aperture, answer.shutter, Double(answer.iso)))
        let apertureStops = 2 * log2(answer.aperture / guessN)   // + = guess lets in more light
        let shutterStops = log2(guessT / answer.shutter)
        let isoStops = log2(Double(guessISO) / Double(answer.iso))

        return VStack(alignment: .leading, spacing: 6) {
            if abs(total) < 0.4 {
                Label("Your exposure is spot on!", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green).font(.subheadline.bold())
            } else {
                Label(String(format: "Your photo would be %.1f stops too %@.", abs(total), total > 0 ? "bright" : "dark"),
                      systemImage: total > 0 ? "sun.max.fill" : "moon.fill")
                    .foregroundStyle(Theme.signalText).font(.subheadline.bold())
            }
            line("Aperture", apertureStops,
                 more: "wider — more light, blurrier background",
                 less: "narrower — less light, more in focus")
            line("Shutter", shutterStops,
                 more: "slower — more light, more risk of blur",
                 less: "faster — less light, freezes motion")
            line("ISO", isoStops,
                 more: "higher — brighter, more grain",
                 less: "lower — darker, cleaner")
            if abs(total) < 0.4 && (abs(apertureStops) > 0.4 || abs(shutterStops) > 0.4) {
                Text("Same brightness, different trade-off. That's a creative choice, not a mistake — but check it suits what you're shooting.")
                    .font(.footnote).foregroundStyle(Theme.inkMuted)
            }
        }
    }

    @ViewBuilder
    private func line(_ name: String, _ stops: Double, more: String, less: String) -> some View {
        if abs(stops) < 0.2 {
            Text("• \(name): matches").font(.footnote)
        } else {
            Text("• \(name): \(String(format: "%.1f", abs(stops))) stops \(stops > 0 ? more : less)").font(.footnote)
        }
    }
}

struct SettingsView: View {
    @Binding var lensID: String
    @Binding var aiEnabled: Bool
    @Binding var providerID: String
    /// Opens calibration mode, which needs the live camera on the main screen.
    var onCalibrate: (() -> Void)? = nil
    /// Closes Settings and shows the first-run walkthrough again.
    var onWalkthrough: (() -> Void)? = nil
    @AppStorage("claudeModel") private var claudeModelID = AIProvider.claude.defaultModel.id
    @AppStorage("geminiModel") private var geminiModelID = AIProvider.gemini.defaultModel.id
    @AppStorage("claudeSpendUSD") private var claudeSpend = 0.0
    @AppStorage("geminiSpendUSD") private var geminiSpend = 0.0
    @AppStorage("meterCalibration") private var calibration = 0.0
    @AppStorage("customLenses") private var customLenses = ""
    @Environment(\.dismiss) private var dismiss

    @State private var keyDraft = ""
    @State private var savedKeyHint: String?

    private var provider: AIProvider { AIProvider(rawValue: providerID) ?? .claude }
    private var modelBinding: Binding<String> { provider == .claude ? $claudeModelID : $geminiModelID }
    private var spendBinding: Binding<Double> { provider == .claude ? $claudeSpend : $geminiSpend }

    var body: some View {
        NavigationStack {
            List {
                SpecSection("Lens on your X-T50") {
                    Picker("Lens", selection: $lensID) {
                        ForEach(CustomLens.allLenses(customLenses)) { Text($0.name).tag($0.id) }
                    }
                    .pickerStyle(.navigationLink)
                    NavigationLink {
                        CustomLensList(lensID: $lensID)
                    } label: {
                        HStack {
                            Label("Your lenses", systemImage: "plus.circle")
                            Spacer()
                            let count = CustomLens.decode(customLenses).count
                            if count > 0 { Text("\(count)").font(Theme.mono(12)).foregroundStyle(Theme.inkMuted) }
                        }
                    }
                }

                SpecSection {
                    NavigationLink {
                        CalibrationView(openMode: onCalibrate)
                    } label: {
                        HStack {
                            Label("Match your X-T50", systemImage: "dial.medium")
                            Spacer()
                            Text(CalibrationView.stops(calibration)).font(Theme.mono(12)).foregroundStyle(Theme.inkMuted)
                        }
                    }
                    NavigationLink {
                        ShotReviewView()
                    } label: {
                        Label("Review a shot", systemImage: "plusminus.circle")
                    }
                    NavigationLink {
                        JournalView()
                    } label: {
                        Label("Shot journal", systemImage: "list.bullet.rectangle")
                    }
                    NavigationLink {
                        ChallengesView(lens: CustomLens.allLenses(customLenses).first { $0.id == lensID } ?? Lens.all[0])
                    } label: {
                        Label("20-day challenges", systemImage: "flag.checkered")
                    }
                } footer: {
                    Text("Match: capture a few scenes with the phone, take the same shots on the camera, and the app learns how far its light readings are from your X-T50's. Review: pick one X-T50 photo to see how far over or under it was and what would have been right.")
                }

                SpecSection {
                    NavigationLink {
                        ManualView()
                    } label: {
                        Label("Manual and setup checklist", systemImage: "book")
                    }
                }

                SpecSection {
                    Toggle("Enable Ask AI", isOn: $aiEnabled)
                    if aiEnabled {
                        Picker("Provider", selection: $providerID) {
                            ForEach(AIProvider.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        .listRowSeparator(.hidden)
                        Picker("Model", selection: modelBinding) {
                            ForEach(provider.models) { model in
                                Text(model.pickerLabel).tag(model.id)
                            }
                        }
                        .pickerStyle(.navigationLink)
                        if let hint = savedKeyHint {
                            LabeledContent("\(provider.title) key", value: hint)
                            Button("Remove key", role: .destructive) {
                                APIKeyStore.delete(provider)
                                refreshHint()
                            }
                        } else {
                            SecureField(provider.keyPlaceholder, text: $keyDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Button("Save key") {
                                let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                APIKeyStore.save(key, for: provider)
                                keyDraft = ""
                                refreshHint()
                            }
                            .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        LabeledContent("Spent on \(provider.title)", value: String(format: "$%.3f", spendBinding.wrappedValue))
                        if spendBinding.wrappedValue > 0 {
                            Button("Reset spend counter") { spendBinding.wrappedValue = 0 }
                        }
                    }
                } header: {
                    Text("Ask AI (optional)")
                } footer: {
                    Text("Claude or Gemini only runs when you tap Ask. " + provider.settingsFooter)
                }

                if let onWalkthrough {
                    SpecSection {
                        Button { onWalkthrough() } label: {
                            Label("Show the walkthrough", systemImage: "rectangle.stack")
                        }
                    }
                }

                SpecSection("How it works") {
                    Text("Your iPhone meters the scene like a light meter and works out its brightness (EV). The app picks the setting that matters most for what you're shooting (aperture, shutter speed or ISO) and balances the other two.")
                    Text("Full Auto watches the scene with Apple's Vision framework on your phone and only switches shot type once it has seen the same thing a few times in a row. Nothing leaves your device unless you tap Ask.")
                    Text("Control locations are a schematic guide. If something doesn't match your camera, your X-T50 manual wins.")
                }
                .font(.footnote)
            }
            .specForm()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear(perform: refreshHint)
            .onChange(of: providerID) { _, _ in
                keyDraft = ""
                refreshHint()
            }
        }
    }

    private func refreshHint() {
        if let key = APIKeyStore.read(provider), !key.isEmpty {
            savedKeyHint = "Saved ••••" + String(key.suffix(4))
        } else {
            savedKeyHint = nil
        }
    }
}
