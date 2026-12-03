import Foundation

// MARK: - Standard 1/3-stop scales used by the X-T50

enum Scales {
    static let apertures: [Double] = [1.0, 1.1, 1.2, 1.4, 1.6, 1.8, 2.0, 2.2, 2.5, 2.8, 3.2, 3.5, 4.0, 4.5, 5.0, 5.6,
                                      6.3, 7.1, 8.0, 9.0, 10, 11, 13, 14, 16, 18, 20, 22]

    static let isos: [Int] = [125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200,
                              4000, 5000, 6400, 8000, 10000, 12800]

    private static let longShutters: [Double] = [30, 25, 20, 15, 13, 10, 8, 6, 5, 4, 3, 2.5, 2, 1.6, 1.3, 1, 0.8, 0.6]
    private static let shutterDenominators: [Double] = [2, 2.5, 3, 4, 5, 6, 8, 10, 13, 15, 20, 25, 30, 40, 50, 60,
                                                        80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000,
                                                        1250, 1600, 2000, 2500, 3200, 4000]
    private static let dialDenominators: [Double] = [1, 2, 4, 8, 15, 30, 60, 125, 250, 500, 1000, 2000, 4000]

    /// Shutter speeds in seconds, longest first.
    static let shutters: [Double] = longShutters + shutterDenominators.map { 1.0 / $0 }

    /// Full-stop positions printed on the shutter speed dial.
    static let dialShutters: [Double] = dialDenominators.map { 1.0 / $0 }

    static func nearest(_ value: Double, in list: [Double]) -> Double {
        list.min(by: { abs(log2($0 / value)) < abs(log2($1 / value)) }) ?? value
    }

    static func nearestISO(_ value: Double) -> Int {
        isos.min(by: { abs(log2(Double($0) / value)) < abs(log2(Double($1) / value)) }) ?? 125
    }

    static func shutterLabel(_ t: Double) -> String {
        if t >= 1 {
            return t == t.rounded() ? "\(Int(t))s" : String(format: "%.1fs", t)
        }
        if t > 0.55 { return String(format: "%.1fs", t) }
        return "1/\(Int((1 / t).rounded()))"
    }

    static func apertureLabel(_ n: Double) -> String {
        if n >= 10 || n == n.rounded() { return "f/\(Int(n.rounded()))" }
        return String(format: "f/%.1f", n)
    }
}

// MARK: - Lenses

struct Lens: Identifiable, Hashable {
    let id: String
    let name: String
    /// Widest aperture (at the wide end for zooms).
    let widest: Double
    /// Longest focal length in mm, used for the hand-holding rule.
    let focal: Double
    /// Fujifilm "R" lenses have an aperture ring; XC lenses use the front command dial.
    let hasRing: Bool

    var isZoom: Bool { name.contains("-") }

    static let all: [Lens] = [
        Lens(id: "xf1650", name: "XF 16-50mm f/2.8-4.8 R LM WR (kit)", widest: 2.8, focal: 50, hasRing: true),
        Lens(id: "xc1545", name: "XC 15-45mm f/3.5-5.6 OIS PZ", widest: 3.5, focal: 45, hasRing: false),
        Lens(id: "xf1855", name: "XF 18-55mm f/2.8-4 R LM OIS", widest: 2.8, focal: 55, hasRing: true),
        Lens(id: "xf23", name: "XF 23mm f/2 R WR", widest: 2.0, focal: 23, hasRing: true),
        Lens(id: "xf27", name: "XF 27mm f/2.8 R WR", widest: 2.8, focal: 27, hasRing: true),
        Lens(id: "xf35", name: "XF 35mm f/1.4 R", widest: 1.4, focal: 35, hasRing: true),
        Lens(id: "xf35f2", name: "XF 35mm f/2 R WR", widest: 2.0, focal: 35, hasRing: true),
        Lens(id: "xc35", name: "XC 35mm f/2", widest: 2.0, focal: 35, hasRing: false),
        Lens(id: "xf56", name: "XF 56mm f/1.2 R", widest: 1.2, focal: 56, hasRing: true),
        Lens(id: "xf70300", name: "XF 70-300mm f/4-5.6 R LM OIS WR", widest: 4.0, focal: 300, hasRing: true),
    ]
}

// MARK: - What you're shooting

enum ShotType: String, CaseIterable, Identifiable {
    case portrait, landscape, action, everyday, lowLight, night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .portrait: return "Portrait"
        case .landscape: return "Landscape"
        case .action: return "Action"
        case .everyday: return "Everyday"
        case .lowLight: return "Low light"
        case .night: return "Night (tripod)"
        }
    }

    var icon: String {
        switch self {
        case .portrait: return "person.crop.circle"
        case .landscape: return "mountain.2"
        case .action: return "figure.run"
        case .everyday: return "building.2"
        case .lowLight: return "moon"
        case .night: return "moon.stars"
        }
    }

    var filmSim: (name: String, why: String) {
        switch self {
        case .portrait: return ("Astia", "Soft, flattering skin tones.")
        case .landscape: return ("Velvia", "Punchy, saturated colours for skies and foliage.")
        case .action: return ("Provia", "Neutral and accurate — a safe all-rounder.")
        case .everyday: return ("Classic Chrome", "Muted, documentary look that suits street scenes.")
        case .lowLight: return ("Classic Neg.", "Moody contrast that flatters dim, mixed light.")
        case .night: return ("Provia", "Neutral colours so city lights stay true.")
        }
    }
}

// MARK: - Engine

struct Recommendation: Equatable {
    var aperture: Double
    var shutter: Double
    var iso: Int
    var priority: String
    var reasoning: String
    var warnings: [String]
    /// Stops brighter (+) or darker (-) than the meter, deliberately (from Claude's advice).
    var meterBias: Double = 0
    /// Suggested metering mode, if not the default multi-segment.
    var metering: String? = nil
}

enum ExposureEngine {
    static let baseISO = 125.0
    static let maxISO = 12800.0
    static let fastest = 1.0 / 4000
    static let longest = 30.0

    /// Shutter time that correctly exposes a scene of `ev` (EV at ISO 100).
    static func time(n: Double, iso: Double, ev: Double) -> Double { n * n / pow(2, ev + log2(iso / 100)) }
    static func aperture(t: Double, iso: Double, ev: Double) -> Double { sqrt(t * pow(2, ev + log2(iso / 100))) }
    static func iso(n: Double, t: Double, ev: Double) -> Double { 100 * n * n / (t * pow(2, ev)) }

    static func recommend(ev: Double, shot: ShotType, lens: Lens) -> Recommendation {
        // X-T50 has IBIS, so 1/(equivalent focal length) is a comfortable hand-holding limit.
        let handheld = 1.0 / (lens.focal * 1.5)
        var warnings: [String] = []
        var n: Double, t: Double, s: Double
        let priority: String
        let apertureWhy: String

        switch shot {
        case .portrait:
            (n, t, s) = aperturePriority(target: max(lens.widest, 2.0), slowest: min(1.0 / 125, handheld),
                                         ev: ev, lens: lens, warnings: &warnings)
            priority = "Aperture first — wide open for a soft, blurred background"
            apertureWhy = "A wide aperture gives shallow depth of field so your subject pops."
        case .landscape:
            (n, t, s) = aperturePriority(target: 8, slowest: handheld, ev: ev, lens: lens, warnings: &warnings)
            priority = "Depth of field first — keep near and far sharp"
            apertureWhy = "Around f/8 is the sharpest setting for most lenses and keeps the whole scene in focus."
        case .action:
            (n, t, s) = shutterPriority(target: 1.0 / 1000, ev: ev, lens: lens, warnings: &warnings)
            priority = "Shutter speed first — freeze the motion"
            apertureWhy = "The aperture is whatever the light allows once the shutter is fast."
        case .everyday:
            (n, t, s) = aperturePriority(target: 5.6, slowest: min(1.0 / 250, handheld), ev: ev, lens: lens,
                                         warnings: &warnings)
            priority = "Balanced — enough depth of field and a quick shutter"
            apertureWhy = "f/5.6 is forgiving: focus doesn't need to be perfect."
        case .lowLight:
            (n, t, s) = aperturePriority(target: lens.widest, slowest: max(handheld, 1.0 / 60), ev: ev, lens: lens,
                                         warnings: &warnings)
            priority = "Light first — let in as much as possible"
            apertureWhy = "Opening the aperture fully is the cheapest way to gather light."
        case .night:
            (n, t, s) = tripod(ev: ev, lens: lens, warnings: &warnings)
            priority = "Tripod long exposure — lowest ISO, best quality"
            apertureWhy = "f/8 keeps things sharp; the tripod lets the shutter stay open as long as needed."
        }

        // Snap to values the camera can actually set.
        let validApertures = Scales.apertures.filter { $0 >= lens.widest - 0.01 }
        let snappedN = Scales.nearest(n, in: validApertures)
        let snappedT = Scales.nearest(t, in: Scales.shutters)
        let snappedS = Scales.nearestISO(s)

        if shot != .action && shot != .night && snappedT > handheld * 1.3 {
            warnings.append("\(Scales.shutterLabel(snappedT)) is slow for hand-holding — brace yourself or lean on something.")
        }
        if lens.isZoom && snappedN <= lens.widest + 0.01 {
            warnings.append("On a zoom, \(Scales.apertureLabel(snappedN)) is only available at the wide end — zooming in closes the aperture.")
        }

        let shutterWhy: String
        switch shot {
        case .action: shutterWhy = "\(Scales.shutterLabel(snappedT)) freezes fast movement."
        case .night: shutterWhy = "\(Scales.shutterLabel(snappedT)) needs a tripod — use the 2s self-timer so pressing the button doesn't shake the camera."
        default:
            shutterWhy = snappedT <= handheld * 1.3
                ? "\(Scales.shutterLabel(snappedT)) is fast enough to avoid shake from you or your subject."
                : "\(Scales.shutterLabel(snappedT)) is about as slow as the stabiliser can handle."
        }
        let isoWhy: String
        if snappedS <= 160 {
            isoWhy = "ISO \(snappedS) is the base ISO — the cleanest image."
        } else if snappedS <= 1600 {
            isoWhy = "ISO \(snappedS) adds brightness with very little noise."
        } else {
            isoWhy = "ISO \(snappedS) is high — expect some grain, but a sharp grainy photo beats a blurry clean one."
        }

        return Recommendation(aperture: snappedN, shutter: snappedT, iso: snappedS, priority: priority,
                              reasoning: [apertureWhy, shutterWhy, isoWhy].joined(separator: " "),
                              warnings: warnings)
    }

    /// Fix the aperture, keep ISO low, raise ISO only when the shutter would get too slow.
    private static func aperturePriority(target: Double, slowest: Double, ev: Double, lens: Lens,
                                         warnings: inout [String]) -> (Double, Double, Double) {
        var n = max(target, lens.widest)
        var s = baseISO
        var t = time(n: n, iso: s, ev: ev)
        if t > slowest {
            s = min(maxISO, iso(n: n, t: slowest, ev: ev))
            t = time(n: n, iso: s, ev: ev)
            if t > slowest * 1.01 && n > lens.widest {
                n = lens.widest
                s = max(baseISO, min(maxISO, iso(n: n, t: slowest, ev: ev)))
                t = time(n: n, iso: s, ev: ev)
            }
            if t > slowest * 1.01 {
                warnings.append("It's very dark: even at ISO \(Int(maxISO)) you'd need a slow shutter. Try a tripod or add light.")
            }
        }
        if t < fastest {
            let wanted = n
            t = fastest
            n = min(22, aperture(t: t, iso: s, ev: ev))
            t = time(n: n, iso: s, ev: ev)
            warnings.append("Too bright for \(Scales.apertureLabel(wanted)) at 1/4000. Stopped down instead — or switch to the electronic shutter (ES, up to 1/32000) or use an ND filter to keep \(Scales.apertureLabel(wanted)).")
            t = max(t, fastest)
        }
        return (n, t, s)
    }

    /// Fix the shutter, open the aperture, then raise ISO.
    private static func shutterPriority(target: Double, ev: Double, lens: Lens,
                                        warnings: inout [String]) -> (Double, Double, Double) {
        var t = target
        var s = baseISO
        var n = aperture(t: t, iso: s, ev: ev)
        if n < lens.widest {
            n = lens.widest
            s = min(maxISO, iso(n: n, t: t, ev: ev))
            t = time(n: n, iso: s, ev: ev)
            if t > target * 1.01 {
                warnings.append("Not enough light for \(Scales.shutterLabel(target)) — fast movement may blur.")
            }
        } else if n > 11 {
            // Bright: avoid diffraction beyond f/11 and use an even faster shutter.
            n = 11
            t = max(fastest, time(n: n, iso: s, ev: ev))
            n = min(22, aperture(t: t, iso: s, ev: ev))
        }
        return (n, t, s)
    }

    private static func tripod(ev: Double, lens: Lens, warnings: inout [String]) -> (Double, Double, Double) {
        var n = max(8, lens.widest)
        var s = baseISO
        var t = time(n: n, iso: s, ev: ev)
        if t > longest {
            n = lens.widest
            t = time(n: n, iso: s, ev: ev)
            if t > longest {
                s = min(maxISO, iso(n: n, t: longest, ev: ev))
                t = min(longest, time(n: n, iso: s, ev: ev))
            }
        }
        if t < 1.0 / 60 {
            warnings.append("There's plenty of light — you don't really need a tripod here.")
        }
        t = max(t, fastest)
        return (n, t, s)
    }

    /// Brightness difference in stops between two settings (positive = `a` is brighter).
    static func stops(_ a: (n: Double, t: Double, iso: Double), vs b: (n: Double, t: Double, iso: Double)) -> Double {
        log2(a.t / b.t) + log2(a.iso / b.iso) - 2 * log2(a.n / b.n)
    }
}
