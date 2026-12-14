import SwiftUI

/// How much of the scene is sharp: thin-lens depth of field for the X-T50's APS-C sensor.
enum DepthOfField {
    /// Circle of confusion in mm for APS-C (0.03 mm full frame ÷ 1.5 crop).
    static let circleOfConfusion = 0.02

    /// Hyperfocal distance in metres: focus here and everything from half of it to infinity is sharp.
    static func hyperfocal(focal: Double, n: Double) -> Double {
        (focal * focal / (n * circleOfConfusion) + focal) / 1000
    }

    /// Near and far limits of acceptable sharpness in metres, focused at `distance` metres.
    /// `far` is nil when it reaches infinity.
    static func limits(focal: Double, n: Double, distance: Double) -> (near: Double, far: Double?) {
        let h = hyperfocal(focal: focal, n: n) * 1000
        let s = distance * 1000
        let f = focal
        let near = s * (h - f) / (h + s - 2 * f)
        let far: Double? = s >= h ? nil : s * (h - f) / (h - s)
        return (near / 1000, far.map { $0 / 1000 })
    }

    /// Default subject distance for a shot type, in metres.
    static func defaultDistance(for shot: ShotType) -> Double {
        switch shot {
        case .portrait: return 2
        case .action: return 5
        default: return 3
        }
    }

    static let distances: [Double] = [1, 2, 3, 5, 10, 20]

    static func format(_ metres: Double) -> String {
        if metres < 10 { return String(format: "%.1f m", metres) }
        return String(format: "%.0f m", metres)
    }
}

/// Coach-sheet card: what's sharp at the suggested aperture and current focal length.
struct DepthOfFieldCard: View {
    let focal: Double
    let aperture: Double
    let shot: ShotType
    @State private var distance: Double

    init(focal: Double, aperture: Double, shot: ShotType) {
        self.focal = focal
        self.aperture = aperture
        self.shot = shot
        _distance = State(initialValue: DepthOfField.defaultDistance(for: shot))
    }

    private var limits: (near: Double, far: Double?) {
        DepthOfField.limits(focal: focal, n: aperture, distance: distance)
    }
    private var hyperfocal: Double { DepthOfField.hyperfocal(focal: focal, n: aperture) }

    private var summary: String {
        let near = DepthOfField.format(limits.near)
        guard let far = limits.far else { return "Sharp from \(near) to infinity." }
        let depth = far - limits.near
        let depthText = depth < 1 ? String(format: "%.0f cm", depth * 100) : DepthOfField.format(depth)
        return "Sharp from \(near) to \(DepthOfField.format(far)): \(depthText) deep."
    }

    var body: some View {
        FoldingCard(title: "Depth of field", summary: shortSummary) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Scales.apertureLabel(aperture)) at \(Int(focal.rounded()))mm, focused \(DepthOfField.format(distance)) away")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.inkMuted)
                Spacer()
                Menu {
                    Picker("Subject distance", selection: $distance) {
                        ForEach(DepthOfField.distances, id: \.self) { d in
                            Text("Subject at \(DepthOfField.format(d))").tag(d)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("AT \(DepthOfField.format(distance).uppercased())")
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .font(Theme.mono(11, .bold))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                }
                .accessibilityLabel("Subject distance")
                .accessibilityValue(DepthOfField.format(distance))
            }
            DepthBar(near: limits.near, far: limits.far, focus: distance)
                .frame(height: 34)
                .accessibilityHidden(true)
            Text(summary).font(.callout)
            if shot == .landscape {
                Text("Landscape tip: focus on something about \(DepthOfField.format(hyperfocal)) away (the hyperfocal distance). Everything from \(DepthOfField.format(hyperfocal / 2)) to the horizon will be sharp.")
                    .font(.callout)
                    .foregroundStyle(Theme.inkMuted)
            } else if shot == .portrait {
                Text("A shallow zone keeps your subject sharp and softens the background. Focus on the nearest eye."
                     + (limits.far.map { $0 - limits.near > 1 } ?? true
                        ? " This zone is deep: zoom in or step closer for a softer background." : ""))
                    .font(.callout)
                    .foregroundStyle(Theme.inkMuted)
            } else {
                Text("A wider aperture (smaller f-number) makes this zone shallower; a narrower one deepens it.")
                    .font(.callout)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
    }

    /// Folded: the sharp zone in a few characters, e.g. "1.0 M – ∞".
    private var shortSummary: String {
        let near = DepthOfField.format(limits.near).uppercased()
        guard let far = limits.far else { return "\(near) – ∞" }
        return "\(near) – \(DepthOfField.format(far).uppercased())"
    }
}

/// A logarithmic distance scale from 0.5 m to infinity with the sharp zone filled in.
private struct DepthBar: View {
    let near: Double
    let far: Double?
    let focus: Double

    private static let minD = 0.5
    private static let maxD = 50.0

    private func x(_ d: Double, width: CGFloat) -> CGFloat {
        let usable = width * 0.9   // the last 10% is "∞"
        let clamped = min(max(d, Self.minD), Self.maxD)
        return usable * CGFloat(log(clamped / Self.minD) / log(Self.maxD / Self.minD))
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x0 = x(near, width: w)
            let x1 = far.map { x($0, width: w) } ?? w
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Theme.hairline).frame(height: 10).offset(y: 4)
                Rectangle().fill(Theme.signal.opacity(0.85))
                    .frame(width: max(2, x1 - x0), height: 10)
                    .offset(x: x0, y: 4)
                Rectangle().fill(Theme.ink).frame(width: 2, height: 18).offset(x: x(focus, width: w) - 1)
                ForEach([0.5, 1, 2, 5, 10, 20], id: \.self) { d in
                    Text(d < 1 ? "0.5" : String(format: "%.0f", d))
                        .font(Theme.mono(9))
                        .foregroundStyle(Theme.inkMuted)
                        .fixedSize()
                        .offset(x: x(d, width: w) - (d < 1 ? 0 : 4), y: 20)
                }
                Text("∞ m").font(Theme.mono(9)).foregroundStyle(Theme.inkMuted)
                    .fixedSize()
                    .offset(x: w - 22, y: 20)
            }
        }
    }
}
