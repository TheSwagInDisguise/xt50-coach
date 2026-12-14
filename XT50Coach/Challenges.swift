import ImageIO
import PhotosUI
import SwiftUI

// MARK: - Model

/// What a challenge asks of the X-T50 photo. Every requirement can be checked from the settings saved in the
/// photo and how bright it came out, so a challenge can't be ticked off without taking the shot.
enum Requirement: Equatable, Hashable {
    /// Shot in M: both the shutter speed and the aperture set by hand.
    case manualMode
    /// Brightness against the mid grey a meter aims for, in stops.
    case exposure(ClosedRange<Double>)
    case shutterAtMost(Double)
    case shutterAtLeast(Double)
    case apertureAtLeast(Double)
    /// Within ⅓ stop of the lens's widest aperture at the focal length used.
    case wideOpen
    case isoAtMost(Int)
    case isoAtLeast(Int)
    /// Zoomed in to the long end of a zoom lens.
    case teleEnd
    /// Zoomed out to the wide end of a zoom lens.
    case wideEnd
    /// f/16 with the shutter at 1 over the ISO, give or take half a stop.
    case sunny16
    case flash(Bool)
    /// Share of the frame blown to pure white.
    case highlightsAtMost(Double)

    var title: String {
        switch self {
        case .manualMode: return "Shot in M"
        case let .exposure(r):
            if r.lowerBound >= 0.5 { return "Bright on purpose: \(Self.stops(r.lowerBound)) to \(Self.stops(r.upperBound))" }
            if r.upperBound <= -0.5 { return "Dark on purpose: \(Self.stops(r.lowerBound)) to \(Self.stops(r.upperBound))" }
            return "Exposure within ±\(Self.plain(r.upperBound)) stop"
        case let .shutterAtMost(t): return "Shutter \(Scales.shutterLabel(t)) or faster"
        case let .shutterAtLeast(t): return "Shutter \(Scales.shutterLabel(t)) or slower"
        case let .apertureAtLeast(n): return "\(Scales.apertureLabel(n)) or narrower"
        case .wideOpen: return "Aperture wide open"
        case let .isoAtMost(s): return "ISO \(s) or lower"
        case let .isoAtLeast(s): return "ISO \(s) or higher"
        case .teleEnd: return "Zoomed in to the long end"
        case .wideEnd: return "Zoomed out to the wide end"
        case .sunny16: return "Sunny 16: f/16, shutter 1/ISO"
        case let .flash(on): return on ? "Flash fired" : "No flash"
        case let .highlightsAtMost(share): return "Under \(Self.plain(share * 100))% of the frame blown white"
        }
    }

    private static func stops(_ v: Double) -> String {
        (v >= 0 ? "+" : "−") + plain(abs(v))
    }

    private static func plain(_ v: Double) -> String {
        v == v.rounded() ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }
}

/// What the photo says about itself: the settings in its EXIF and how bright it came out.
struct ShotFacts: Equatable {
    var model: String
    var n: Double
    var t: Double
    var iso: Double
    var focal: Double?
    /// Stops over (+) or under (−) mid grey.
    var error: Double
    var flash: Bool
    var highlights: Double
    /// EXIF exposure program: 1 manual, 2 program, 3 aperture priority, 4 shutter priority; nil if not recorded.
    var program: Int?
    var date: Date?

    var isXT50: Bool { model.uppercased().contains("X-T50") }
}

struct RequirementResult: Equatable {
    let requirement: Requirement
    let passed: Bool
    /// What the photo actually had, e.g. "1/250".
    let actual: String
}

struct Challenge: Identifiable, Equatable {
    let id: Int
    let title: String
    /// Why it matters, with a Japan scene to look forward to.
    let brief: String
    /// How to do it on the X-T50, in the app's own words.
    let how: String
    let requirements: [Requirement]

    static func check(_ facts: ShotFacts, against requirements: [Requirement], lens: Lens) -> [RequirementResult] {
        requirements.map { req in
            let focal = facts.focal ?? lens.shortest
            switch req {
            case .manualMode:
                guard let program = facts.program else { return .init(requirement: req, passed: true, actual: "not recorded") }
                let names = [1: "M", 2: "P", 3: "A", 4: "S"]
                return .init(requirement: req, passed: program == 1, actual: names[program] ?? "mode \(program)")
            case let .exposure(range):
                return .init(requirement: req, passed: range.contains(facts.error),
                             actual: String(format: "%@%.1f stops", facts.error >= 0 ? "+" : "−", abs(facts.error)))
            case let .shutterAtMost(t):
                return .init(requirement: req, passed: facts.t <= t * 1.06, actual: Scales.shutterLabel(facts.t))
            case let .shutterAtLeast(t):
                return .init(requirement: req, passed: facts.t >= t / 1.06, actual: Scales.shutterLabel(facts.t))
            case let .apertureAtLeast(n):
                return .init(requirement: req, passed: facts.n >= n * 0.97, actual: Scales.apertureLabel(facts.n))
            case .wideOpen:
                let widest = lens.widest(at: focal)
                return .init(requirement: req, passed: facts.n <= widest * pow(2, 1.0 / 6) + 0.01,
                             actual: "\(Scales.apertureLabel(facts.n)) (widest \(Scales.apertureLabel(widest)))")
            case let .isoAtMost(s):
                return .init(requirement: req, passed: facts.iso <= Double(s) * 1.06, actual: "ISO \(Int(facts.iso))")
            case let .isoAtLeast(s):
                return .init(requirement: req, passed: facts.iso >= Double(s) / 1.06, actual: "ISO \(Int(facts.iso))")
            case .teleEnd:
                guard lens.isZoom else { return .init(requirement: req, passed: true, actual: "prime lens") }
                return .init(requirement: req, passed: focal >= lens.focal * 0.9, actual: "\(Int(focal.rounded()))mm")
            case .wideEnd:
                guard lens.isZoom else { return .init(requirement: req, passed: true, actual: "prime lens") }
                return .init(requirement: req, passed: focal <= lens.shortest * 1.1, actual: "\(Int(focal.rounded()))mm")
            case .sunny16:
                let off = abs(log2(facts.t * facts.iso))
                return .init(requirement: req, passed: facts.n >= 14 && facts.n <= 18 && off <= 0.5,
                             actual: "\(Scales.apertureLabel(facts.n)) · \(Scales.shutterLabel(facts.t)) · ISO \(Int(facts.iso))")
            case let .flash(on):
                return .init(requirement: req, passed: facts.flash == on, actual: facts.flash ? "fired" : "didn't fire")
            case let .highlightsAtMost(share):
                return .init(requirement: req, passed: facts.highlights <= share,
                             actual: String(format: "%.1f%%", facts.highlights * 100))
            }
        }
    }

    /// Twenty days, from first manual photo to a night shot exposed to within a third of a stop.
    static let all: [Challenge] = [
        .init(id: 1, title: "First manual photo",
              brief: "Anything on your street. The point is to set all three numbers yourself and see the photo come out right.",
              how: "Auto mode lever off AUTO, shutter dial and aperture to numbers (M). Point the app at the scene, copy its settings, take the shot.",
              requirements: [.manualMode, .exposure(-1...1)]),
        .init(id: 2, title: "Clean daylight",
              brief: "Kyoto temple courtyards in daylight have plenty of light. Learn to keep ISO at the bottom when you can.",
              how: "ISO 125 or 200, then balance with the shutter speed. Check the exposure scale in the viewfinder sits near 0.",
              requirements: [.manualMode, .isoAtMost(200), .exposure(-1...1)]),
        .init(id: 3, title: "Wide open",
              brief: "One dish at a street-food stall, the rest melting away. The widest aperture gives the softest background.",
              how: "Open the aperture all the way (smallest f-number), get close, then set the shutter for the light.",
              requirements: [.manualMode, .wideOpen, .exposure(-1...1)]),
        .init(id: 4, title: "Front to back sharp",
              brief: "Rows of torii gates going back into the hill: everything should be sharp, from the nearest post to the last.",
              how: "Aperture f/8 or narrower. Use the depth of field card's hyperfocal tip for where to focus.",
              requirements: [.manualMode, .apertureAtLeast(8), .exposure(-1...1)]),
        .init(id: 5, title: "Freeze it",
              brief: "Trains arriving, cyclists, people crossing at Shibuya. Practise stopping motion dead.",
              how: "Shutter 1/500 or faster, then open the aperture or raise ISO until the exposure is right.",
              requirements: [.manualMode, .shutterAtMost(1.0 / 500), .exposure(-1...1)]),
        .init(id: 6, title: "Let it flow",
              brief: "Koi in a garden pond, traffic at dusk, a stream: let the movement blur while the rest stays still.",
              how: "Shutter 1/8 or slower. Brace the camera on a wall or rail, close the aperture and keep ISO low to slow it down.",
              requirements: [.manualMode, .shutterAtLeast(1.0 / 8), .exposure(-1.5...1.5)]),
        .init(id: 7, title: "Long end",
              brief: "Stacked signs and rooftops in a Tokyo street look denser from far away. Zoom all the way in.",
              how: "Zoom to the long end. The app's widest aperture follows the zoom; watch the shutter stays above the hand-holding limit.",
              requirements: [.manualMode, .teleEnd, .exposure(-1...1)]),
        .init(id: 8, title: "Wide end",
              brief: "Narrow alleys and shrine interiors: step in close and get it all in.",
              how: "Zoom all the way out and stand close to something in the foreground.",
              requirements: [.manualMode, .wideEnd, .exposure(-1...1)]),
        .init(id: 9, title: "Nailed it",
              brief: "Any scene, exposure exactly right. This is the skill that makes everything else easy.",
              how: "Use the app's reading, then check the camera's exposure scale and histogram before you press.",
              requirements: [.manualMode, .exposure(-0.3...0.3)]),
        .init(id: 10, title: "Sunny 16",
              brief: "No meter, no app: in full sun the light is predictable. A useful trick when your phone is in your bag.",
              how: "Bright sun only. f/16, shutter at 1 over the ISO (ISO 125 → 1/125, ISO 250 → 1/250). Take it without looking at a meter.",
              requirements: [.manualMode, .sunny16, .exposure(-1...1)]),
        .init(id: 11, title: "Neon nights",
              brief: "Dotonbori and Shinjuku at night are bright but not daylight-bright. High ISO is fine; blur is not.",
              how: "Keep the shutter at the hand-holding limit or faster and let ISO rise to 1600 or more. No flash.",
              requirements: [.manualMode, .isoAtLeast(1600), .flash(false), .exposure(-1...1)]),
        .init(id: 12, title: "How slow can you go",
              brief: "Dim temple halls and evening streets: the stabiliser lets you hand-hold slower than you think.",
              how: "Shutter 1/30 or slower, hand-held, ISO 1600 or lower. Breathe out, press gently, take three.",
              requirements: [.manualMode, .shutterAtLeast(1.0 / 30), .isoAtMost(1600), .exposure(-1...1)]),
        .init(id: 13, title: "Bright on purpose",
              brief: "White walls, pale stone, a snowy garden: the meter makes them grey. Make them bright.",
              how: "Expose 1 to 2 stops brighter than the app's reading: slow the shutter or open up.",
              requirements: [.manualMode, .exposure(0.7...2)]),
        .init(id: 14, title: "Dark on purpose",
              brief: "A single paper lantern in a dark lane. Let the shadows go black.",
              how: "Expose 1 to 2 stops darker than the app's reading, or spot-meter the lantern itself.",
              requirements: [.manualMode, .exposure(-2 ... -0.7)]),
        .init(id: 15, title: "Hold the highlights",
              brief: "Bright skies over the city: keep the brightest parts from turning pure white.",
              how: "In bright light, take a shot and check the histogram. If it's piled up on the right, darken by a third of a stop and try again.",
              requirements: [.manualMode, .shutterAtMost(1.0 / 250), .highlightsAtMost(0.01)]),
        .init(id: 16, title: "Fill flash",
              brief: "A friend in front of a bright sky or under a shady tree: a little flash lights the face.",
              how: "Follow the app's flash steps (flash lever, then the flash readout). Keep the shutter at the flash sync speed or slower.",
              requirements: [.manualMode, .flash(true), .exposure(-1...1)]),
        .init(id: 17, title: "No flash indoors",
              brief: "Many temples and museums don't allow flash. Get the shot with an open aperture and higher ISO.",
              how: "Indoors, aperture wide open or close to it, ISO 800 or more, no flash.",
              requirements: [.manualMode, .isoAtLeast(800), .flash(false), .exposure(-1...1)]),
        .init(id: 18, title: "Portrait, long and open",
              brief: "The softest background your lens can give: zoom in and open up. Ideal for portraits in front of busy streets.",
              how: "Zoom to the long end, widest aperture there, a few metres from your subject with the background far behind.",
              requirements: [.manualMode, .teleEnd, .wideOpen, .exposure(-1...1)]),
        .init(id: 19, title: "Blue hour",
              brief: "Twenty minutes after sunset the sky goes deep blue and the city lights come on. Tripod or a steady wall.",
              how: "Night (tripod) in the app: shutter 1 s or slower, ISO 400 or lower, 2 s self-timer.",
              requirements: [.manualMode, .shutterAtLeast(1), .isoAtMost(400), .exposure(-1...1)]),
        .init(id: 20, title: "Departure check",
              brief: "Night, hand-held, exposure within a third of a stop. If you can do this, you're ready for Japan.",
              how: "After dark, hand-held: shutter 1/30 or slower, ISO 800 or higher, and get the exposure exactly right.",
              requirements: [.manualMode, .shutterAtLeast(1.0 / 30), .isoAtLeast(800), .exposure(-0.3...0.3)]),
    ]
}

// MARK: - Reading a photo

enum ChallengeReader {
    static func facts(_ data: Data) -> Result<ShotFacts, ShotReviewer.ReviewError> {
        ShotReviewer.review(data).map { review in
            var program: Int?
            if let source = CGImageSourceCreateWithData(data as CFData, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
               let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                program = (exif[kCGImagePropertyExifExposureProgram] as? NSNumber)?.intValue
            }
            return ShotFacts(model: review.photo.model, n: review.n, t: review.t, iso: review.iso,
                             focal: review.focal, error: review.error, flash: review.flashFired,
                             highlights: review.highlights, program: program, date: review.photo.date)
        }
    }
}

// MARK: - Progress

/// Completed challenges, stored as "id=timestamp;…" with the photo's settings for the list.
struct ChallengeProgress: Equatable {
    var done: [Int: Date] = [:]
    var settings: [Int: String] = [:]

    init(_ stored: String = "") {
        for item in stored.split(separator: ";") {
            let parts = item.split(separator: "=", maxSplits: 2).map(String.init)
            guard parts.count >= 2, let id = Int(parts[0]), let ts = Double(parts[1]) else { continue }
            done[id] = Date(timeIntervalSince1970: ts)
            if parts.count == 3 { settings[id] = parts[2] }
        }
    }

    var stored: String {
        done.keys.sorted().map { id in
            let base = "\(id)=\(done[id]!.timeIntervalSince1970)"
            return settings[id].map { base + "=" + $0.replacingOccurrences(of: ";", with: ",") } ?? base
        }.joined(separator: ";")
    }

    /// The first challenge not yet done, in order.
    var next: Challenge? { Challenge.all.first { done[$0.id] == nil } }

    /// Consecutive days, ending today or yesterday, with at least one challenge completed.
    func streak(today: Date = .now, calendar: Calendar = .current) -> Int {
        let days = Set(done.values.map { calendar.startOfDay(for: $0) })
        var day = calendar.startOfDay(for: today)
        if !days.contains(day) { day = calendar.date(byAdding: .day, value: -1, to: day)! }
        var count = 0
        while days.contains(day) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    static func daysLeft(until departure: Date, from today: Date = .now, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: today),
                                to: calendar.startOfDay(for: departure)).day ?? 0
    }
}

// MARK: - Screens

/// The 20-day plan: countdown, progress, and the list of challenges.
struct ChallengesView: View {
    let lens: Lens
    @AppStorage("challengeProgress") private var stored = ""
    @AppStorage("departureDate") private var departure = 0.0
    @State private var showDate = false
    @State private var openID: Int?

    private var progress: ChallengeProgress { ChallengeProgress(stored) }
    private var departureDate: Date {
        departure > 0 ? Date(timeIntervalSince1970: departure) : Calendar.current.date(byAdding: .day, value: 20, to: .now)!
    }

    var body: some View {
        List {
            SpecSection {
                header
            }
            SpecSection("Challenges · \(progress.done.count) of \(Challenge.all.count)") {
                ForEach(Challenge.all) { challenge in
                    Button { openID = challenge.id } label: {
                        HStack {
                            ChallengeRow(challenge: challenge, done: progress.done[challenge.id] != nil,
                                         isNext: progress.next == challenge, settings: progress.settings[challenge.id])
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.inkMuted)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("Take the photo on your X-T50, then pick it here: the app checks the settings saved in the photo and how bright it came out. Do them in any order; one a day gets you through before you leave.")
            }
        }
        .specForm()
        .navigationTitle("Challenges")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openID) { id in
            if let challenge = Challenge.all.first(where: { $0.id == id }) {
                ChallengeDetail(challenge: challenge, lens: lens, stored: $stored)
            }
        }
        .onAppear {
            if departure == 0 { departure = departureDate.timeIntervalSince1970 }
            applyDemo()
        }
    }

    private var header: some View {
        let left = ChallengeProgress.daysLeft(until: departureDate)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(left > 0 ? "\(left)" : "GO").font(Theme.mono(44, .bold)).monospacedDigit()
                    Text(left == 1 ? "DAY TO JAPAN" : left > 0 ? "DAYS TO JAPAN" : "ENJOY JAPAN")
                        .font(Theme.label).foregroundStyle(Theme.inkMuted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(progress.streak())").font(Theme.mono(44, .bold)).monospacedDigit()
                        .foregroundStyle(progress.streak() > 0 ? Theme.signalText : Theme.ink)
                    Text("DAY STREAK").font(Theme.label).foregroundStyle(Theme.inkMuted)
                }
            }
            ProgressTicks(total: Challenge.all.count, done: Set(progress.done.keys))
                .frame(height: 14)
                .accessibilityLabel("\(progress.done.count) of \(Challenge.all.count) challenges done")
            Button {
                withAnimation(.snappy) { showDate.toggle() }
            } label: {
                Text("Leaving \(departureDate.formatted(date: .abbreviated, time: .omitted)) ›")
                    .font(Theme.mono(12, .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.signalText)
            if showDate {
                DatePicker("Departure", selection: Binding(
                    get: { departureDate },
                    set: { departure = $0.timeIntervalSince1970 }), in: Date.now..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(Theme.signal)
            }
        }
        .padding(.vertical, 6)
    }

    /// Screenshots: `-demoChallenges N` marks the first N challenges done, one a day up to today.
    private func applyDemo() {
        guard CameraManager.isDemo else { return }
        let n = UserDefaults.standard.integer(forKey: "demoChallenges")
        guard n > 0 else { return }
        var p = ChallengeProgress()
        let samples = ["f/8 · 1/250 · ISO 125", "f/5.6 · 1/500 · ISO 200", "f/3.5 · 1/320 · ISO 125",
                       "f/11 · 1/125 · ISO 200", "f/4 · 1/1000 · ISO 400", "f/16 · 1/4 · ISO 125"]
        for i in 0..<min(n, Challenge.all.count) {
            p.done[i + 1] = Calendar.current.date(byAdding: .day, value: i - n + 1, to: .now)!
            p.settings[i + 1] = samples[i % samples.count]
        }
        stored = p.stored
        departure = Calendar.current.date(byAdding: .day, value: 20 - n, to: .now)!.timeIntervalSince1970
        let open = UserDefaults.standard.integer(forKey: "demoChallenge")
        if open > 0 { openID = open }
    }
}

/// Twenty square ticks, filled for each challenge done.
private struct ProgressTicks: View {
    let total: Int
    let done: Set<Int>

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...total, id: \.self) { id in
                Rectangle()
                    .fill(done.contains(id) ? Theme.signal : Color.clear)
                    .overlay(Rectangle().strokeBorder(done.contains(id) ? Theme.signal : Theme.rule, lineWidth: 1))
            }
        }
    }
}

private struct ChallengeRow: View {
    let challenge: Challenge
    let done: Bool
    let isNext: Bool
    let settings: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(format: "%02d", challenge.id))
                .font(Theme.mono(12, .bold))
                .frame(width: 28, height: 22)
                .foregroundStyle(done ? Theme.onSignal : Theme.ink)
                .background(done ? Theme.signal : .clear)
                .overlay(Rectangle().strokeBorder(done ? Theme.signal : Theme.rule, lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(challenge.title).font(Theme.mono(14, .bold))
                    if isNext {
                        Text("TODAY").font(Theme.mono(9, .bold)).foregroundStyle(Theme.onSignal)
                            .padding(.horizontal, 4).padding(.vertical, 1).background(Theme.signal)
                    }
                }
                Text(done ? (settings ?? "Done") : challenge.requirements.filter { $0 != .manualMode }.map(\.title).joined(separator: " · "))
                    .font(Theme.mono(11))
                    .foregroundStyle(done ? Theme.signalText : Theme.inkMuted)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : isNext ? "Next" : "")
    }
}

/// One challenge: the brief, how to do it, what's checked, and the photo check.
struct ChallengeDetail: View {
    let challenge: Challenge
    let lens: Lens
    @Binding var stored: String
    @State private var picked: PhotosPickerItem?
    @State private var working = false
    @State private var outcome: Outcome?

    enum Outcome: Equatable {
        case checked(ShotFacts, [RequirementResult])
        case notXT50(String)
        case failed(String)
    }

    private var progress: ChallengeProgress { ChallengeProgress(stored) }

    var body: some View {
        List {
            SpecSection {
                VStack(alignment: .leading, spacing: 8) {
                    Text(challenge.title).font(Theme.mono(20, .bold))
                    Text(challenge.brief).font(.callout)
                    if let date = progress.done[challenge.id] {
                        Text("Done \(date.formatted(date: .abbreviated, time: .omitted))\(progress.settings[challenge.id].map { " · \($0)" } ?? "")")
                            .font(Theme.mono(12, .bold)).foregroundStyle(Theme.signalText)
                    }
                }
                .padding(.vertical, 4)
            }
            SpecSection("How") {
                Text(challenge.how).font(.callout)
            }
            SpecSection("What's checked") {
                ForEach(challenge.requirements, id: \.self) { req in
                    let result = results?.first { $0.requirement == req }
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: result.map { $0.passed ? "checkmark.square.fill" : "xmark.square" } ?? "square")
                            .foregroundStyle(result.map { $0.passed ? Theme.signalText : Theme.ink } ?? Theme.inkMuted)
                        Text(req.title)
                        Spacer()
                        if let result { Text(result.actual).foregroundStyle(Theme.inkMuted).font(Theme.mono(12)) }
                    }
                }
            } footer: {
                Text("\"Shot in M\" uses the shooting mode the camera records in the photo; exposure is the photo's average brightness against the mid grey a meter aims for.")
            }
            SpecSection {
                PhotosPicker(selection: $picked, matching: .images, preferredItemEncoding: .current) {
                    Label("Check my X-T50 photo", systemImage: "photo.badge.checkmark")
                }
                if working {
                    HStack(spacing: 10) { ProgressView(); Text("Reading the photo…").font(Theme.mono(12)) }
                }
                if let outcome { verdict(outcome) }
            }
        }
        .specForm()
        .navigationTitle(String(format: "Challenge %02d", challenge.id))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: picked) { _, item in load(item) }
        .onAppear(perform: applyDemo)
        .sensoryFeedback(.success, trigger: passed)
    }

    private var results: [RequirementResult]? {
        if case let .checked(_, results)? = outcome { return results }
        return nil
    }

    private var passed: Bool { results.map { $0.allSatisfy(\.passed) } ?? false }

    @ViewBuilder
    private func verdict(_ outcome: Outcome) -> some View {
        switch outcome {
        case let .checked(_, results):
            if results.allSatisfy(\.passed) {
                Text("Challenge complete.").font(Theme.mono(16, .bold)).foregroundStyle(Theme.signalText)
            } else {
                Text("Not yet: \(results.filter { !$0.passed }.map(\.requirement.title).joined(separator: ", ")). Adjust and try another shot.")
                    .font(.callout)
            }
        case let .notXT50(model):
            Text("This photo is from \(model.isEmpty ? "another camera" : model). Pick one taken on your X-T50.").font(.callout)
        case let .failed(message):
            Text(message).font(.callout).foregroundStyle(Theme.signalText)
        }
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        working = true
        Task {
            if let data = try? await item.loadTransferable(type: Data.self) {
                let result = await Task.detached(priority: .userInitiated) { ChallengeReader.facts(data) }.value
                apply(result)
            }
            working = false
            picked = nil
        }
    }

    private func apply(_ result: Result<ShotFacts, ShotReviewer.ReviewError>) {
        switch result {
        case let .success(facts):
            guard facts.isXT50 else { outcome = .notXT50(facts.model); return }
            let results = Challenge.check(facts, against: challenge.requirements, lens: lens)
            withAnimation(.snappy) { outcome = .checked(facts, results) }
            if results.allSatisfy(\.passed) {
                var p = progress
                p.done[challenge.id] = .now
                p.settings[challenge.id] = "\(Scales.apertureLabel(facts.n)) · \(Scales.shutterLabel(facts.t)) · ISO \(Int(facts.iso))"
                stored = p.stored
            }
        case let .failure(error):
            outcome = .failed(error.message)
        }
    }

    /// Screenshots: `-demoChallengeCheck YES` shows a checked sample photo that misses one requirement.
    private func applyDemo() {
        guard CameraManager.isDemo, UserDefaults.standard.bool(forKey: "demoChallengeCheck"), outcome == nil else { return }
        let facts = ShotFacts(model: "X-T50", n: 5.6, t: 1.0 / 250, iso: 400, focal: 33, error: 0.2, flash: false,
                              highlights: 0.002, program: 1, date: .now)
        outcome = .checked(facts, Challenge.check(facts, against: challenge.requirements, lens: lens))
    }
}

/// Coach-sheet card: today's challenge and the countdown, one tap from the plan.
struct ChallengeCard: View {
    let onOpen: () -> Void
    @AppStorage("challengeProgress") private var stored = ""
    @AppStorage("departureDate") private var departure = 0.0

    var body: some View {
        let progress = ChallengeProgress(stored)
        Button(action: onOpen) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TODAY'S CHALLENGE · \(progress.done.count)/\(Challenge.all.count)")
                        .font(Theme.mono(11, .bold)).foregroundStyle(Theme.inkMuted)
                    Text(progress.next?.title ?? "All done. Pack the camera.")
                        .font(Theme.mono(16, .bold)).foregroundStyle(Theme.ink)
                    if departure > 0 {
                        let left = ChallengeProgress.daysLeft(until: Date(timeIntervalSince1970: departure))
                        if left > 0 {
                            Text("\(left) days to Japan · \(progress.streak()) day streak")
                                .font(Theme.mono(11)).foregroundStyle(Theme.signalText)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card()
        .overlay(alignment: .leading) { Rectangle().fill(Theme.signal).frame(width: 4) }
    }
}
