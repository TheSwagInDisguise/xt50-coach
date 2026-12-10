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
    /// Shortest focal length in mm (the wide end of a zoom), used for star photos.
    let shortest: Double
    /// Fujifilm "R" lenses have an aperture ring; XC lenses use the front command dial.
    let hasRing: Bool
    /// Widest aperture at the long end of a zoom (same as `widest` for primes).
    var widestTele: Double? = nil
    /// Set on a zoom fixed at one focal length (see `at(_:)`): the zoom's full range.
    var zoomRange: ClosedRange<Double>? = nil

    var isZoom: Bool { shortest < focal }
    /// Name without the aperture and feature codes, e.g. "XC 15-45mm".
    var shortName: String { name.components(separatedBy: "mm").first.map { $0 + "mm" } ?? name }

    /// Widest aperture at a focal length: interpolated between the wide and tele ends on a log scale
    /// (zoom apertures close gradually) and rounded to the next ⅓ stop.
    func widest(at focal: Double) -> Double {
        guard isZoom, let tele = widestTele, tele > widest else { return widest }
        let f = min(max(focal, shortest), self.focal)
        if f >= self.focal - 0.5 { return tele }
        let fraction = log(f / shortest) / log(self.focal / shortest)
        let n = widest * pow(tele / widest, fraction)
        // Round towards the narrower value, so the app never asks for an aperture the lens can't open to.
        return Scales.apertures.first { $0 >= n * 0.985 && $0 >= widest - 0.01 }.map { min($0, tele) } ?? tele
    }

    /// Apertures the camera can set with this lens: wide open (even an in-between value like f/4.8),
    /// then the ⅓-stop scale.
    var settableApertures: [Double] {
        [widest] + Scales.apertures.filter { $0 > widest + 0.01 }
    }

    /// This lens zoomed to one focal length: the hand-holding rule, star-trail limit and widest aperture all
    /// follow that focal length. Primes are returned unchanged.
    func at(_ focal: Double) -> Lens {
        guard isZoom else { return self }
        let f = min(max(focal, shortest), self.focal)
        return Lens(id: id, name: name, widest: widest(at: f), focal: f, shortest: f, hasRing: hasRing,
                    widestTele: nil, zoomRange: shortest...self.focal)
    }

    /// Focal lengths offered for a zoom: both ends plus common marks in between.
    var focalStops: [Double] {
        guard isZoom else { return [focal] }
        let marks: [Double] = [18, 23, 27, 35, 50, 70, 100, 135, 200]
        return [shortest] + marks.filter { $0 > shortest + 1 && $0 < focal - 1 } + [focal]
    }

    static let all: [Lens] = [
        Lens(id: "xf1650", name: "XF 16-50mm f/2.8-4.8 R LM WR (kit)", widest: 2.8, focal: 50, shortest: 16, hasRing: true, widestTele: 4.8),
        Lens(id: "xc1545", name: "XC 15-45mm f/3.5-5.6 OIS PZ", widest: 3.5, focal: 45, shortest: 15, hasRing: false, widestTele: 5.6),
        Lens(id: "xf1855", name: "XF 18-55mm f/2.8-4 R LM OIS", widest: 2.8, focal: 55, shortest: 18, hasRing: true, widestTele: 4.0),
        Lens(id: "xf23", name: "XF 23mm f/2 R WR", widest: 2.0, focal: 23, shortest: 23, hasRing: true),
        Lens(id: "xf27", name: "XF 27mm f/2.8 R WR", widest: 2.8, focal: 27, shortest: 27, hasRing: true),
        Lens(id: "xf35", name: "XF 35mm f/1.4 R", widest: 1.4, focal: 35, shortest: 35, hasRing: true),
        Lens(id: "xf35f2", name: "XF 35mm f/2 R WR", widest: 2.0, focal: 35, shortest: 35, hasRing: true),
        Lens(id: "xc35", name: "XC 35mm f/2", widest: 2.0, focal: 35, shortest: 35, hasRing: false),
        Lens(id: "xf56", name: "XF 56mm f/1.2 R", widest: 1.2, focal: 56, shortest: 56, hasRing: true),
        Lens(id: "xf70300", name: "XF 70-300mm f/4-5.6 R LM OIS WR", widest: 4.0, focal: 300, shortest: 70, hasRing: true, widestTele: 5.6),
    ]
}

// MARK: - What you're shooting

enum ShotType: String, CaseIterable, Identifiable {
    case portrait, landscape, action, everyday, lowLight, night, astro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .portrait: return "Portrait"
        case .landscape: return "Landscape"
        case .action: return "Action"
        case .everyday: return "Everyday"
        case .lowLight: return "Low light"
        case .night: return "Night (tripod)"
        case .astro: return "Astro"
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
        case .astro: return "sparkles"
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
        case .astro: return ("Provia", "Neutral starting point; shoot RAW too so you can fine-tune the sky colour later.")
        }
    }
}

// MARK: - Action subjects

/// How fast the subject moves sets the shutter speed an Action shot needs to freeze it.
enum ActionSubject: String, CaseIterable, Identifiable {
    case walking, kids, sport, fast

    var id: String { rawValue }

    var title: String {
        switch self {
        case .walking: return "People walking"
        case .kids: return "Kids and pets playing"
        case .sport: return "Running and sport"
        case .fast: return "Cycling, cars, birds in flight"
        }
    }

    /// The slowest shutter speed that freezes this kind of movement, in seconds.
    var shutter: Double {
        switch self {
        case .walking: return 1.0 / 250
        case .kids: return 1.0 / 500
        case .sport: return 1.0 / 1000
        case .fast: return 1.0 / 2000
        }
    }

    var freezes: String {
        switch self {
        case .walking: return "people walking"
        case .kids: return "kids and pets on the move"
        case .sport: return "fast movement"
        case .fast: return "very fast movement"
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
    /// The camera's meter can't read this scene (stars), so its exposure scale should be ignored.
    var ignoresMeter = false
    /// Set when the plan uses the X-T50's built-in flash.
    var flash: FlashPlan? = nil
}

/// How the built-in flash is used for a recommendation.
struct FlashPlan: Equatable {
    enum Role: String {
        case fill = "Fill"
        case main = "Main light"
        case slowSync = "Slow sync"
    }

    var role: Role
    /// Flash mode in FLASH FUNCTION SETTING, as the camera labels it.
    var mode: String
    /// Rough distance the flash can light properly at these settings, in metres.
    var reach: Double
    /// Suggested flash compensation in stops.
    var compensation: Double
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

    static func recommend(ev: Double, shot: ShotType, lens: Lens, subject: ActionSubject = .sport) -> Recommendation {
        if shot == .astro { return astro(ev: ev, lens: lens) }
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
            (n, t, s) = shutterPriority(target: subject.shutter, ev: ev, lens: lens, warnings: &warnings)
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
        case .night, .astro:
            (n, t, s) = tripod(ev: ev, lens: lens, warnings: &warnings)
            priority = "Tripod long exposure — lowest ISO, best quality"
            apertureWhy = "f/8 keeps things sharp; the tripod lets the shutter stay open as long as needed."
        }

        // Snap to values the camera can actually set.
        let snappedN = Scales.nearest(n, in: lens.settableApertures)
        let snappedT = Scales.nearest(t, in: Scales.shutters)
        let snappedS = Scales.nearestISO(s)

        if shot != .action && shot != .night && snappedT > handheld * 1.3 {
            warnings.append("\(Scales.shutterLabel(snappedT)) is slow for hand-holding — brace yourself or lean on something.")
        }
        if lens.isZoom, let tele = lens.widestTele, snappedN < tele - 0.01 {
            warnings.append("\(Scales.apertureLabel(snappedN)) only works with the lens zoomed out towards \(Int(lens.shortest))mm. Zoomed in to \(Int(lens.focal))mm the widest is \(Scales.apertureLabel(tele)), and the camera will show that instead.")
        }

        let shutterWhy: String
        switch shot {
        case .action: shutterWhy = "\(Scales.shutterLabel(snappedT)) freezes \(subject.freezes)."
        case .night, .astro: shutterWhy = "\(Scales.shutterLabel(snappedT)) needs a tripod — use the 2s self-timer so pressing the button doesn't shake the camera."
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
            if t > longest * 1.01 {
                warnings.append("Too dark even for 30 s at ISO \(Int(maxISO)) — the photo will come out dark.")
            }
        } else if n > 11 {
            // Bright: avoid diffraction beyond f/11 and use an even faster shutter.
            n = 11
            t = max(fastest, time(n: n, iso: s, ev: ev))
            n = min(22, aperture(t: t, iso: s, ev: ev))
            if time(n: n, iso: s, ev: ev) < fastest * 0.99 {
                warnings.append("Too bright even at f/22 and 1/4000 — the photo will come out too light. Use an ND filter.")
            }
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
                t = time(n: n, iso: s, ev: ev)
                if t > longest * 1.01 {
                    warnings.append("Too dark for 30 s even at ISO \(Int(maxISO)) — the photo will come out dark. For the night sky try Astro; otherwise add light.")
                }
                t = min(longest, t)
            }
        }
        if t < 1.0 / 60 {
            warnings.append("There's plenty of light — you don't really need a tripod here.")
        }
        if t < fastest {
            // Very bright: close the aperture rather than overexpose.
            n = min(22, aperture(t: fastest, iso: s, ev: ev))
            t = time(n: n, iso: s, ev: ev)
            if t < fastest * 0.99 {
                warnings.append("Too bright even at f/22 and 1/4000 — the photo will come out too light. Use an ND filter.")
            }
        }
        t = max(t, fastest)
        return (n, t, s)
    }

    /// Exposure of a typical dark, moonless sky with the Milky Way (EV at ISO 100).
    static let darkSkyEV = -6.3

    /// Stars: widest aperture, the longest shutter before stars turn into trails, ISO to suit.
    /// The phone meter can't read starlight, so it only matters when the sky is bright (moon, city glow).
    private static func astro(ev: Double, lens: Lens) -> Recommendation {
        var warnings: [String] = []
        let focal = lens.shortest
        // The classic "500 rule" leaves visible trails on a 40MP sensor; 300 ÷ equivalent focal length is safer.
        let trailLimit = min(25, 300 / (focal * 1.5))
        let n = lens.widest
        var t = Scales.shutters.first { $0 <= trailLimit * 1.05 } ?? 1
        let skyEV = max(ev, darkSkyEV)
        var s = iso(n: n, t: t, ev: skyEV)
        if s > maxISO {
            warnings.append("Even ISO \(Int(maxISO)) is a little dark at \(Scales.apertureLabel(n)). A wider (lower f-number) lens collects far more starlight.")
        }
        // In real darkness the phone can't meter, so keep at least ISO 1600; with more light, follow the meter.
        let floorISO = ev < -3 ? 1600 : baseISO
        s = min(max(s, floorISO), maxISO)
        if s <= baseISO {
            // Too bright for the star-trail shutter even at base ISO: shorten the exposure instead.
            t = Scales.nearest(max(time(n: n, iso: s, ev: skyEV), fastest), in: Scales.shutters)
        }
        let snappedS = Scales.nearestISO(s)

        if ev > 1 {
            warnings.append("There's a lot of light here (moon, streetlights or twilight), so stars will be faint. Settings are toned down to match; for city lights try Night instead.")
        }
        if lens.isZoom {
            warnings.append("Zoom out to \(Int(focal))mm: wider means more sky, more light and less star trailing.")
        } else if let range = lens.zoomRange, focal > range.lowerBound + 0.5 {
            warnings.append("Zoom out to \(Int(range.lowerBound))mm: wider means more sky, more light and less star trailing.")
        }
        if focal >= 50 {
            warnings.append("At \(Int(focal))mm stars trail after only \(Scales.shutterLabel(t)). A wide lens (16–23mm) is much easier for night skies.")
        }

        let reasoning = [
            "Wide open at \(Scales.apertureLabel(n)) collects as much starlight as the lens can.",
            t < trailLimit * 0.7
                ? "\(Scales.shutterLabel(t)) is shorter than the \(Scales.shutterLabel(trailLimit)) star-trail limit because there's this much light."
                : "\(Scales.shutterLabel(t)) is about the longest exposure at \(Int(focal))mm before the Earth's rotation stretches stars into lines.",
            "ISO \(snappedS) brightens the faint sky; noise is the price, and RAW files clean up well.",
            "Focus manually on a bright star, use a tripod and the 2-second self-timer.",
        ].joined(separator: " ")

        return Recommendation(aperture: n, shutter: t, iso: snappedS,
                              priority: "Stars first — pin-sharp points, as much light as possible",
                              reasoning: reasoning, warnings: warnings, ignoresMeter: true)
    }

    // MARK: Built-in flash

    /// Guide number of the X-T50's pop-up flash at ISO 100, in metres (owner's manual, specifications).
    static let flashGuideNumber = 3.9
    /// The flash syncs at 1/180 s or slower; 1/160 is the nearest standard ⅓-stop at or below that.
    static let flashSync = 1.0 / 160

    static func flashReach(aperture n: Double, iso: Int) -> Double {
        flashGuideNumber * sqrt(Double(iso) / 100) / n
    }

    /// Settings for shooting with the built-in flash. The flash (in TTL) lights the subject; these settings decide
    /// how much of the surrounding light shows up, and stay at or below the 1/180 s sync speed.
    static func recommendFlash(ev: Double, shot: ShotType, lens: Lens) -> Recommendation {
        let handheld = 1.0 / (lens.focal * 1.5)
        let tripod = shot == .night || shot == .astro
        var warnings: [String] = []

        let target: Double
        switch shot {
        case .portrait, .lowLight: target = 2.8
        case .landscape: target = 8
        case .action, .everyday: target = 5.6
        case .night, .astro: target = 4
        }
        var n = max(target, lens.widest)
        var s = baseISO
        var t: Double
        let role: FlashPlan.Role
        let ambient = time(n: n, iso: s, ev: ev)

        if ambient <= flashSync {
            // Bright: the flash only fills shadows. The shutter can't go past the sync speed, so close the aperture.
            role = .fill
            t = flashSync
            let wanted = n
            n = aperture(t: t, iso: s, ev: ev)
            if n > 22 {
                n = 22
                warnings.append("Too bright to use the flash properly even at f/22 and 1/180 s. Move into shade, or use an ND filter.")
            } else if n > wanted * 1.12 {
                warnings.append("The flash can't sync faster than 1/180 s, so the aperture has to close to \(Scales.apertureLabel(Scales.nearest(n, in: Scales.apertures))) instead of \(Scales.apertureLabel(wanted)) here.")
            }
        } else if tripod {
            // Slow sync: a long exposure records the night scene, the flash freezes the person in front of it.
            role = .slowSync
            s = 400
            t = time(n: n, iso: s, ev: ev)
            if t > longest {
                s = min(1600, iso(n: n, t: longest, ev: ev))
                t = min(longest, time(n: n, iso: s, ev: ev))
            }
        } else {
            // Dim: the flash is the main light; keep the background about a stop darker so the subject stands out.
            role = .main
            let slowest = max(handheld, 1.0 / 60)
            t = ambient / 2
            if t > slowest {
                t = slowest
                s = min(1600, max(baseISO, iso(n: n, t: t, ev: ev) / 2))
            }
            // Make sure the little flash reaches at least about 2 m.
            if flashReach(aperture: n, iso: Int(s)) < 2 {
                s = min(1600, max(s, pow(2 * n / flashGuideNumber, 2) * 100))
            }
            t = min(slowest, max(flashSync, time(n: n, iso: s, ev: ev) / 2))
        }

        let snappedN = Scales.nearest(n, in: lens.settableApertures)
        let snappedT = Scales.nearest(max(t, flashSync), in: Scales.shutters.filter { $0 >= flashSync * 0.99 })
        let snappedS = Scales.nearestISO(s)
        let reach = flashReach(aperture: snappedN, iso: snappedS)
        let bias = role == .fill ? 0 : max(-3, min(0, log2(snappedT / time(n: snappedN, iso: Double(snappedS), ev: ev))))
        let reachText = reach < 1 ? String(format: "%.1f m", reach) : String(format: "%.0f m", reach.rounded())

        if reach < 1.5 {
            warnings.append("The built-in flash is small (guide number about 3.9), so at \(Scales.apertureLabel(snappedN)) and ISO \(snappedS) it only reaches about \(reachText). Get close to your subject.")
        }
        if role == .main && bias < -2.5 {
            warnings.append("It's dark, so the background will come out nearly black. Only what's within \(reachText) will be lit.")
        }
        if role == .slowSync {
            warnings.append("Use a tripod. The person must stay still until the exposure ends, even after the flash fires.")
        }
        if shot == .astro {
            warnings.append("The flash only lights the foreground a few metres away. Turn it off for the stars themselves.")
        }
        if !tripod && snappedT > handheld * 1.3 {
            warnings.append("\(Scales.shutterLabel(snappedT)) is slow for hand-holding. The flash freezes your subject, but the background may blur.")
        }

        let priority: String
        let reasoning: String
        let mode: String
        let compensation: Double
        switch role {
        case .fill:
            mode = "STANDARD"
            compensation = -1
            priority = "Fill flash — lift the shadows, keep daylight in charge"
            reasoning = "The daylight sets the exposure; the flash just opens up shadows under eyes, hats and against the sun. \(Scales.shutterLabel(snappedT)) is as fast as the flash can sync, so the aperture closes to \(Scales.apertureLabel(snappedN)). Flash compensation −1 keeps it subtle. It lights about \(reachText) at these settings."
        case .main:
            mode = "STANDARD"
            compensation = 0
            priority = "Flash as the main light — subject lit, background a touch darker"
            reasoning = "The flash freezes and lights your subject. \(Scales.shutterLabel(snappedT)) and ISO \(snappedS) let some of the room's light in so the background isn't black, and \(Scales.apertureLabel(snappedN)) lets the flash reach about \(reachText). TTL sets the flash power for you."
        case .slowSync:
            mode = "SLOW SYNC."
            compensation = 0
            priority = "Slow sync — night scene behind, flash on the person"
            reasoning = "The long \(Scales.shutterLabel(snappedT)) exposure records the lights behind; the flash lights the person in front (it reaches about \(reachText)). SLOW SYNC. tells the flash to expect the slow shutter."
        }

        return Recommendation(aperture: snappedN, shutter: snappedT, iso: snappedS, priority: priority,
                              reasoning: reasoning, warnings: warnings, meterBias: bias,
                              flash: FlashPlan(role: role, mode: mode, reach: reach, compensation: compensation))
    }

    /// Brightness difference in stops between two settings (positive = `a` is brighter).
    static func stops(_ a: (n: Double, t: Double, iso: Double), vs b: (n: Double, t: Double, iso: Double)) -> Double {
        log2(a.t / b.t) + log2(a.iso / b.iso) - 2 * log2(a.n / b.n)
    }
}

/// Remembers the zoom position per lens in one string ("lensID=focal;…"), so it fits in @AppStorage.
enum ZoomMemory {
    static func parse(_ text: String) -> [String: Double] {
        var result: [String: Double] = [:]
        for pair in text.split(separator: ";") {
            let parts = pair.split(separator: "=")
            if parts.count == 2, let f = Double(parts[1]) { result[String(parts[0])] = f }
        }
        return result
    }

    /// Stored focal length for a zoom, clamped to its range; the wide end if none is stored.
    static func focal(for lens: Lens, in text: String) -> Double {
        guard lens.isZoom else { return lens.focal }
        let f = parse(text)[lens.id] ?? lens.shortest
        return min(max(f, lens.shortest), lens.focal)
    }

    static func storing(_ focal: Double, for lens: Lens, in text: String) -> String {
        var all = parse(text)
        all[lens.id] = focal
        return all.keys.sorted().map { "\($0)=\(formatted(all[$0]!))" }.joined(separator: ";")
    }

    private static func formatted(_ f: Double) -> String {
        f == f.rounded() ? String(Int(f)) : String(f)
    }
}
