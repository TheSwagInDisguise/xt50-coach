import SwiftUI

/// Illustrated stand-in for the camera feed, used in the Simulator and for screenshots.
struct DemoSceneView: View {
    let shot: ShotType

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let astro = shot == .astro
            let dark = shot == .night || shot == .lowLight || astro

            let sky = astro
                ? Gradient(colors: [Color(red: 0.0, green: 0.01, blue: 0.05), Color(red: 0.04, green: 0.06, blue: 0.16)])
                : dark
                ? Gradient(colors: [Color(red: 0.02, green: 0.03, blue: 0.12), Color(red: 0.18, green: 0.13, blue: 0.32)])
                : Gradient(colors: [Color(red: 0.33, green: 0.58, blue: 0.93), Color(red: 0.98, green: 0.82, blue: 0.62)])
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

            if astro {
                // Milky Way: a soft diagonal band of glow and dense faint stars.
                var band = ctx
                band.addFilter(.blur(radius: w * 0.08))
                var path = Path()
                path.move(to: CGPoint(x: w * 0.05, y: h * 0.62))
                path.addLine(to: CGPoint(x: w * 0.95, y: h * 0.02))
                band.stroke(path, with: .color(Color(red: 0.75, green: 0.72, blue: 0.95).opacity(0.45)), lineWidth: w * 0.22)
                band.stroke(path, with: .color(Color(red: 1, green: 0.9, blue: 0.8).opacity(0.35)), lineWidth: w * 0.07)
                for i in 0..<260 {
                    let x = CGFloat((i * 7919) % 1000) / 1000 * w
                    let y = CGFloat((i * 104729) % 1000) / 1000 * h * 0.72
                    let r: CGFloat = i % 23 == 0 ? 1.7 : (i % 5 == 0 ? 1.1 : 0.6)
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                             with: .color(.white.opacity(i % 3 == 0 ? 0.95 : 0.6)))
                }
            } else if dark {
                for i in 0..<45 {
                    let x = CGFloat((i * 73) % 100) / 100 * w
                    let y = CGFloat((i * 37) % 55) / 100 * h
                    let r: CGFloat = i % 5 == 0 ? 1.6 : 1
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.85)))
                }
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.72, y: h * 0.16, width: w * 0.18, height: w * 0.18)),
                         with: .color(Color(red: 0.98, green: 0.95, blue: 0.82)))
            } else {
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.68, y: h * 0.17, width: w * 0.2, height: w * 0.2)),
                         with: .color(Color(red: 1, green: 0.93, blue: 0.6)))
            }

            // Far mountains
            var far = Path()
            far.move(to: CGPoint(x: 0, y: h * 0.70))
            far.addLine(to: CGPoint(x: w * 0.18, y: h * 0.42))
            far.addLine(to: CGPoint(x: w * 0.32, y: h * 0.58))
            far.addLine(to: CGPoint(x: w * 0.52, y: h * 0.33))
            far.addLine(to: CGPoint(x: w * 0.70, y: h * 0.56))
            far.addLine(to: CGPoint(x: w * 0.85, y: h * 0.45))
            far.addLine(to: CGPoint(x: w, y: h * 0.62))
            far.addLine(to: CGPoint(x: w, y: h))
            far.addLine(to: CGPoint(x: 0, y: h))
            far.closeSubpath()
            ctx.fill(far, with: .color(astro ? Color(white: 0.03) : dark ? Color(white: 0.10) : Color(red: 0.36, green: 0.45, blue: 0.58)))

            // Near hills
            var near = Path()
            near.move(to: CGPoint(x: 0, y: h * 0.82))
            near.addQuadCurve(to: CGPoint(x: w * 0.55, y: h * 0.78), control: CGPoint(x: w * 0.25, y: h * 0.68))
            near.addQuadCurve(to: CGPoint(x: w, y: h * 0.74), control: CGPoint(x: w * 0.8, y: h * 0.86))
            near.addLine(to: CGPoint(x: w, y: h))
            near.addLine(to: CGPoint(x: 0, y: h))
            near.closeSubpath()
            ctx.fill(near, with: .color(astro ? .black : dark ? Color(white: 0.05) : Color(red: 0.22, green: 0.42, blue: 0.25)))

            switch shot {
            case .portrait:
                let skin = Color(red: 0.85, green: 0.64, blue: 0.5)
                let shirt = Color(red: 0.2, green: 0.25, blue: 0.4)
                ctx.fill(Path(roundedRect: CGRect(x: w * 0.32, y: h * 0.66, width: w * 0.36, height: h * 0.5),
                              cornerRadius: w * 0.12), with: .color(shirt))
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.5 - h * 0.15, y: h * 0.26, width: h * 0.30, height: h * 0.38)),
                         with: .color(skin))
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.5 - h * 0.16, y: h * 0.22, width: h * 0.32, height: h * 0.18)),
                         with: .color(Color(red: 0.25, green: 0.16, blue: 0.1)))
            case .action:
                for i in 0..<4 {
                    let y = h * (0.52 + CGFloat(i) * 0.04)
                    var streak = Path()
                    streak.move(to: CGPoint(x: w * 0.2, y: y))
                    streak.addLine(to: CGPoint(x: w * 0.5, y: y))
                    ctx.stroke(streak, with: .color(.white.opacity(0.6)), lineWidth: 3)
                }
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.5, y: h * 0.46, width: h * 0.2, height: h * 0.2)),
                         with: .color(Color(red: 0.95, green: 0.5, blue: 0.1)))
            case .everyday, .lowLight:
                let widths: [CGFloat] = [0.14, 0.1, 0.18, 0.12, 0.16, 0.12, 0.18]
                let heights: [CGFloat] = [0.45, 0.6, 0.38, 0.7, 0.5, 0.42, 0.55]
                var x: CGFloat = 0
                for (bw, bh) in zip(widths, heights) {
                    let rect = CGRect(x: x * w, y: h * (1 - bh), width: bw * w - 3, height: bh * h)
                    ctx.fill(Path(rect), with: .color(dark ? Color(white: 0.14) : Color(red: 0.55, green: 0.5, blue: 0.48)))
                    for row in stride(from: rect.minY + 10, to: rect.maxY - 8, by: 16) {
                        for col in stride(from: rect.minX + 6, to: rect.maxX - 8, by: 14) {
                            let lit = dark && (Int(row + col) % 3 != 0)
                            ctx.fill(Path(CGRect(x: col, y: row, width: 6, height: 8)),
                                     with: .color(lit ? Color(red: 1, green: 0.85, blue: 0.45) : Color.black.opacity(0.25)))
                        }
                    }
                    x += bw
                }
            case .landscape, .night, .astro:
                break
            }
        }
    }
}
