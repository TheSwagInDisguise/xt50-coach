import SwiftUI

/// The instrument panel under the viewfinder: an orange readout slab, the dials as they'd sit on the camera,
/// and a row of buttons. Always drawn in the dark "camera body" palette.
struct MeterPanel: View {
    let rec: Recommendation?
    let hidden: Bool
    let ev: Double?
    let lens: Lens
    @Binding var lensID: String
    /// Current focal length of a zoom (ignored for primes).
    @Binding var focal: Double
    let modeTitle: String
    let fromAI: Bool
    let onOpen: (CameraControl?) -> Void
    @AppStorage("customLenses") private var customLenses = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            Button { onOpen(nil) } label: {
                ReadoutSlab(rec: rec, hidden: hidden, ev: ev, modeTitle: modeTitle, fromAI: fromAI)
            }
            .buttonStyle(PressDimStyle())
            .accessibilityHint("Shows how to set this on the camera")

            HStack(spacing: 8) {
                Menu {
                    Picker("Lens", selection: $lensID) {
                        ForEach(CustomLens.allLenses(customLenses)) { Text($0.name).tag($0.id) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.aperture").font(.system(size: 11, weight: .semibold))
                        Text(lens.shortName)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .font(Theme.mono(11, .bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                }
                .accessibilityLabel("Lens: \(lens.name). Change lens")
                if lens.isZoom {
                    Menu {
                        Picker("Zoom", selection: $focal) {
                            ForEach(lens.focalStops, id: \.self) { f in
                                Text("\(Int(f))mm · widest \(Scales.apertureLabel(lens.widest(at: f)))").tag(f)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("@ \(Int(focal))MM")
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        }
                        .font(Theme.mono(11, .bold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                    }
                    .accessibilityLabel("Zoomed to \(Int(focal)) millimetres. Change zoom position")
                }
                Text(lens.hasRing ? (lens.isZoom ? "APERTURE RING" : "HAS APERTURE RING") : (lens.isZoom ? "NO RING · FRONT DIAL" : "NO RING · USE FRONT DIAL"))
                    .font(Theme.mono(9, .medium))
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.bottom, -6)

            Button { onOpen(lens.hasRing ? .apertureRing : .frontDial) } label: {
                ApertureStrip(aperture: show ? rec?.aperture : nil, widest: lens.widest(at: focal), hasRing: lens.hasRing)
            }
            .buttonStyle(PressDimStyle())
            .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8), value: rec?.aperture)

            HStack(alignment: .bottom, spacing: 12) {
                Button { onOpen(.qButton) } label: {
                    DialView(dial: .iso, position: show ? rec.map { DialFace.iso.position(iso: $0.iso) } : nil,
                             diameter: 138, caption: "ISO · Q MENU",
                             note: show ? rec.map { "\($0.iso)" } : nil)
                }
                .buttonStyle(PressDimStyle())
                Spacer(minLength: 0)
                Button { onOpen(.shutterDial) } label: {
                    DialView(dial: .shutter, position: show ? rec.map { DialFace.shutter.position(shutter: $0) } : nil,
                             diameter: 192, caption: "SHUTTER DIAL", note: show ? rec.map(Self.shutterNote) : nil)
                }
                .buttonStyle(PressDimStyle())
            }
        }
    }

    private var show: Bool { !hidden }

    private static func shutterNote(_ r: Recommendation) -> String {
        guard let dial = Guidance.dialPosition(for: r) else { return "T + REAR DIAL → \(Scales.shutterLabel(r.shutter))" }
        return abs(log2(dial / r.shutter)) > 0.1 ? "+ REAR DIAL → \(Scales.shutterLabel(r.shutter))" : Scales.shutterLabel(r.shutter)
    }
}

/// Dims a tappable panel element while pressed.
struct PressDimStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

// MARK: - Readout slab

struct ReadoutSlab: View {
    let rec: Recommendation?
    let hidden: Bool
    let ev: Double?
    let modeTitle: String
    let fromAI: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                cell(rec.map { Scales.apertureLabel($0.aperture) }, "Aperture")
                Rectangle().fill(Theme.onSignal.opacity(0.35)).frame(width: 1, height: 44)
                cell(rec.map { Scales.shutterLabel($0.shutter) }, "Shutter")
                Rectangle().fill(Theme.onSignal.opacity(0.35)).frame(width: 1, height: 44)
                cell(rec.map { "\($0.iso)" }, "ISO")
            }
            Rectangle().fill(Theme.onSignal.opacity(0.35)).frame(height: 1)
            HStack(spacing: 10) {
                Text(ev.map { String(format: "EV %.1f", $0) } ?? "EV –")
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .leading)
                ScaleMeter(bias: hidden ? nil : rec?.meterBias, ignored: rec?.ignoresMeter == true)
                Text(fromAI ? "◆ AI" : modeTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(Theme.mono(11, .bold, relativeTo: .caption))
            .textCase(.uppercase)
        }
        .foregroundStyle(Theme.onSignal)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.signal)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "chevron.up")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.onSignal.opacity(0.6))
                .padding(6)
        }
    }

    private var accessibilityText: String {
        guard let rec else { return "Metering" }
        let settings = hidden
            ? "Settings hidden for practice"
            : "Aperture \(Scales.apertureLabel(rec.aperture)), shutter \(Scales.shutterLabel(rec.shutter)), ISO \(rec.iso)"
        let light = ev.map { String(format: "Light EV %.1f", $0) } ?? ""
        return [settings, light, fromAI ? "Suggested by AI" : modeTitle].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private func cell(_ value: String?, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(hidden ? "?" : (value ?? "–"))
                .font(Theme.mono(30, .bold, relativeTo: .largeTitle))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
            Text(label).font(Theme.mono(10, .medium, relativeTo: .caption2)).textCase(.uppercase).opacity(0.75)
        }
        .frame(maxWidth: .infinity)
    }
}

/// What the camera's exposure scale should show with these settings (−3…+3).
private struct ScaleMeter: View {
    let bias: Double?
    let ignored: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text("−3")
            Canvas { ctx, size in
                let ink = Theme.onSignal
                for i in 0...18 {
                    let x = CGFloat(i) / 18 * (size.width - 2) + 1
                    let major = i % 3 == 0
                    let h: CGFloat = i == 9 ? size.height : (major ? size.height * 0.7 : size.height * 0.45)
                    ctx.fill(Path(CGRect(x: x - 0.5, y: (size.height - h) / 2, width: 1, height: h)),
                             with: .color(ink.opacity(major ? 0.9 : 0.5)))
                }
                if let bias, !ignored {
                    let v = min(max(bias, -3), 3)
                    let x = CGFloat((v + 3) / 6) * (size.width - 2) + 1
                    ctx.fill(Path(CGRect(x: x - 2, y: 0, width: 4, height: size.height)), with: .color(ink))
                }
            }
            .frame(width: 74, height: 12)
            .overlay {
                if ignored {
                    Text("IGNORE").font(Theme.mono(9, .bold)).padding(.horizontal, 3).background(Theme.signal)
                }
            }
            Text("+3")
        }
        .font(Theme.mono(9, .medium))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ignored ? "Ignore the exposure scale" : "Exposure scale should read \(String(format: "%+.1f", bias ?? 0))")
    }
}

// MARK: - Dials

enum DialFace {
    case shutter, iso

    var labels: [String] {
        switch self {
        case .shutter: return ["A", "4000", "2000", "1000", "500", "250", "125", "60", "30", "15", "8", "4", "2", "1", "T", "B"]
        case .iso: return ["A", "L", "200", "400", "800", "1600", "3200", "6400", "12800", "H"]
        }
    }

    /// Labels printed in orange, like the engraved letters on the camera.
    func isLetter(_ label: String) -> Bool { label.first?.isLetter == true }

    /// Index of the dial position for a recommendation (T for exposures longer than a second).
    func position(shutter r: Recommendation) -> Double {
        guard let dial = Guidance.dialPosition(for: r) else { return 14 }
        return Double(labels.firstIndex(of: String(Int((1 / dial).rounded()))) ?? 0)
    }

    /// ISO sits on a log scale between the printed stops (L = 100, H = 25600).
    func position(iso: Int) -> Double { 2 + log2(Double(iso) / 200) }
}

struct DialView: View {
    let dial: DialFace
    /// Fractional index brought under the index mark; nil parks the dial on A (practice mode).
    let position: Double?
    let diameter: CGFloat
    let caption: String
    let note: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let count = Double(dial.labels.count)
        let step = 360 / count
        VStack(spacing: 6) {
            ZStack(alignment: .top) {
                Canvas { ctx, size in draw(&ctx, size: size) }
                    .frame(width: diameter, height: diameter)
                    .rotationEffect(.degrees(-(position ?? 0) * step))
                    .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.75), value: position)
                // Fixed index mark at 12 o'clock.
                Rectangle()
                    .fill(position == nil ? Theme.inkMuted : Theme.signal)
                    .frame(width: 3, height: 12)
                    .offset(y: -10)
            }
            .padding(.top, 10)
            Text(caption).font(Theme.mono(10, .bold)).foregroundStyle(Theme.ink)
            Text(note ?? " ")
                .font(Theme.mono(10, .medium))
                .foregroundStyle(Theme.signalText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: max(diameter, 146))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption): \(note ?? "not shown")")
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let r = size.width / 2
        // Knurled rim.
        for i in 0..<72 {
            let a = CGFloat(i) / 72 * 2 * .pi
            let p1 = CGPoint(x: c.x + cos(a) * (r - 4), y: c.y + sin(a) * (r - 4))
            let p2 = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            ctx.stroke(Path { $0.move(to: p1); $0.addLine(to: p2) }, with: .color(Theme.inkMuted.opacity(0.7)), lineWidth: 1)
        }
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r + 6, y: c.y - r + 6, width: (r - 6) * 2, height: (r - 6) * 2)),
                   with: .color(Theme.hairline), lineWidth: 1)
        // Engraved values, reading outward from the centre.
        let labels = dial.labels
        let fontSize: CGFloat = diameter > 160 ? 12 : 11
        for (i, label) in labels.enumerated() {
            let angle = Angle.degrees(Double(i) / Double(labels.count) * 360)
            ctx.drawLayer { layer in
                layer.translateBy(x: c.x, y: c.y)
                layer.rotate(by: angle)
                let color = dial.isLetter(label) ? Theme.signalText : Theme.ink
                let text = Text(label).font(Theme.mono(label.count >= 5 ? fontSize - 3 : (label.count == 4 ? fontSize - 2 : fontSize), .bold)).foregroundColor(color)
                layer.draw(text, at: CGPoint(x: 0, y: -(r - 18)), anchor: .center)
            }
        }
        // Centre boss.
        let boss = r * 0.22
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - boss, y: c.y - boss, width: boss * 2, height: boss * 2)), with: .color(Theme.ink))
    }
}

// MARK: - Aperture ring

/// The aperture ring seen from above: a strip of f-numbers sliding under a fixed orange index.
struct ApertureStrip: View, Animatable {
    var offset: Double
    let active: Bool
    let aperture: Double?
    let widest: Double
    let hasRing: Bool

    init(aperture: Double?, widest: Double, hasRing: Bool) {
        offset = aperture.map(Self.position) ?? Double(Scales.apertures.firstIndex(of: 5.6) ?? 15)
        active = aperture != nil
        self.aperture = aperture
        self.widest = widest
        self.hasRing = hasRing
    }

    /// Fractional index on the ⅓-stop scale, so in-between values such as f/4.8 sit between their neighbours.
    static func position(_ a: Double) -> Double {
        let list = Scales.apertures
        if let exact = list.firstIndex(where: { abs($0 - a) < 0.01 }) { return Double(exact) }
        guard let upper = list.firstIndex(where: { $0 > a }), upper > 0 else { return a < list[0] ? 0 : Double(list.count - 1) }
        let lower = upper - 1
        return Double(lower) + log(a / list[lower]) / log(list[upper] / list[lower])
    }

    var animatableData: Double {
        get { offset }
        set { offset = newValue }
    }

    private static let spacing: CGFloat = 11
    private static let fullStops: Set<Double> = [1.0, 1.4, 2.0, 2.8, 4.0, 5.6, 8.0, 11, 16, 22]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(hasRing ? "APERTURE RING · LENS" : "APERTURE · FRONT DIAL").font(Theme.mono(10, .bold))
                Spacer()
                Text(aperture.map(Scales.apertureLabel) ?? " ")
                    .font(Theme.mono(10, .medium))
                    .foregroundStyle(Theme.signalText)
            }
            Canvas { ctx, size in
                let mid = size.width / 2
                for (i, n) in Scales.apertures.enumerated() {
                    let x = mid + (CGFloat(i) - CGFloat(offset)) * Self.spacing
                    guard x > -20, x < size.width + 20 else { continue }
                    let usable = n >= widest - 0.01
                    let major = Self.fullStops.contains(n)
                    let color = usable ? Theme.ink : Theme.inkMuted.opacity(0.45)
                    let h: CGFloat = major ? 12 : 7
                    ctx.fill(Path(CGRect(x: x - 0.5, y: size.height - h, width: 1, height: h)), with: .color(color))
                    if major {
                        let label = n == n.rounded() ? "\(Int(n))" : String(format: "%.1f", n)
                        ctx.draw(Text(label).font(Theme.mono(12, .bold)).foregroundColor(color),
                                 at: CGPoint(x: x, y: 8), anchor: .center)
                    }
                }
                // Fade the ends like a ring curving away.
                let fade = Gradient(colors: [Theme.ground, Theme.ground.opacity(0), Theme.ground.opacity(0), Theme.ground])
                ctx.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(fade, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                // Index.
                var tri = Path()
                tri.move(to: CGPoint(x: mid, y: size.height + 1))
                tri.addLine(to: CGPoint(x: mid - 5, y: size.height + 8))
                tri.addLine(to: CGPoint(x: mid + 5, y: size.height + 8))
                tri.closeSubpath()
                ctx.fill(tri, with: .color(active ? Theme.signal : Theme.inkMuted))
                ctx.fill(Path(CGRect(x: mid - 1, y: size.height - 16, width: 2, height: 17)),
                         with: .color(active ? Theme.signal : Theme.inkMuted))
            }
            .frame(height: 30)
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1).offset(y: -8) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aperture.map { "Aperture \(Scales.apertureLabel($0))" } ?? "Aperture hidden")
    }
}

// MARK: - Button bar

struct PanelButton: View {
    let icon: String
    let caption: String
    var active = false

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 46, height: 46)
                .foregroundStyle(active ? Theme.onSignal : Theme.ink)
                .background(active ? Theme.signal : Theme.paper)
                .overlay(Rectangle().strokeBorder(active ? Theme.signal : Theme.rule, lineWidth: 1))
            Text(caption)
                .font(Theme.mono(9, .bold))
                .foregroundStyle(active ? Theme.signalText : Theme.inkMuted)
                .lineLimit(1)
        }
        .frame(minWidth: 50)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption.capitalized)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// The big round centre button: holds the current light reading, like a meter's hold button.
struct HoldButton: View {
    let locked: Bool

    var body: some View {
        ZStack {
            Circle().fill(locked ? Theme.signal : Theme.ink).frame(width: 64, height: 64)
            Circle().strokeBorder(Theme.ground, lineWidth: 2).frame(width: 58, height: 58)
            Image(systemName: locked ? "lock.fill" : "lock.open")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(locked ? Theme.onSignal : Theme.ground)
        }
        .overlay(alignment: .bottom) {
            Text(locked ? "HELD" : "HOLD")
                .font(Theme.mono(9, .bold))
                .foregroundStyle(locked ? Theme.signalText : Theme.inkMuted)
                .offset(y: 16)
        }
        .padding(.bottom, 14)
    }
}
