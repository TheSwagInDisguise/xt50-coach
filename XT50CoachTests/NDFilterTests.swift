import XCTest
@testable import XT50Coach

final class NDFilterTests: XCTestCase {
    func testEachStopDoublesTheTime() {
        XCTAssertEqual(NDFilter.shutter(base: 1.0 / 320, stops: 3), 1.0 / 40, accuracy: 1e-9)
        XCTAssertEqual(NDFilter.shutter(base: 1.0 / 320, stops: 6), 0.2, accuracy: 1e-9)
        XCTAssertEqual(NDFilter.shutter(base: 1.0 / 320, stops: 10), 3.2, accuracy: 1e-9)
    }

    func testSnapsToTimedSpeedsUpTo30s() {
        XCTAssertEqual(NDFilter.settable(3.2), 3)
        XCTAssertEqual(NDFilter.settable(30), 30)
        XCTAssertNil(NDFilter.settable(64))
    }

    func testDurationLabels() {
        XCTAssertEqual(NDFilter.duration(1.0 / 40), "1/40")
        XCTAssertEqual(NDFilter.duration(3.2), "3s")
        XCTAssertEqual(NDFilter.duration(64), "64s")
        XCTAssertEqual(NDFilter.duration(256), "4 min")
    }

    func testEffectGetsSmootherWithTime() {
        XCTAssertEqual(NDFilter.effect(1.0 / 125), "barely changes the look")
        XCTAssertEqual(NDFilter.effect(2), "silky water")
        XCTAssertEqual(NDFilter.effect(60), "glassy water, smooth sky")
    }
}
