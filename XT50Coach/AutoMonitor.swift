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
                Rectangle()
                    .fill(locked ? Theme.signal : Color.green)
                    .frame(width: 8, height: 8)
                    .opacity(locked ? 1 : (pulse ? 0.25 : 1))
                    .animation(locked ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
                    .onAppear { pulse = true }
                Text(locked ? "Full Auto · locked" : "Full Auto · watching")
                    .font(Theme.mono(13, .bold))
                    .textCase(.uppercase)
                Spacer()
                SpecChip(title: current.title, icon: current.icon, selected: true)
                    .animation(.snappy, value: current)
            }

            EVScale(ev: observation.ev)

            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Faces").font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
                    Text("\(observation.faces)").font(Theme.mono(18, .bold))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sees").font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
                    if observation.labels.isEmpty {
                        Text("Nothing it recognises").font(.subheadline).foregroundStyle(Theme.inkMuted)
                    } else {
                        FlowRow(labels: observation.labels)
                    }
                }
            }

            if !locked && observation.candidate != current {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Leaning towards \(observation.candidate.title): \(observation.candidateReason)")
                        .font(.footnote)
                    StepMeter(value: observation.streak, total: observation.needed)
                }
                .foregroundStyle(Theme.inkMuted)
                .transition(.opacity)
            } else {
                Text(locked ? "Tap the lock to resume watching." : "Why: \(observation.candidateReason). Settings update as the light changes.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .card()
        .animation(.snappy, value: observation.candidate)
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

/// A ruler from EV −6 to 16 with an orange pointer, like the scale on a hand-held meter.
private struct EVScale: View {
    let ev: Double
    private static let range: ClosedRange<Double> = -6...16

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Light").font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
                Spacer()
                Text("\(AutoMonitorCard.describe(ev)) · EV \(String(format: "%.1f", ev))")
                    .font(Theme.mono(11, .medium))
            }
            Canvas { ctx, size in
                let span = Self.range.upperBound - Self.range.lowerBound
                func x(_ v: Double) -> CGFloat { CGFloat((v - Self.range.lowerBound) / span) * (size.width - 2) + 1 }
                var ticks = Path()
                for v in stride(from: Self.range.lowerBound, through: Self.range.upperBound, by: 1) {
                    let major = Int(v) % 4 == 0
                    ticks.move(to: CGPoint(x: x(v), y: 10))
                    ticks.addLine(to: CGPoint(x: x(v), y: major ? 20 : 15))
                    if major {
                        ctx.draw(Text("\(Int(v))").font(Theme.mono(9)).foregroundColor(Theme.inkMuted),
                                 at: CGPoint(x: x(v), y: 28), anchor: .center)
                    }
                }
                ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: 10)); $0.addLine(to: CGPoint(x: size.width, y: 10)) },
                           with: .color(Theme.ink), lineWidth: 1)
                ctx.stroke(ticks, with: .color(Theme.ink), lineWidth: 1)
                let px = x(min(max(ev, Self.range.lowerBound), Self.range.upperBound))
                var pointer = Path()
                pointer.move(to: CGPoint(x: px, y: 10))
                pointer.addLine(to: CGPoint(x: px - 5, y: 1))
                pointer.addLine(to: CGPoint(x: px + 5, y: 1))
                pointer.closeSubpath()
                ctx.fill(pointer, with: .color(Theme.signal))
                ctx.fill(Path(CGRect(x: px - 1, y: 10, width: 2, height: 12)), with: .color(Theme.signal))
            }
            .frame(height: 34)
            .animation(.snappy, value: (ev * 4).rounded())
            .accessibilityLabel("Light level EV \(String(format: "%.1f", ev))")
        }
    }
}

/// Segmented progress (e.g. 2 of 3 consistent detections).
private struct StepMeter: View {
    let value: Int
    let total: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(total, 1), id: \.self) { i in
                Rectangle()
                    .fill(i < value ? Theme.signal : Color.clear)
                    .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                    .frame(height: 8)
            }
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
                    .font(Theme.mono(11, .medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Theme.signal.opacity(0.08 + 0.3 * label.confidence))
                    .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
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
