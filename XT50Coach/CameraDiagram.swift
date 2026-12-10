import SwiftUI

/// Concept-sketch reference drawing of the X-T50 (top and rear views) on a drafting grid, with numbered tags.
/// Positions are approximate and not to scale; overall dimensions are in millimetres.
struct CameraDiagram: View {
    let highlight: CameraControl?
    var showsLegend = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Drawing space in millimetres. Top view: back edge at y≈10, lens toward +y, then mirrored when drawn (see
    // `topMirror`) so the lens points up, away from the user, like the rear view seen from behind.
    // Rear view starts at y = rearY.
    private static let minX: CGFloat = -12
    private static let maxX: CGFloat = 136
    private static let minY: CGFloat = -8
    private static let maxY: CGFloat = 204
    private static let rearY: CGFloat = 106
    /// Top-view y coordinates are drawn at `topMirror - y`.
    private static let topMirror: CGFloat = 92

    private enum Shape {
        case circle(CGPoint, CGFloat)
        case rect(CGRect)
    }

    private struct Part {
        let control: CameraControl?
        let number: Int
        let name: String
        let shape: Shape
        let tag: CGPoint
    }

    private static let parts: [Part] = {
        let r = rearY
        return [
            Part(control: .filmSimDial, number: 1, name: "Film sim dial",
                 shape: .circle(CGPoint(x: 20, y: 25), 10), tag: CGPoint(x: 4, y: -1)),
            Part(control: .shutterDial, number: 2, name: "Shutter speed dial",
                 shape: .circle(CGPoint(x: 86, y: 25), 11), tag: CGPoint(x: 80, y: -1)),
            Part(control: .expCompDial, number: 3, name: "Exp. comp. dial",
                 shape: .circle(CGPoint(x: 110, y: 22), 8), tag: CGPoint(x: 124, y: -1)),
            Part(control: .shutterButton, number: 4, name: "Shutter button",
                 shape: .circle(CGPoint(x: 101, y: 37), 4), tag: CGPoint(x: 128, y: 58)),
            Part(control: .frontDial, number: 5, name: "Front command dial",
                 shape: .rect(CGRect(x: 87, y: 46, width: 11, height: 3.5)), tag: CGPoint(x: 100, y: 68)),
            Part(control: .apertureRing, number: 6, name: "Aperture ring",
                 shape: .rect(CGRect(x: 31, y: 58, width: 42, height: 9)), tag: CGPoint(x: 8, y: 70)),
            Part(control: .rearDial, number: 7, name: "Rear command dial",
                 shape: .rect(CGRect(x: 106, y: r + 15, width: 13, height: 4)), tag: CGPoint(x: 94, y: r + 4)),
            Part(control: .qButton, number: 8, name: "Q button",
                 shape: .circle(CGPoint(x: 114, y: r + 40), 3.5), tag: CGPoint(x: 130, y: r + 32)),
            Part(control: nil, number: 9, name: "Focus lever",
                 shape: .circle(CGPoint(x: 101, y: r + 52), 3), tag: CGPoint(x: 130, y: r + 52)),
            Part(control: .menuButton, number: 10, name: "MENU/OK",
                 shape: .circle(CGPoint(x: 107, y: r + 67), 4.5), tag: CGPoint(x: 130, y: r + 72)),
            Part(control: .autoLever, number: 11, name: "Auto mode lever",
                 shape: .rect(CGRect(x: 70, y: 31, width: 6, height: 3.5)), tag: CGPoint(x: 80, y: 60)),
            Part(control: .focusSelector, number: 12, name: "Focus mode sel.",
                 shape: .rect(CGRect(x: 17, y: 43, width: 8, height: 3)), tag: CGPoint(x: 5, y: 55)),
            Part(control: .flashLever, number: 13, name: "Flash lever",
                 shape: .rect(CGRect(x: 30, y: 7, width: 4, height: 5)), tag: CGPoint(x: 30, y: -1)),
        ]
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Reduce Motion: a steady highlight instead of the pulse.
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let phase = reduceMotion ? 1 : (sin(timeline.date.timeIntervalSinceReferenceDate * 3.5) + 1) / 2
                Canvas { ctx, size in draw(in: &ctx, size: size, pulse: phase) }
            }
            .aspectRatio((Self.maxX - Self.minX) / (Self.maxY - Self.minY), contentMode: .fit)
            .background(Theme.paper)
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(highlightName.map { "Sketch of the X-T50. Highlighted: \($0)" } ?? "Sketch of the X-T50")

            if showsLegend { legend }
        }
    }

    private var highlightName: String? {
        Self.parts.first { $0.control != nil && $0.control == highlight }?.name
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var legend: some View {
        // One column at accessibility text sizes, where two would truncate the names.
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading),
                                 count: typeSize.isAccessibilitySize ? 1 : 2),
                  spacing: 6) {
            ForEach(Self.parts, id: \.number) { part in
                let on = part.control != nil && part.control == highlight
                HStack(spacing: 6) {
                    Text(String(format: "%02d", part.number))
                        .font(Theme.mono(10, .bold))
                        .frame(width: 22, height: 16)
                        .foregroundStyle(on ? Theme.onSignal : Theme.ink)
                        .background(on ? Theme.signal : .clear)
                        .overlay(Rectangle().strokeBorder(on ? Theme.signal : Theme.rule, lineWidth: 1))
                    Text(part.name)
                        .font(Theme.mono(11, on ? .bold : .regular))
                        .foregroundStyle(on ? Theme.signalText : Theme.inkMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
    }

    // MARK: Sketching

    /// Deterministic jitter so the pencil lines don't shimmer while the highlight pulses.
    private struct Pencil {
        var state: UInt64 = 0x9E3779B97F4A7C15
        mutating func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(Double(state >> 33) / Double(1 << 31)) - 0.5
        }
    }

    private func draw(in ctx: inout GraphicsContext, size: CGSize, pulse: Double) {
        let s = size.width / (Self.maxX - Self.minX)
        func raw(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x - Self.minX) * s, y: (y - Self.minY) * s) }
        // The top view (everything above the rear view) is mirrored vertically: lens up, back of the camera down.
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { y < Self.rearY - 6 ? raw(x, Self.topMirror - y) : raw(x, y) }
        func screenRect(_ r: CGRect) -> CGRect {
            let a = p(r.minX, r.minY), b = p(r.maxX, r.maxY)
            return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        }
        var pencil = Pencil()
        let wobble: CGFloat = 0.9

        // Drafting grid: 5 mm minor, 25 mm major.
        var minor = Path(), major = Path()
        var gx = (Self.minX / 5).rounded(.up) * 5
        while gx <= Self.maxX {
            if Int(gx.rounded()) % 25 == 0 {
                major.move(to: raw(gx, Self.minY)); major.addLine(to: raw(gx, Self.maxY))
            } else {
                minor.move(to: raw(gx, Self.minY)); minor.addLine(to: raw(gx, Self.maxY))
            }
            gx += 5
        }
        var gy = (Self.minY / 5).rounded(.up) * 5
        while gy <= Self.maxY {
            if Int(gy.rounded()) % 25 == 0 {
                major.move(to: raw(Self.minX, gy)); major.addLine(to: raw(Self.maxX, gy))
            } else {
                minor.move(to: raw(Self.minX, gy)); minor.addLine(to: raw(Self.maxX, gy))
            }
            gy += 5
        }
        ctx.stroke(minor, with: .color(Theme.grid), lineWidth: 0.5)
        ctx.stroke(major, with: .color(Theme.grid), lineWidth: 1)

        // A pencil stroke: two passes, slightly bowed, overshooting both ends.
        func line(_ a: CGPoint, _ b: CGPoint, _ color: Color = Theme.ink, _ width: CGFloat = 1.2,
                  passes: Int = 2, overshoot: CGFloat = 2.2) {
            let dx = b.x - a.x, dy = b.y - a.y
            let len = max(hypot(dx, dy), 0.01)
            let ux = dx / len, uy = dy / len
            for pass in 0..<passes {
                let o = overshoot * (0.6 + pencil.next())
                let start = CGPoint(x: a.x - ux * o + pencil.next() * wobble, y: a.y - uy * o + pencil.next() * wobble)
                let end = CGPoint(x: b.x + ux * o + pencil.next() * wobble, y: b.y + uy * o + pencil.next() * wobble)
                let bow = CGPoint(x: (start.x + end.x) / 2 + pencil.next() * wobble * 2,
                                  y: (start.y + end.y) / 2 + pencil.next() * wobble * 2)
                var path = Path()
                path.move(to: start)
                path.addQuadCurve(to: end, control: bow)
                ctx.stroke(path, with: .color(color.opacity(pass == 0 ? 0.95 : 0.45)),
                           style: StrokeStyle(lineWidth: pass == 0 ? width : width * 0.6, lineCap: .round))
            }
        }
        func rect(_ r: CGRect, _ color: Color = Theme.ink, _ width: CGFloat = 1.2) {
            let a = p(r.minX, r.minY), b = p(r.maxX, r.minY), c = p(r.maxX, r.maxY), d = p(r.minX, r.maxY)
            line(a, b, color, width); line(b, c, color, width); line(c, d, color, width); line(d, a, color, width)
        }
        func circle(_ c: CGPoint, _ radius: CGFloat, _ color: Color = Theme.ink, _ width: CGFloat = 1.2,
                    passes: Int = 2) {
            let centre = p(c.x, c.y)
            for pass in 0..<passes {
                var path = Path()
                let start = pencil.next() * 6
                let steps = 30
                for i in 0...(steps + 2) {
                    let a = start + CGFloat(i) / CGFloat(steps) * 2 * .pi
                    let rr = radius * s + pencil.next() * wobble * 1.4 + (pass == 1 ? 0.7 : 0)
                    let pt = CGPoint(x: centre.x + cos(a) * rr, y: centre.y + sin(a) * rr)
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                ctx.stroke(path, with: .color(color.opacity(pass == 0 ? 0.95 : 0.45)),
                           style: StrokeStyle(lineWidth: pass == 0 ? width : width * 0.6, lineJoin: .round))
            }
        }
        func hatch(from a: CGPoint, to b: CGPoint, count: Int, slant: CGFloat = 3) {
            for i in 0..<count {
                let t = CGFloat(i) / CGFloat(max(count - 1, 1))
                let x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t
                line(p(x, y), p(x + slant, y - slant), Theme.ink.opacity(0.55), 0.6, passes: 1, overshoot: 0)
            }
        }
        func label(_ text: String, at point: CGPoint, size: CGFloat = 7.5, color: Color = Theme.inkMuted,
                   anchor: UnitPoint = .center) {
            ctx.draw(Text(text).font(Theme.mono(size, .medium)).foregroundColor(color), at: point, anchor: anchor)
        }
        let cons = Theme.construction

        // ---------- TOP VIEW ----------
        label("TOP", at: p(-10, 7), color: cons, anchor: .leading)
        line(p(-10, 25), p(134, 25), cons, 0.6, passes: 1, overshoot: 0)          // dial centre line
        line(p(52, -4), p(52, 90), cons, 0.6, passes: 1, overshoot: 0)            // optical axis
        circle(CGPoint(x: 86, y: 25), 15, cons, 0.6, passes: 1)                   // construction circle
        rect(CGRect(x: 0, y: 10, width: 123.8, height: 33))                       // body
        rect(CGRect(x: 35, y: 5, width: 34, height: 10))                          // EVF hump
        rect(CGRect(x: 43, y: 15, width: 18, height: 12), Theme.ink, 0.7)         // hot shoe
        label("HOT SHOE", at: p(52, 21), size: 5.5)
        rect(CGRect(x: 84, y: 40, width: 39.8, height: 9))                        // grip
        rect(CGRect(x: 29, y: 43, width: 46, height: 4))                          // mount
        rect(CGRect(x: 32, y: 47, width: 40, height: 34))                         // lens
        for i in 0..<9 {                                                          // zoom ring knurl
            let x = 34 + CGFloat(i) * 4.3
            line(p(x, 70), p(x + 2.4, 79), Theme.ink.opacity(0.7), 0.6, passes: 1, overshoot: 0.5)
        }
        hatch(from: CGPoint(x: 2, y: 44), to: CGPoint(x: 26, y: 44), count: 9, slant: -3)  // shadow in front of body
        let dimY: CGFloat = 92
        line(p(0, 45), p(0, dimY + 3), cons, 0.6, passes: 1, overshoot: 0)
        line(p(123.8, 51), p(123.8, dimY + 3), cons, 0.6, passes: 1, overshoot: 0)
        dimension(&ctx, from: p(0, dimY), to: p(123.8, dimY), text: "123.8", scale: s)

        // ---------- REAR VIEW ----------
        let r = Self.rearY
        label("REAR", at: p(-10, r + 18), color: cons, anchor: .leading)
        line(p(-10, r + 53), p(134, r + 53), cons, 0.6, passes: 1, overshoot: 0)
        line(p(34, r + 14), p(38, r)); line(p(38, r), p(66, r)); line(p(66, r), p(70, r + 14))
        rect(CGRect(x: 0, y: r + 14, width: 123.8, height: 70))                   // body
        rect(CGRect(x: 42, y: r + 3, width: 20, height: 12))                      // EVF
        label("EVF", at: p(52, r + 9), size: 6)
        rect(CGRect(x: 10, y: r + 28, width: 76, height: 50))                     // LCD
        rect(CGRect(x: 13, y: r + 31, width: 70, height: 44), Theme.ink, 0.6)
        label("LCD 3.0\"", at: p(48, r + 53), size: 6.5)
        circle(CGPoint(x: 107, y: r + 41), 13, cons, 0.6, passes: 1)              // thumb rest
        rect(CGRect(x: 10, y: r + 10, width: 20, height: 4), Theme.ink, 0.8)      // dials edge-on
        rect(CGRect(x: 75, y: r + 9, width: 22, height: 5), Theme.ink, 0.8)
        rect(CGRect(x: 102, y: r + 10, width: 16, height: 4), Theme.ink, 0.8)
        hatch(from: CGPoint(x: 2, y: r + 86), to: CGPoint(x: 120, y: r + 86), count: 30)
        let dimX: CGFloat = -6
        line(p(36, r), p(dimX - 3, r), cons, 0.6, passes: 1, overshoot: 0)
        line(p(0, r + 84), p(dimX - 3, r + 84), cons, 0.6, passes: 1, overshoot: 0)
        dimension(&ctx, from: p(dimX, r), to: p(dimX, r + 84), text: "84.0", scale: s)

        // Title block
        let tb = CGRect(x: 54, y: r + 89, width: 80, height: 8)
        ctx.stroke(Path(CGRect(origin: p(tb.minX, tb.minY), size: CGSize(width: tb.width * s, height: tb.height * s))),
                   with: .color(Theme.ink), lineWidth: 1)
        label("X-T50 / CONTROL REF / NTS / MM", at: p(tb.midX, tb.midY), size: 6, color: Theme.ink)

        // ---------- PARTS + TAGS ----------
        for part in Self.parts {
            let on = part.control != nil && part.control == highlight
            let anchor: CGPoint
            switch part.shape {
            case let .circle(c, radius):
                anchor = c
                if on {
                    let rr = radius * s
                    let pc = p(c.x, c.y)
                    ctx.fill(Path(ellipseIn: CGRect(x: pc.x - rr, y: pc.y - rr, width: rr * 2, height: rr * 2)),
                             with: .color(Theme.signal.opacity(0.18 + 0.2 * pulse)))
                    circle(c, radius, Theme.signal, 2.4)
                } else {
                    circle(c, radius)
                }
                if radius > 6 {   // index mark and knurl ticks on dials
                    line(p(c.x, c.y - radius + 1.5), p(c.x, c.y - radius * 0.45), on ? Theme.signal : Theme.ink, 1.3,
                         passes: 1, overshoot: 0)
                    for i in 0..<12 {
                        let a = CGFloat(i) / 12 * 2 * .pi
                        line(p(c.x + cos(a) * (radius - 1.6), c.y + sin(a) * (radius - 1.6)),
                             p(c.x + cos(a) * radius, c.y + sin(a) * radius),
                             (on ? Theme.signal : Theme.ink).opacity(0.6), 0.6, passes: 1, overshoot: 0)
                    }
                }
            case let .rect(rr):
                anchor = CGPoint(x: rr.midX, y: rr.midY)
                if on {
                    ctx.fill(Path(screenRect(rr)),
                             with: .color(Theme.signal.opacity(0.18 + 0.2 * pulse)))
                    rect(rr, Theme.signal, 2.4)
                } else {
                    rect(rr)
                }
            }

            // Leader and square tag
            let color = on ? Theme.signal : Theme.construction
            let t = part.tag
            line(p(t.x, t.y), p(anchor.x, anchor.y), color, on ? 1.2 : 0.7, passes: 1, overshoot: 0)
            let dot = p(anchor.x, anchor.y)
            ctx.fill(Path(ellipseIn: CGRect(x: dot.x - 1.6, y: dot.y - 1.6, width: 3.2, height: 3.2)), with: .color(color))
            let tagSize = CGSize(width: 9 * s, height: 6 * s)
            let tagRect = CGRect(x: p(t.x, t.y).x - tagSize.width / 2, y: p(t.x, t.y).y - tagSize.height / 2,
                                 width: tagSize.width, height: tagSize.height)
            ctx.fill(Path(tagRect), with: .color(on ? Theme.signal : Theme.paper))
            ctx.stroke(Path(tagRect), with: .color(on ? Theme.signal : Theme.ink), lineWidth: 1)
            ctx.draw(Text(String(format: "%02d", part.number)).font(Theme.mono(7.5, .bold))
                        .foregroundColor(on ? Theme.onSignal : Theme.ink),
                     at: p(t.x, t.y), anchor: .center)
        }
    }

    private func dimension(_ ctx: inout GraphicsContext, from a: CGPoint, to b: CGPoint, text: String, scale: CGFloat) {
        let color = Theme.construction
        ctx.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: .color(color), lineWidth: 0.7)
        let angle = atan2(b.y - a.y, b.x - a.x)
        for (point, dir) in [(a, angle), (b, angle + .pi)] {
            var arrow = Path()
            let l: CGFloat = 2.4 * scale
            arrow.move(to: point)
            arrow.addLine(to: CGPoint(x: point.x + cos(dir + 0.3) * l, y: point.y + sin(dir + 0.3) * l))
            arrow.addLine(to: CGPoint(x: point.x + cos(dir - 0.3) * l, y: point.y + sin(dir - 0.3) * l))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(color))
        }
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        ctx.drawLayer { layer in
            layer.translateBy(x: mid.x, y: mid.y)
            if abs(b.x - a.x) < abs(b.y - a.y) { layer.rotate(by: .degrees(-90)) }
            let resolved = layer.resolve(Text(text).font(Theme.mono(8, .medium)).foregroundColor(color))
            let sz = resolved.measure(in: CGSize(width: 200, height: 50))
            layer.fill(Path(CGRect(x: -sz.width / 2 - 2, y: -sz.height / 2, width: sz.width + 4, height: sz.height)),
                       with: .color(Theme.paper))
            layer.draw(resolved, at: .zero, anchor: .center)
        }
    }
}
