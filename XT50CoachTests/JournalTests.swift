import XCTest
@testable import XT50Coach

final class JournalTests: XCTestCase {
    func entry(_ minutesAgo: Double, from now: Date) -> JournalEntry {
        JournalEntry(date: now.addingTimeInterval(-minutesAgo * 60), ev: 12, shot: "landscape", lens: "XF",
                     aperture: 8, shutter: 1.0 / 250, iso: 200, flash: nil, spot: false)
    }

    func testPhotoPairsWithLatestEntryBeforeIt() {
        let now = Date()
        let a = entry(30, from: now), b = entry(10, from: now), c = entry(-10, from: now)
        let match = Journal.entry(for: now, in: [a, b, c])
        XCTAssertEqual(match?.id, b.id)
    }

    func testAMinuteOfClockSlack() {
        let now = Date()
        let later = entry(-0.5, from: now)   // saved 30 s after the photo's timestamp
        XCTAssertEqual(Journal.entry(for: now, in: [later])?.id, later.id)
    }

    func testNothingFromTheDayBefore() {
        let now = Date()
        XCTAssertNil(Journal.entry(for: now, in: [entry(13 * 60, from: now)]))
        XCTAssertNil(Journal.entry(for: now, in: []))
    }

    func testSettingsDifference() {
        var e = entry(0, from: Date())
        XCTAssertNil(e.settingsDifference)
        e.paired = .init(title: "", aperture: 8, shutter: 1.0 / 125, iso: 200, error: 1, date: nil)
        XCTAssertEqual(e.settingsDifference!, 1, accuracy: 1e-9)
        e.paired = .init(title: "", aperture: 5.6, shutter: 1.0 / 250, iso: 100, error: 0, date: nil)
        XCTAssertEqual(e.settingsDifference!, 0, accuracy: 0.05)
    }

    func testCodableRoundTrip() throws {
        var e = entry(5, from: Date(timeIntervalSince1970: 1_800_000_000))
        e.paired = .init(title: "f/8 · 1/125 · ISO 200", aperture: 8, shutter: 1.0 / 125, iso: 200, error: -0.4, date: nil)
        let data = try JSONEncoder().encode([e])
        XCTAssertEqual(try JSONDecoder().decode([JournalEntry].self, from: data), [e])
        XCTAssertEqual(e.settingsTitle, "f/8 · 1/250 · ISO 200")
        XCTAssertEqual(e.shotType, .landscape)
    }
}
