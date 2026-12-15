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

    /// The first prep challenge not yet done, in order.
    var next: Challenge? { Challenge.prep.first { done[$0.id] == nil } }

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

/// The plan: countdown, daily reminder, the prep challenges at home and one challenge per day in Japan.
struct ChallengesView: View {
    let lens: Lens
    @AppStorage("challengeProgress") private var stored = ""
    @AppStorage("tripStart") private var tripStart = 0.0
    @AppStorage("tripEnd") private var tripEnd = 0.0
    @AppStorage(ChallengeReminders.onKey) private var reminderOn = false
    @AppStorage(ChallengeReminders.minutesKey) private var reminderMinutes = ChallengeReminders.defaultMinutes
    @State private var showDates = false
    @State private var notificationsDenied = false
    @State private var openID: Int?

    private var progress: ChallengeProgress { ChallengeProgress(stored) }
    private var trip: Trip { Trip(stored: tripStart, tripEnd) }

    var body: some View {
        let inJapan = trip.day() != nil || trip.isOver()
        List {
            SpecSection { header }
            reminderSection
            if inJapan {
                japanSection
                prepSection
            } else {
                prepSection
                japanSection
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
        .task(id: "\(stored)|\(tripStart)|\(tripEnd)|\(reminderOn)|\(reminderMinutes)") {
            ChallengeReminders.refresh()
        }
        .onAppear {
            guard CameraManager.isDemo else { return }
            let open = UserDefaults.standard.integer(forKey: "demoChallenge")
            if open > 0 { openID = open }
        }
    }

    private var header: some View {
        let day = trip.day()
        let left = trip.daysUntil()
        let streak = progress.streak()
        let ticks = day != nil || trip.isOver() ? Challenge.japan : Challenge.prep
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.map { "D\($0)" } ?? (left > 0 ? "\(left)" : "✓"))
                        .font(Theme.mono(44, .bold)).monospacedDigit()
                    Text(day.map { "IN JAPAN · DAY \($0) OF \(trip.length())" }
                         ?? (left == 1 ? "DAY TO JAPAN" : left > 0 ? "DAYS TO JAPAN" : "HOME AGAIN"))
                        .font(Theme.label).foregroundStyle(Theme.inkMuted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(streak)").font(Theme.mono(44, .bold)).monospacedDigit()
                        .foregroundStyle(streak > 0 ? Theme.signalText : Theme.ink)
                    Text("DAY STREAK").font(Theme.label).foregroundStyle(Theme.inkMuted)
                }
            }
            ProgressTicks(ids: ticks.map(\.id), done: Set(progress.done.keys))
                .frame(height: 14)
                .accessibilityLabel("\(ticks.filter { progress.done[$0.id] != nil }.count) of \(ticks.count) done")
            Button {
                withAnimation(.snappy) { showDates.toggle() }
            } label: {
                Text("Japan \(trip.dates) ›").font(Theme.mono(12, .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.signalText)
            if showDates {
                DatePicker("First day", selection: Binding(
                    get: { trip.start },
                    set: { tripStart = $0.timeIntervalSince1970; if tripEnd == 0 { tripEnd = trip.end.timeIntervalSince1970 } }),
                           displayedComponents: .date)
                DatePicker("Last day", selection: Binding(
                    get: { trip.end },
                    set: { tripEnd = $0.timeIntervalSince1970; if tripStart == 0 { tripStart = trip.start.timeIntervalSince1970 } }),
                           in: trip.start..., displayedComponents: .date)
            }
        }
        .font(Theme.mono(13))
        .padding(.vertical, 6)
    }

    private var reminderSection: some View {
        SpecSection("Daily reminder") {
            Toggle("Remind me each day", isOn: Binding(
                get: { reminderOn },
                set: { on in
                    guard on else { reminderOn = false; return }
                    if CameraManager.isDemo { reminderOn = true; return }
                    ChallengeReminders.requestPermission { granted in
                        reminderOn = granted
                        notificationsDenied = !granted
                    }
                }))
            if reminderOn {
                DatePicker("At", selection: Binding(
                    get: { Calendar.current.date(bySettingHour: reminderMinutes / 60, minute: reminderMinutes % 60,
                                                 second: 0, of: .now) ?? .now },
                    set: {
                        let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                        reminderMinutes = (c.hour ?? 8) * 60 + (c.minute ?? 30)
                    }), displayedComponents: .hourAndMinute)
            }
        } footer: {
            Text(notificationsDenied
                 ? "Notifications are off for X-T50 Coach. Turn them on in the iPhone's Settings app, under Notifications."
                 : "One notification a day naming that day's challenge, at the same clock time in Sydney and in Japan, until the trip ends.")
        }
    }

    private var prepSection: some View {
        let done = Challenge.prep.filter { progress.done[$0.id] != nil }.count
        let next = trip.daysUntil() > 0 ? progress.next : nil
        return SpecSection("Before you go · \(done) of \(Challenge.prep.count)") {
            ForEach(Challenge.prep) { row($0, isToday: next == $0) }
        } footer: {
            Text("A different kind of scene each time, around Sydney. Take the photo on your X-T50, then pick it here: the app checks the settings saved in the photo and how bright it came out. Any order; \"Today\" marks the first one not done yet.")
        }
    }

    private var japanSection: some View {
        let done = Challenge.japan.filter { progress.done[$0.id] != nil }.count
        let today = trip.day().flatMap(Trip.challenge(forDay:))
        return SpecSection("In Japan · \(done) of \(Challenge.japan.count)") {
            ForEach(Challenge.japan) { row($0, isToday: today == $0) }
        } footer: {
            Text("One for each day, \(trip.dates), written to work wherever you are that day. The day's challenge is marked \"Today\", shown on the coach screen and named in the reminder; you can do any of them on any day.")
        }
    }

    private func row(_ challenge: Challenge, isToday: Bool) -> some View {
        Button { openID = challenge.id } label: {
            HStack {
                ChallengeRow(challenge: challenge, done: progress.done[challenge.id] != nil,
                             isNext: isToday, settings: progress.settings[challenge.id])
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.inkMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Screenshots: sample progress and trip dates relative to the day the screenshots are taken.
/// `-demoChallenges N` marks the first N prep challenges done, one a day up to today, with the trip 16 days out.
/// `-demoJapanDay D` puts today on day D in Japan, with every prep challenge and the days before D done.
/// `-demoReminder YES` turns the daily reminder on (without asking iOS).
enum ChallengeDemo {
    static func apply(_ defaults: UserDefaults = .standard) {
        let n = defaults.integer(forKey: "demoChallenges")
        let japanDay = defaults.integer(forKey: "demoJapanDay")
        guard n > 0 || japanDay > 0 else { return }
        let cal = Calendar.current
        let samples = ["f/8 · 1/250 · ISO 125", "f/5.6 · 1/500 · ISO 200", "f/3.5 · 1/320 · ISO 125",
                       "f/11 · 1/125 · ISO 200", "f/4 · 1/1000 · ISO 400", "f/16 · 1/4 · ISO 125"]
        var p = ChallengeProgress()
        let prepDone = japanDay > 0 ? Challenge.prep.count : min(n, Challenge.prep.count)
        let start: Date
        if japanDay > 0 {
            start = cal.date(byAdding: .day, value: 1 - japanDay, to: .now)!
            for d in 1..<japanDay {
                let c = Challenge.japan[d - 1]
                p.done[c.id] = cal.date(byAdding: .day, value: d - 1, to: start)!
                p.settings[c.id] = samples[(d + 2) % samples.count]
            }
        } else {
            start = cal.date(byAdding: .day, value: 16, to: .now)!
        }
        for i in 0..<prepDone {
            let back = japanDay > 0 ? japanDay + prepDone - i : prepDone - 1 - i
            p.done[i + 1] = cal.date(byAdding: .day, value: -back, to: .now)!
            p.settings[i + 1] = samples[i % samples.count]
        }
        defaults.set(p.stored, forKey: "challengeProgress")
        defaults.set(start.timeIntervalSince1970, forKey: "tripStart")
        defaults.set(cal.date(byAdding: .day, value: 14, to: start)!.timeIntervalSince1970, forKey: "tripEnd")
        defaults.set(defaults.bool(forKey: "demoReminder"), forKey: ChallengeReminders.onKey)
    }
}

/// One square tick per challenge, filled when done.
private struct ProgressTicks: View {
    let ids: [Int]
    let done: Set<Int>

    var body: some View {
        HStack(spacing: 3) {
            ForEach(ids, id: \.self) { id in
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
            Text(challenge.label)
                .font(Theme.mono(12, .bold))
                .frame(width: 34, height: 22)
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
        .accessibilityValue(done ? "Done" : isNext ? "Today" : "")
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
        .navigationTitle(challenge.screenTitle)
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

/// Coach-sheet card: today's challenge, at home or in Japan, one tap from the plan.
struct ChallengeCard: View {
    let onOpen: () -> Void
    @AppStorage("challengeProgress") private var stored = ""
    @AppStorage("tripStart") private var tripStart = 0.0
    @AppStorage("tripEnd") private var tripEnd = 0.0

    var body: some View {
        let progress = ChallengeProgress(stored)
        let trip = Trip(stored: tripStart, tripEnd)
        let streak = progress.streak()
        Button(action: onOpen) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let day = trip.day() {
                        let challenge = Trip.challenge(forDay: day)
                        Text("JAPAN · DAY \(day) OF \(trip.length())").font(Theme.mono(11, .bold)).foregroundStyle(Theme.inkMuted)
                        Text(challenge?.title ?? "Free day: redo any challenge").font(Theme.mono(16, .bold)).foregroundStyle(Theme.ink)
                        Text(challenge.map { progress.done[$0.id] != nil } == true ? "Done today ✓" : "\(streak) day streak")
                            .font(Theme.mono(11)).foregroundStyle(Theme.signalText)
                    } else if trip.isOver() {
                        let done = Challenge.japan.filter { progress.done[$0.id] != nil }.count
                        Text("CHALLENGES").font(Theme.mono(11, .bold)).foregroundStyle(Theme.inkMuted)
                        Text("\(done) of \(Challenge.japan.count) Japan days shot").font(Theme.mono(16, .bold)).foregroundStyle(Theme.ink)
                    } else {
                        let done = Challenge.prep.filter { progress.done[$0.id] != nil }.count
                        let left = trip.daysUntil()
                        Text("TODAY'S CHALLENGE · \(done)/\(Challenge.prep.count)")
                            .font(Theme.mono(11, .bold)).foregroundStyle(Theme.inkMuted)
                        Text(progress.next?.title ?? "All done. Pack the camera.")
                            .font(Theme.mono(16, .bold)).foregroundStyle(Theme.ink)
                        Text("\(left == 1 ? "1 day" : "\(left) days") to Japan · \(streak) day streak")
                            .font(Theme.mono(11)).foregroundStyle(Theme.signalText)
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
