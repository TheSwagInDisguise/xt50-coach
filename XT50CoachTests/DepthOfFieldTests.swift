import XCTest
@testable import XT50Coach

final class DepthOfFieldTests: XCTestCase {
    func testHyperfocalDistance() {
        // H = f²/(N·c) + f with c = 0.02 mm.
        XCTAssertEqual(DepthOfField.hyperfocal(focal: 16, n: 8), 1.616, accuracy: 0.001)
        XCTAssertEqual(DepthOfField.hyperfocal(focal: 50, n: 2.8), 44.69, accuracy: 0.01)
    }

    func testPortraitZoneIsShallow() {
        let l = DepthOfField.limits(focal: 50, n: 2.8, distance: 2)
        XCTAssertEqual(l.near, 1.916, accuracy: 0.005)
        XCTAssertEqual(l.far ?? 0, 2.091, accuracy: 0.005)
    }

    func testBeyondHyperfocalReachesInfinity() {
        let l = DepthOfField.limits(focal: 16, n: 8, distance: 3)
        XCTAssertNil(l.far)
        XCTAssertLessThan(l.near, 3)
    }

    func testFocusAtHyperfocalIsSharpFromHalf() {
        let h = DepthOfField.hyperfocal(focal: 16, n: 8)
        let l = DepthOfField.limits(focal: 16, n: 8, distance: h)
        XCTAssertNil(l.far)
        XCTAssertEqual(l.near, h / 2, accuracy: 0.01)
    }

    func testNarrowerApertureDeepensZone() {
        let wide = DepthOfField.limits(focal: 35, n: 2, distance: 3)
        let narrow = DepthOfField.limits(focal: 35, n: 8, distance: 3)
        XCTAssertLessThan(narrow.near, wide.near)
        XCTAssertGreaterThan(narrow.far ?? .infinity, wide.far ?? 0)
    }

    func testDefaultDistances() {
        XCTAssertEqual(DepthOfField.defaultDistance(for: .portrait), 2)
        XCTAssertEqual(DepthOfField.defaultDistance(for: .action), 5)
        XCTAssertEqual(DepthOfField.defaultDistance(for: .landscape), 3)
    }

    func testFormat() {
        XCTAssertEqual(DepthOfField.format(1.616), "1.6 m")
        XCTAssertEqual(DepthOfField.format(44.69), "45 m")
    }
}
