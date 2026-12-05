import SwiftUI

/// Live readout for Full Auto: what the on-device recognition sees and which shot type it's using.
struct AutoMonitorCard: View {
    let observation: SceneObservation
    let current: ShotType
    let locked: Bool

    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(locked ? Color.orange : Color.green)
                    .frame(width: 8, height: 8)
                    .opacity(locked ? 1 : (pulse ? 0.25 : 1))
                    .animation(locked ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
                    .onAppear { pulse = true }
                Text(locked ? "Full Auto · reading locked" : "Full Auto is watching")
                    .font(.headline)
                Spacer()
                Label(current.title, systemImage: current.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .contentTransition(.opacity)
                    .animation(.snappy, value: current)
            }

            brightness

            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Faces").font(.caption).foregroundStyle(.secondary)
                    Label("\(observation.faces)", systemImage: observation.faces > 0 ? "face.smiling" : "face.dashed")
                        .font(.subheadline.monospacedDigit())
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sees").font(.caption).foregroundStyle(.secondary)
                    if observation.labels.isEmpty {
                        Text("Nothing it recognises").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        FlowRow(labels: observation.labels)
                    }
                }
            }

            if !locked && observation.candidate != current {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Leaning towards \(observation.candidate.title): \(observation.candidateReason)",
                          systemImage: "arrow.triangle.2.circlepath")
                        .font(.footnote)
                    ProgressView(value: Double(observation.streak), total: Double(observation.needed))
                }
                .foregroundStyle(.secondary)
                .transition(.opacity)
            } else {
                Text(locked ? "Tap the lock to resume watching." : "Why: \(observation.candidateReason). Settings update as the light changes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
        .animation(.snappy, value: observation.candidate)
    }

    private var brightness: some View {
        let ev = observation.ev
        let fraction = min(max((ev + 6) / 22, 0), 1)   // EV -6 … 16
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Light").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(Self.describe(ev)) · EV \(String(format: "%.1f", ev))")
                    .font(.caption.monospacedDigit())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [.indigo, .purple, .orange, .yellow],
                                                  startPoint: .leading, endPoint: .trailing))
                        .opacity(0.35)
                    Circle()
                        .fill(.white)
                        .shadow(radius: 1.5)
                        .frame(width: 12, height: 12)
                        .offset(x: (geo.size.width - 12) * fraction)
                }
            }
            .frame(height: 12)
            .animation(.snappy, value: (ev * 4).rounded())
        }
    }

    static func describe(_ ev: Double) -> String {
        switch ev {
        case 14...: return "Bright sun"
        case 12..<14: return "Hazy or overcast"
        case 9..<12: return "Shade or heavy cloud"
        case 6..<9: return "Bright indoors or dusk"
        case 3..<6: return "Dim indoors"
        case 0..<3: return "Night, lit streets"
        default: return "Moonlight or starlight"
        }
    }
}

/// Recognised labels as small capsules that wrap onto new lines.
private struct FlowRow: View {
    let labels: [SceneLabel]

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(labels, id: \.self) { label in
                Text("\(label.name) \(Int((label.confidence * 100).rounded()))%")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.12 + 0.25 * label.confidence), in: Capsule())
            }
        }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
