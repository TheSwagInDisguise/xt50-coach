import XCTest
@testable import XT50Coach

final class PracticeTests: XCTestCase {
    let kit = lens("xf1650")

    func testPerfectGuessScores100() {
        for s in PracticeScenario.all {
            let a = ExposureEngine.recommend(ev: s.ev, shot: s.shot, lens: kit)
            XCTAssertEqual(PracticeScoring.score(n: a.aperture, t: a.shutter, iso: a.iso, answer: a, shot: s.shot), 100, s.title)
        }
    }

    func testSameBrightnessWrongPriorityLosesKeyPoints() {
        // Portrait at f/2.8 1/640 ISO 125; the same exposure at f/8 has the wrong depth of field.
        let a = ExposureEngine.recommend(ev: 12, shot: .portrait, lens: kit)
        let score = PracticeScoring.score(n: 8, t: a.shutter * 8, iso: a.iso, answer: a, shot: .portrait)
        XCTAssertTrue((58...60).contains(score), "\(score)")
    }

    func testTwoStopsOffLosesBrightnessPoints() {
        let a = ExposureEngine.recommend(ev: 12, shot: .action, lens: kit)
        let score = PracticeScoring.score(n: a.aperture, t: a.shutter, iso: a.iso * 4, answer: a, shot: .action)
        XCTAssertEqual(score, 40)
    }

    func testKeySettings() {
        XCTAssertEqual(PracticeScoring.key(for: .action), .shutter)
        XCTAssertEqual(PracticeScoring.key(for: .astro), .shutter)
        XCTAssertEqual(PracticeScoring.key(for: .night), .iso)
        XCTAssertEqual(PracticeScoring.key(for: .landscape), .aperture)
    }

    func testScenariosAreDistinctAndCoverEveryShotType() {
        XCTAssertEqual(Set(PracticeScenario.all.map(\.id)).count, PracticeScenario.all.count)
        XCTAssertEqual(Set(PracticeScenario.all.map(\.shot)), Set(ShotType.allCases))
    }
}
