import SwiftUI

/// Engineering-style reference drawing of the X-T50 (top and rear views) with numbered callouts.
/// Positions are approximate and the drawing is not to scale; overall dimensions are in millimetres.
struct CameraDiagram: View {
    let highlight: CameraControl?

    // Drawing space in millimetres. Top view: back edge at y≈10, lens toward +y. Rear view starts at y = 100.
    private static let minX: CGFloat = -10
    private static let maxX: CGFloat = 134
    private static let minY: CGFloat = -6
    private static let maxY: CGFloat = 202
    private static let rearY: CGFloat = 104

    private enum Shape {
        case circle(CGPoint, CGFloat)
        case rect(CGRect, CGFloat)
    }

    private struct Part {
        let control: CameraControl?
        let number: Int
        let name: String
        let shape: Shape
        let balloon: CGPoint
    }

    private static let parts: [Part] = {
        let r = rearY
        return [
            Part(control: .filmSimDial, number: 1, name: "Film simulation dial",
                 shape: .circle(CGPoint(x: 20, y: 25), 10), balloon: CGPoint(x: 6, y: 0)),
            Part(control: .shutterDial, number: 2, name: "Shutter speed dial",
                 shape: .circle(CGPoint(x: 86, y: 25), 11), balloon: CGPoint(x: 80, y: 0)),
            Part(control: .expCompDial, number: 3, name: "Exposure comp. dial",
                 shape: .circle(CGPoint(x: 110, y: 22), 8), balloon: CGPoint(x: 120, y: 0)),
            Part(control: .shutterButton, number: 4, name: "Shutter button",
                 shape: .circle(CGPoint(x: 101, y: 37), 4), balloon: CGPoint(x: 122, y: 58)),
            Part(control: .frontDial, number: 5, name: "Front command dial",
                 shape: .rect(CGRect(x: 87, y: 46, width: 11, height: 3.5), 1), balloon: CGPoint(x: 96, y: 66)),
            Part(control: .apertureRing, number: 6, name: "Aperture ring (lens)",
                 shape: .rect(CGRect(x: 31, y: 58, width: 42, height: 9), 2), balloon: CGPoint(x: 12, y: 66)),
            Part(control: .rearDial, number: 7, name: "Rear command dial",
                 shape: .rect(CGRect(x: 106, y: r + 15, width: 13, height: 4), 1.5), balloon: CGPoint(x: 96, y: r + 4)),
            Part(control: .qButton, number: 8, name: "Q button (ISO, metering)",
                 shape: .circle(CGPoint(x: 114, y: r + 40), 3.5), balloon: CGPoint(x: 130, y: r + 32)),
            Part(control: nil, number: 9, name: "Focus lever",
                 shape: .circle(CGPoint(x: 101, y: r + 52), 3), balloon: CGPoint(x: 130, y: r + 52)),
            Part(control: .menuButton, number: 10, name: "MENU/OK",
                 shape: .circle(CGPoint(x: 107, y: r + 67), 4.5), balloon: CGPoint(x: 130, y: r + 72)),
            Part(control: .autoLever, number: 11, name: "Auto mode lever",
                 shape: .rect(CGRect(x: 70, y: 31, width: 6, height: 3.5), 1), balloon: CGPoint(x: 80, y: 58)),
            Part(control: .focusSelector, number: 12, name: "Focus mode selector",
                 shape: .rect(CGRect(x: 17, y: 43, width: 8, height: 3), 1), balloon: CGPoint(x: 7, y: 53)),
        ]
    }()

    private static let ink = Color.white.opacity(0.88)
    private static let faint = Color.white.opacity(0.35)
    private static let paper = Color(red: 0.06, green: 0.19, blue: 0.34)
    private static let accent = Color.orange

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let phase = (sin(timeline.date.timeIntervalSinceReferenceDate * 4) + 1) / 2
                Canvas { ctx, size in draw(in: &ctx, size: size, pulse: phase) }
            }
            .aspectRatio((Self.maxX - Self.minX) / (Self.maxY - Self.minY), contentMode: .fit)
            .background(Self.paper, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.15)))
            .accessibilityLabel("Reference drawing of the X-T50 with the current control highlighted")

            legend
        }
    }

    private var legend: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                  spacing: 6) {
            ForEach(Self.parts, id: \.number) { part in
                let on = part.control != nil && part.control == highlight
                HStack(spacing: 6) {
                    Text("\(part.number)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .frame(width: 18, height: 18)
                        .background(on ? Color.orange : Color.secondary.opacity(0.2), in: Circle())
                        .foregroundStyle(on ? Color.white : Color.primary)
                    Text(part.name)
                        .font(.system(size: 11, weight: on ? .semibold : .regular, design: .monospaced))
                        .foregroundStyle(on ? Color.orange : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    // MARK: Drawing

    private func draw(in ctx: inout GraphicsContext, size: CGSize, pulse: Double) {
        let s = size.width / (Self.maxX - Self.minX)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x - Self.minX) * s, y: (y - Self.minY) * s) }
        func rect(_ r: CGRect) -> CGRect {
            CGRect(origin: p(r.minX, r.minY), size: CGSize(width: r.width * s, height: r.height * s))
        }
        let line = StrokeStyle(lineWidth: 1.1)
        let thin = StrokeStyle(lineWidth: 0.6)
        let dashed = StrokeStyle(lineWidth: 0.6, dash: [6, 3, 1.5, 3])

        // Grid
        var grid = Path()
        var gx = Self.minX
        while gx <= Self.maxX { grid.move(to: p(gx, Self.minY)); grid.addLine(to: p(gx, Self.maxY)); gx += 5 }
        var gy = Self.minY
        while gy <= Self.maxY { grid.move(to: p(Self.minX, gy)); grid.addLine(to: p(Self.maxX, gy)); gy += 5 }
        ctx.stroke(grid, with: .color(.white.opacity(0.05)), style: thin)

        func stroke(_ path: Path, _ style: StrokeStyle = line, _ color: Color = Self.ink) {
            ctx.stroke(path, with: .color(color), style: style)
        }
        func label(_ text: String, at point: CGPoint, size: CGFloat = 8, color: Color = Self.ink,
                   anchor: UnitPoint = .center) {
            ctx.draw(Text(text).font(.system(size: size, weight: .medium, design: .monospaced)).foregroundColor(color),
                     at: point, anchor: anchor)
        }

        // ---------- TOP VIEW ----------
        label("TOP", at: p(-8, 8), size: 7, color: Self.faint, anchor: .leading)
        // Body, viewfinder hump, grip, lens
        stroke(Path(roundedRect: rect(CGRect(x: 0, y: 10, width: 123.8, height: 33)), cornerRadius: 3 * s))
        stroke(Path(roundedRect: rect(CGRect(x: 35, y: 5, width: 34, height: 10)), cornerRadius: 2 * s))
        stroke(Path(roundedRect: rect(CGRect(x: 43, y: 15, width: 18, height: 12)), cornerRadius: 1 * s), thin)
        label("HOT SHOE", at: p(52, 21), size: 5, color: Self.faint)
        stroke(Path(roundedRect: rect(CGRect(x: 84, y: 40, width: 39.8, height: 9)), cornerRadius: 4 * s))
        stroke(Path(rect(CGRect(x: 29, y: 43, width: 46, height: 4))))
        stroke(Path(roundedRect: rect(CGRect(x: 32, y: 47, width: 40, height: 34)), cornerRadius: 2.5 * s))
        for y in stride(from: CGFloat(70), through: 79, by: 1.5) {   // zoom ring knurling
            stroke(Path { $0.move(to: p(33, y)); $0.addLine(to: p(71, y)) }, thin, Self.faint)
        }
        // Optical axis centre line
        stroke(Path { $0.move(to: p(52, 2)); $0.addLine(to: p(52, 88)) }, dashed, Self.faint)

        // Width dimension
        let dimY: CGFloat = 92
        stroke(Path { $0.move(to: p(0, 44)); $0.addLine(to: p(0, dimY + 2)) }, thin, Self.faint)
        stroke(Path { $0.move(to: p(123.8, 50)); $0.addLine(to: p(123.8, dimY + 2)) }, thin, Self.faint)
        dimension(&ctx, from: p(0, dimY), to: p(123.8, dimY), text: "123.8", scale: s)

        // ---------- REAR VIEW ----------
        let r = Self.rearY
        label("REAR", at: p(-8, r + 18), size: 7, color: Self.faint, anchor: .leading)
        var hump = Path()
        hump.move(to: p(34, r + 14)); hump.addLine(to: p(38, r)); hump.addLine(to: p(66, r)); hump.addLine(to: p(70, r + 14))
        stroke(hump)
        stroke(Path(roundedRect: rect(CGRect(x: 0, y: r + 14, width: 123.8, height: 70)), cornerRadius: 4 * s))
        stroke(Path(roundedRect: rect(CGRect(x: 42, y: r + 3, width: 20, height: 12)), cornerRadius: 3 * s))
        label("EVF", at: p(52, r + 9), size: 5.5, color: Self.faint)
        stroke(Path(roundedRect: rect(CGRect(x: 10, y: r + 28, width: 76, height: 50)), cornerRadius: 2 * s))
        stroke(Path(rect(CGRect(x: 13, y: r + 31, width: 70, height: 44))), thin, Self.faint)
        label("LCD 3.0\"", at: p(48, r + 53), size: 6, color: Self.faint)
        stroke(Path(roundedRect: rect(CGRect(x: 94, y: r + 26, width: 26, height: 30)), cornerRadius: 6 * s),
               dashed, Self.faint)   // thumb rest
        // Top dials seen edge-on
        stroke(Path(rect(CGRect(x: 10, y: r + 10, width: 20, height: 4))), thin)
        stroke(Path(rect(CGRect(x: 75, y: r + 9, width: 22, height: 5))), thin)
        stroke(Path(rect(CGRect(x: 102, y: r + 10, width: 16, height: 4))), thin)

        // Height dimension
        let dimX: CGFloat = -5
        stroke(Path { $0.move(to: p(36, r)); $0.addLine(to: p(dimX - 2, r)) }, thin, Self.faint)
        stroke(Path { $0.move(to: p(0, r + 84)); $0.addLine(to: p(dimX - 2, r + 84)) }, thin, Self.faint)
        dimension(&ctx, from: p(dimX, r), to: p(dimX, r + 84), text: "84.0", scale: s)

        // Title block
        let tb = CGRect(x: 60, y: r + 87, width: 72, height: 8)
        stroke(Path(rect(tb)), thin, Self.faint)
        label("X-T50 · CONTROL REF · NTS · MM", at: p(tb.midX, tb.midY), size: 5.5, color: Self.faint)

        // ---------- PARTS + CALLOUTS ----------
        for part in Self.parts {
            let on = part.control != nil && part.control == highlight
            let color = on ? Self.accent : Self.ink
            let path: Path
            let anchor: CGPoint
            switch part.shape {
            case let .circle(c, radius):
                path = Path(ellipseIn: rect(CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)))
                anchor = c
                if radius > 6 {   // knurled edge + index mark for dials
                    for i in 0..<36 {
                        let a = Double(i) / 36 * 2 * .pi
                        let inner = radius - 1.2
                        stroke(Path {
                            $0.move(to: p(c.x + CGFloat(cos(a)) * inner, c.y + CGFloat(sin(a)) * inner))
                            $0.addLine(to: p(c.x + CGFloat(cos(a)) * radius, c.y + CGFloat(sin(a)) * radius))
                        }, thin, on ? Self.accent : Self.faint)
                    }
                    stroke(Path { $0.move(to: p(c.x, c.y - radius + 1.5)); $0.addLine(to: p(c.x, c.y - radius * 0.45)) },
                           line, color)
                }
            case let .rect(rr, corner):
                path = Path(roundedRect: rect(rr), cornerRadius: corner * s)
                anchor = CGPoint(x: rr.midX, y: rr.midY)
                for x in stride(from: rr.minX + 1.5, to: rr.maxX, by: 1.5) {
                    stroke(Path { $0.move(to: p(x, rr.minY + 0.5)); $0.addLine(to: p(x, rr.maxY - 0.5)) }, thin,
                           on ? Self.accent : Self.faint)
                }
            }
            if on {
                ctx.fill(path, with: .color(Self.accent.opacity(0.25 + 0.25 * pulse)))
                var glow = ctx
                glow.addFilter(.shadow(color: Self.accent.opacity(0.9), radius: 4 + 4 * pulse))
                glow.stroke(path, with: .color(Self.accent), style: StrokeStyle(lineWidth: 2))
            } else {
                stroke(path, line, color)
            }

            // Leader line and numbered balloon
            let balloonRadius: CGFloat = 3.4
            let b = part.balloon
            let dx = anchor.x - b.x, dy = anchor.y - b.y
            let len = max(sqrt(dx * dx + dy * dy), 0.01)
            let start = CGPoint(x: b.x + dx / len * balloonRadius, y: b.y + dy / len * balloonRadius)
            stroke(Path { $0.move(to: p(start.x, start.y)); $0.addLine(to: p(anchor.x, anchor.y)) }, thin,
                   on ? Self.accent : Self.faint)
            ctx.fill(Path(ellipseIn: CGRect(x: p(anchor.x, anchor.y).x - 1.5, y: p(anchor.x, anchor.y).y - 1.5,
                                            width: 3, height: 3)),
                     with: .color(on ? Self.accent : Self.faint))
            let bRect = rect(CGRect(x: b.x - balloonRadius, y: b.y - balloonRadius,
                                    width: balloonRadius * 2, height: balloonRadius * 2))
            ctx.fill(Path(ellipseIn: bRect), with: .color(on ? Self.accent : Self.paper))
            stroke(Path(ellipseIn: bRect), thin, on ? Self.accent : Self.ink)
            label("\(part.number)", at: p(b.x, b.y), size: 7.5, color: on ? .white : Self.ink)
        }
    }

    private func dimension(_ ctx: inout GraphicsContext, from a: CGPoint, to b: CGPoint, text: String, scale: CGFloat) {
        let color = Self.faint
        ctx.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: .color(color), lineWidth: 0.6)
        let angle = atan2(b.y - a.y, b.x - a.x)
        for (point, dir) in [(a, angle), (b, angle + .pi)] {
            var arrow = Path()
            let l: CGFloat = 2.2 * scale
            arrow.move(to: point)
            arrow.addLine(to: CGPoint(x: point.x + cos(dir + 0.35) * l, y: point.y + sin(dir + 0.35) * l))
            arrow.addLine(to: CGPoint(x: point.x + cos(dir - 0.35) * l, y: point.y + sin(dir - 0.35) * l))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(color))
        }
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        ctx.drawLayer { layer in
            layer.translateBy(x: mid.x, y: mid.y)
            if abs(b.x - a.x) < abs(b.y - a.y) { layer.rotate(by: .degrees(-90)) }
            let resolved = layer.resolve(Text(text).font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.7)))
            let sz = resolved.measure(in: CGSize(width: 200, height: 50))
            layer.fill(Path(CGRect(x: -sz.width / 2 - 2, y: -sz.height / 2, width: sz.width + 4, height: sz.height)),
                       with: .color(Self.paper))
            layer.draw(resolved, at: .zero, anchor: .center)
        }
    }
}
