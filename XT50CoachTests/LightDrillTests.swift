import XCTest
@testable import XT50Coach

final class LightDrillTests: XCTestCase {
    func testBands() {
        XCTAssertEqual(LightBand.of(15), .sun)
        XCTAssertEqual(LightBand.of(14), .sun)
        XCTAssertEqual(LightBand.of(12), .hazy)
        XCTAssertEqual(LightBand.of(11), .shade)
        XCTAssertEqual(LightBand.of(6), .indoorBright)
        XCTAssertEqual(LightBand.of(4), .indoorDim)
        XCTAssertEqual(LightBand.of(0), .nightStreet)
        XCTAssertEqual(LightBand.of(-6), .moon)
        for band in LightBand.allCases { XCTAssertEqual(LightBand.of(band.representativeEV), band) }
    }

    func testScoring() {
        XCTAssertEqual(LightScoring.score(guess: .sun, ev: 15), 10)
        XCTAssertEqual(LightScoring.score(guess: .hazy, ev: 15), 5)
        XCTAssertEqual(LightScoring.score(guess: .shade, ev: 15), 0)
        XCTAssertEqual(LightScoring.score(guess: .indoorBright, ev: 4), 5)
    }

    func testSunny16() {
        // EV 15 at ISO 100: f/16 at about 1/125.
        XCTAssertEqual(LightScoring.sunny16Shutter(ev: 15), 1.0 / 125, accuracy: 1e-6)
        XCTAssertEqual(LightScoring.sunny16Shutter(ev: 13), 1.0 / 30, accuracy: 1e-6)
    }

    func testEveryPracticeSceneHasABand() {
        let bands = Set(PracticeScenario.all.map { LightBand.of($0.ev) })
        XCTAssertGreaterThanOrEqual(bands.count, 5)
    }
}
