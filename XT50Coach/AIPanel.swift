import SwiftUI

/// The opt-in "Ask Claude / Ask Gemini" section. Nothing is sent unless the user taps the button.
struct AIPanel: View {
    @ObservedObject var assistant: AIAssistant
    let enabled: Bool
    let model: AIModel
    let lens: Lens
    let onAsk: (String) -> Void
    let openSettings: () -> Void

    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(enabled ? "Tricky light? Ask \(name)" : "Tricky light? Ask AI", systemImage: "sparkles")
                .font(.headline)

            if !enabled && assistant.advice == nil {
                Text("For backlight, snow, sunsets or stage lights, Claude or Gemini can look at the scene and adjust the settings. It's off by default and only runs when you tap it, using your own API key.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Set up in Settings", action: openSettings)
                    .font(.subheadline)
            } else {
                if assistant.advice == nil {
                    Text("\(name) looks at this frame and the light reading. Each tap is one request.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                TextField("Anything tricky? e.g. \"sunset behind my friend\" (optional)", text: $note, axis: .vertical)
                    .font(.subheadline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.background.secondary, in: .rect(cornerRadius: 14, style: .continuous))
                    .lineLimit(1...3)

                Button {
                    onAsk(note)
                } label: {
                    HStack {
                        if assistant.isLoading {
                            ProgressView().tint(.white)
                            Text("Asking \(name)…")
                        } else {
                            Image(systemName: "sparkles")
                            Text(assistant.advice == nil ? "Ask \(name)" : "Ask again")
                            Text("· ≈\(model.estimateLabel)").foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(assistant.isLoading || !enabled)

                if let error = assistant.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if let advice = assistant.advice {
                adviceCard(advice)
            }
        }
        .card()
    }

    private var name: String { model.provider.title }

    private func adviceCard(_ advice: AIAdvice) -> some View {
        let source = assistant.answeredBy?.title ?? name
        let rec = advice.recommendation(lens: lens)
        return VStack(alignment: .leading, spacing: 8) {
            Divider()
            HStack {
                Text(advice.sceneSummary).font(.subheadline.bold())
                Spacer()
                if let cost = assistant.lastCost {
                    Text("\(source) · \(AIModel.format(cost))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                pill(Scales.apertureLabel(rec.aperture))
                pill(Scales.shutterLabel(rec.shutter))
                pill("ISO \(rec.iso)")
                if abs(advice.meterBiasStops) >= 0.3 {
                    pill(String(format: "%+.1f EV", advice.meterBiasStops))
                }
            }
            if !advice.trickyLight.isEmpty {
                Label(advice.trickyLight, systemImage: "sun.max.trianglebadge.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if !assistant.useAdvice {
                Text(advice.explanation).font(.footnote)
            }
            if !advice.focusTip.isEmpty {
                Label(advice.focusTip, systemImage: "scope").font(.footnote)
            }
            if advice.meteringMode != "multi" {
                Label("Metering: \(advice.meteringLabel)", systemImage: "camera.metering.spot").font(.footnote)
            }
            Toggle("Use \(source)'s settings in the steps below", isOn: $assistant.useAdvice)
                .font(.footnote)
        }
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.bold().monospacedDigit())
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
    }
}
