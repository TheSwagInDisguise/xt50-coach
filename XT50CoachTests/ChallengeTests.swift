import XCTest
@testable import XT50Coach

final class ChallengeTests: XCTestCase {
    private let kit = Lens.all.first { $0.id == "xc1545" }!

    private func facts(n: Double = 8, t: Double = 1.0 / 250, iso: Double = 125, focal: Double? = 15,
                       error: Double = 0, flash: Bool = false, highlights: Double = 0,
                       program: Int? = 1) -> ShotFacts {
        ShotFacts(model: "X-T50", n: n, t: t, iso: iso, focal: focal, error: error, flash: flash,
                  highlights: highlights, program: program, date: nil)
    }

    private func passes(_ f: ShotFacts, _ req: Requirement, lens: Lens? = nil) -> Bool {
        Challenge.check(f, against: [req], lens: lens ?? kit)[0].passed
    }

    func testChallengeSets() {
        XCTAssertEqual(Challenge.prep.map(\.id), Array(1...22))
        XCTAssertEqual(Challenge.japan.map(\.id), Array(101...115))
        XCTAssertTrue(Challenge.all.allSatisfy { $0.requirements.contains(.manualMode) })
        XCTAssertEqual(Set(Challenge.all.map(\.title)).count, Challenge.all.count)
        XCTAssertEqual(Challenge.prep[6].label, "07")
        XCTAssertEqual(Challenge.japan[2].label, "D3")
        XCTAssertEqual(Challenge.japan[2].screenTitle, "Japan day 3")
    }

    func testManualMode() {
        XCTAssertTrue(passes(facts(program: 1), .manualMode))
        XCTAssertFalse(passes(facts(program: 3), .manualMode))
        XCTAssertEqual(Challenge.check(facts(program: 3), against: [.manualMode], lens: kit)[0].actual, "A")
        // Older files without the field aren't held against the photographer.
        XCTAssertTrue(passes(facts(program: nil), .manualMode))
    }

    func testExposureAndShutter() {
        XCTAssertTrue(passes(facts(error: 0.25), .exposure(-0.3...0.3)))
        XCTAssertFalse(passes(facts(error: -0.4), .exposure(-0.3...0.3)))
        XCTAssertTrue(passes(facts(t: 1.0 / 500), .shutterAtMost(1.0 / 500)))
        XCTAssertFalse(passes(facts(t: 1.0 / 250), .shutterAtMost(1.0 / 500)))
        XCTAssertTrue(passes(facts(t: 1.0 / 8), .shutterAtLeast(1.0 / 8)))
        XCTAssertFalse(passes(facts(t: 1.0 / 15), .shutterAtLeast(1.0 / 8)))
        // EXIF rounds 1/30 to 0.033: still counts.
        XCTAssertTrue(passes(facts(t: 0.033), .shutterAtLeast(1.0 / 30)))
    }

    func testApertureAndISO() {
        XCTAssertTrue(passes(facts(n: 8), .apertureAtLeast(8)))
        XCTAssertFalse(passes(facts(n: 5.6), .apertureAtLeast(8)))
        XCTAssertTrue(passes(facts(iso: 200), .isoAtMost(200)))
        XCTAssertFalse(passes(facts(iso: 400), .isoAtMost(200)))
        XCTAssertTrue(passes(facts(iso: 1600), .isoAtLeast(1600)))
        XCTAssertFalse(passes(facts(iso: 1250), .isoAtLeast(1600)))
    }

    func testWideOpenFollowsTheZoom() {
        XCTAssertTrue(passes(facts(n: 3.5, focal: 15), .wideOpen))
        XCTAssertFalse(passes(facts(n: 5.6, focal: 15), .wideOpen))
        XCTAssertTrue(passes(facts(n: 5.6, focal: 45), .wideOpen))
    }

    func testZoomEnds() {
        XCTAssertTrue(passes(facts(focal: 45), .teleEnd))
        XCTAssertTrue(passes(facts(focal: 42), .teleEnd))
        XCTAssertFalse(passes(facts(focal: 33), .teleEnd))
        XCTAssertTrue(passes(facts(focal: 15), .wideEnd))
        XCTAssertFalse(passes(facts(focal: 23), .wideEnd))
        // A prime has no ends to reach.
        let prime = Lens(id: "p", name: "35mm", widest: 2, focal: 35, shortest: 35, hasRing: true, widestTele: 2)
        XCTAssertTrue(passes(facts(focal: 35), .teleEnd, lens: prime))
    }

    func testSunny16() {
        XCTAssertTrue(passes(facts(n: 16, t: 1.0 / 125, iso: 125), .sunny16))
        XCTAssertTrue(passes(facts(n: 16, t: 1.0 / 250, iso: 200), .sunny16))
        XCTAssertFalse(passes(facts(n: 16, t: 1.0 / 500, iso: 125), .sunny16))
        XCTAssertFalse(passes(facts(n: 11, t: 1.0 / 125, iso: 125), .sunny16))
    }

    func testFlashAndHighlights() {
        XCTAssertTrue(passes(facts(flash: true), .flash(true)))
        XCTAssertFalse(passes(facts(flash: true), .flash(false)))
        XCTAssertTrue(passes(facts(highlights: 0.005), .highlightsAtMost(0.01)))
        XCTAssertFalse(passes(facts(highlights: 0.03), .highlightsAtMost(0.01)))
    }

    func testCameraModel() {
        XCTAssertTrue(facts().isXT50)
        var other = facts()
        other.model = "iPhone 16 Pro"
        XCTAssertFalse(other.isXT50)
    }

    func testProgressRoundTripAndNext() {
        var p = ChallengeProgress()
        p.done[1] = Date(timeIntervalSince1970: 1_000_000)
        p.settings[1] = "f/8 · 1/250 · ISO 125"
        p.done[3] = Date(timeIntervalSince1970: 2_000_000)
        let back = ChallengeProgress(p.stored)
        XCTAssertEqual(back, p)
        XCTAssertEqual(back.next?.id, 2)
    }

    func testStreak() {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: today)! }
        var p = ChallengeProgress()
        XCTAssertEqual(p.streak(today: today, calendar: cal), 0)
        p.done = [1: day(-2), 2: day(-1), 3: day(0)]
        XCTAssertEqual(p.streak(today: today, calendar: cal), 3)
        // Nothing yet today: yesterday's run still counts.
        p.done = [1: day(-2), 2: day(-1)]
        XCTAssertEqual(p.streak(today: today, calendar: cal), 2)
        p.done = [1: day(-3)]
        XCTAssertEqual(p.streak(today: today, calendar: cal), 0)
        XCTAssertEqual(ChallengeProgress.daysLeft(until: day(20), from: today, calendar: cal), 20)
    }

    // MARK: Trip and reminders

    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    private func date(_ m: Int, _ d: Int, _ h: Int = 12, year: Int = 2027) -> Date {
        cal.date(from: DateComponents(year: year, month: m, day: d, hour: h))!
    }

    private var trip: Trip { Trip(start: date(1, 14, 0), end: date(1, 28, 0)) }

    func testTripDays() {
        XCTAssertEqual(trip.length(calendar: cal), 15)
        XCTAssertEqual(trip.daysUntil(from: date(12, 15, year: 2026), calendar: cal), 30)
        XCTAssertNil(trip.day(on: date(1, 13), calendar: cal))
        XCTAssertEqual(trip.day(on: date(1, 14), calendar: cal), 1)
        XCTAssertEqual(trip.day(on: date(1, 28, 23), calendar: cal), 15)
        XCTAssertNil(trip.day(on: date(1, 29), calendar: cal))
        XCTAssertTrue(trip.isOver(on: date(1, 29), calendar: cal))
        XCTAssertEqual(Trip.challenge(forDay: 1)?.id, 101)
        XCTAssertEqual(Trip.challenge(forDay: 15)?.id, 115)
        XCTAssertNil(Trip.challenge(forDay: 16))
        // An end before the start is pulled up to it.
        XCTAssertEqual(Trip(start: date(1, 14), end: date(1, 10)).length(calendar: cal), 1)
    }

    func testReminderPlanBeforeAndDuringTrip() {
        var progress = ChallengeProgress()
        progress.done[1] = date(12, 14, year: 2026)
        // 8:30 has passed on the 15th at noon, so the first reminder is the 16th.
        let items = ChallengeReminders.plan(progress: progress, trip: trip, minutes: 8 * 60 + 30,
                                            now: date(12, 15, year: 2026), calendar: cal)
        XCTAssertEqual(items.first?.id, "challenge-2026-12-16")
        XCTAssertEqual(items.first?.when.hour, 8)
        XCTAssertEqual(items.first?.when.minute, 30)
        XCTAssertNil(items.first?.when.timeZone)
        XCTAssertEqual(items.first?.title, "Today's challenge: \(Challenge.prep[1].title)")
        XCTAssertTrue(items.first!.body.hasPrefix("29 days to Japan."))
        // Then the next undone challenge each day, and every day of the trip, ending on the last one.
        XCTAssertEqual(items[1].title, "Today's challenge: \(Challenge.prep[2].title)")
        XCTAssertEqual(items.last?.id, "challenge-2027-01-28")
        XCTAssertEqual(items.last?.title, "Japan day 15")
        let japanDay1 = items.first { $0.id == "challenge-2027-01-14" }
        XCTAssertEqual(japanDay1?.title, "Japan day 1")
        XCTAssertTrue(japanDay1!.body.hasPrefix(Challenge.japan[0].title))
        XCTAssertEqual(items.count, 44)
    }

    func testReminderPlanToday() {
        // Before the reminder time, today counts; prep runs out and the countdown carries on.
        var progress = ChallengeProgress()
        for c in Challenge.prep { progress.done[c.id] = date(1, 1) }
        let items = ChallengeReminders.plan(progress: progress, trip: trip, minutes: 18 * 60,
                                            now: date(1, 12, 9), calendar: cal)
        XCTAssertEqual(items.map(\.id), ["challenge-2027-01-12", "challenge-2027-01-13"] +
                       (14...28).map { "challenge-2027-01-\($0)" })
        XCTAssertEqual(items[0].title, "2 days to Japan")
        XCTAssertEqual(items[1].title, "1 day to Japan")
        XCTAssertTrue(ChallengeReminders.plan(progress: progress, trip: trip, minutes: 600,
                                              now: date(1, 29), calendar: cal).isEmpty)
    }
}
