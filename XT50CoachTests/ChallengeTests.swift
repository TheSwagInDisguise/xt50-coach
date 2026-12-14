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

    func testTwentyChallengesInOrder() {
        XCTAssertEqual(Challenge.all.count, 20)
        XCTAssertEqual(Challenge.all.map(\.id), Array(1...20))
        XCTAssertTrue(Challenge.all.allSatisfy { $0.requirements.contains(.manualMode) })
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
}
