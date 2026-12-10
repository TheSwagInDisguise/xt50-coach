import XCTest
@testable import XT50Coach

final class ActionSubjectTests: XCTestCase {
    private let kit = lens("xf1650").at(16)

    func testDefaultIsSport() {
        let a = ExposureEngine.recommend(ev: 12, shot: .action, lens: kit)
        let b = ExposureEngine.recommend(ev: 12, shot: .action, lens: kit, subject: .sport)
        XCTAssertEqual(a, b)
        XCTAssertLessThanOrEqual(a.shutter, 1.0 / 1000 * 1.01)
    }

    func testSlowerSubjectsGetSlowerShutterAndLowerISO() {
        // EV 10: dim enough that 1/1000 needs a raised ISO.
        let walking = ExposureEngine.recommend(ev: 10, shot: .action, lens: kit, subject: .walking)
        let sport = ExposureEngine.recommend(ev: 10, shot: .action, lens: kit, subject: .sport)
        XCTAssertEqual(walking.shutter, 1.0 / 250, accuracy: 1e-6)
        XCTAssertLessThan(walking.iso, sport.iso)
        XCTAssertTrue(walking.reasoning.contains("people walking"))
    }

    func testFastSubjectsNeedAtLeast1_2000() {
        let fast = ExposureEngine.recommend(ev: 14, shot: .action, lens: kit, subject: .fast)
        XCTAssertLessThanOrEqual(fast.shutter, 1.0 / 2000 * 1.01)
    }

    func testSubjectOnlyAffectsAction() {
        XCTAssertEqual(ExposureEngine.recommend(ev: 12, shot: .portrait, lens: kit, subject: .fast),
                       ExposureEngine.recommend(ev: 12, shot: .portrait, lens: kit))
    }

    func testShuttersGetFaster() {
        let ts = ActionSubject.allCases.map(\.shutter)
        XCTAssertEqual(ts, ts.sorted(by: >))
    }
}
