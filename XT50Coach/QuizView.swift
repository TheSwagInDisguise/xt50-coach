import SwiftUI

/// Practice mode: guess the settings, then compare with the suggestion.
struct QuizView: View {
    let answer: Recommendation
    let lens: Lens
    @Binding var revealed: Bool

    @State private var guessN: Double = 5.6
    @State private var guessT: Double = 1.0 / 125
    @State private var guessISO: Int = 400

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What would you set?").font(.headline)
            HStack(alignment: .top) {
                guessColumn("Aperture") {
                    Picker("Aperture", selection: $guessN) {
                        ForEach(Scales.apertures.filter { $0 >= lens.widest - 0.01 }, id: \.self) {
                            Text(Scales.apertureLabel($0)).tag($0)
                        }
                    }
                }
                guessColumn("Shutter") {
                    Picker("Shutter", selection: $guessT) {
                        ForEach(Scales.shutters, id: \.self) { Text(Scales.shutterLabel($0)).tag($0) }
                    }
                }
                guessColumn("ISO") {
                    Picker("ISO", selection: $guessISO) {
                        ForEach(Scales.isos, id: \.self) { Text("\($0)").tag($0) }
                    }
                }
            }
            .pickerStyle(.menu)
            .disabled(revealed)

            if !revealed {
                Button { withAnimation(.snappy) { revealed = true } } label: {
                    Text("Check my guess").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
            } else {
                Text(answer.reasoning).font(.callout).foregroundStyle(.secondary)
                feedback
                Button("Try again") { withAnimation { revealed = false } }
            }
        }
        .card()
        .onAppear {
            if guessN < lens.widest { guessN = Scales.apertures.first { $0 >= lens.widest - 0.01 } ?? 5.6 }
        }
    }

    private func guessColumn<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 2) {
            content()
            Text(title).font(.caption).foregroundStyle(.secondary)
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
                    .foregroundStyle(.orange).font(.subheadline.bold())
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
                    .font(.footnote).foregroundStyle(.secondary)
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
    @Binding var claudeEnabled: Bool
    @Binding var claudeModelID: String
    @AppStorage("claudeSpendUSD") private var spend = 0.0
    @Environment(\.dismiss) private var dismiss

    @State private var keyDraft = ""
    @State private var savedKeyHint: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Lens on your X-T50") {
                    Picker("Lens", selection: $lensID) {
                        ForEach(Lens.all) { Text($0.name).tag($0.id) }
                    }
                    .pickerStyle(.navigationLink)
                }

                Section {
                    Toggle("Enable Ask Claude", isOn: $claudeEnabled)
                    if claudeEnabled {
                        Picker("Model", selection: $claudeModelID) {
                            ForEach(ClaudeModel.allCases) { model in
                                Text("\(model.title) · ≈\(model.estimateLabel) per ask").tag(model.rawValue)
                            }
                        }
                        .pickerStyle(.navigationLink)
                        if let hint = savedKeyHint {
                            LabeledContent("API key", value: hint)
                            Button("Remove key", role: .destructive) {
                                APIKeyStore.delete()
                                savedKeyHint = nil
                            }
                        } else {
                            SecureField("Anthropic API key (sk-ant-…)", text: $keyDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Button("Save key") {
                                let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                APIKeyStore.save(key)
                                keyDraft = ""
                                refreshHint()
                            }
                            .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        LabeledContent("Spent so far", value: String(format: "$%.3f", spend))
                        if spend > 0 {
                            Button("Reset spend counter") { spend = 0 }
                        }
                    }
                } header: {
                    Text("Ask Claude (optional)")
                } footer: {
                    Text("Claude only runs when you tap Ask Claude. Each tap sends one downscaled photo and the light reading to Anthropic and is billed to your API key; the price shown is an estimate. Create a key in the Claude Console at platform.claude.com. The key is stored in this iPhone's Keychain and only sent to api.anthropic.com.")
                }

                Section("How it works") {
                    Text("Your iPhone meters the scene like a light meter and works out its brightness (EV). The app picks the setting that matters most for what you're shooting (aperture, shutter speed or ISO) and balances the other two.")
                    Text("Scene detection happens on your phone using Apple's Vision framework. Nothing leaves your device unless you tap Ask Claude.")
                    Text("Control locations are a schematic guide. If something doesn't match your camera, your X-T50 manual wins.")
                }
                .font(.footnote)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear(perform: refreshHint)
        }
        .tint(Color.accentColor)
    }

    private func refreshHint() {
        if let key = APIKeyStore.read(), !key.isEmpty {
            savedKeyHint = "Saved ••••" + String(key.suffix(4))
        } else {
            savedKeyHint = nil
        }
    }
}
