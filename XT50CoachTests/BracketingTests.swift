import XCTest
@testable import XT50Coach

final class BracketingTests: XCTestCase {
    func rec(_ n: Double, _ t: Double, _ iso: Int) -> Recommendation {
        Recommendation(aperture: n, shutter: t, iso: iso, priority: "", reasoning: "", warnings: [])
    }

    func testShutterOnlyBracket() {
        let f = Bracketing.frames(for: rec(8, 1.0 / 250, 200))
        XCTAssertEqual(f.map(\.offset), [0, -2, 2])
        XCTAssertEqual(f[0].shutter, 1.0 / 250, accuracy: 1e-9)
        XCTAssertEqual(f[1].shutter, 1.0 / 1000, accuracy: 1e-9)
        XCTAssertEqual(f[2].shutter, 1.0 / 60, accuracy: 1e-9)
        XCTAssertEqual(f.map(\.iso), [200, 200, 200])
    }

    func testFastLimitMovesToISO() {
        // 1/2000 −2 stops wants 1/8000: the X-T50's mechanical shutter stops at 1/4000, so ISO drops a stop.
        let f = Bracketing.frames(for: rec(4, 1.0 / 2000, 400))
        XCTAssertEqual(f[1].shutter, 1.0 / 4000, accuracy: 1e-9)
        XCTAssertEqual(f[1].iso, 200)
    }

    func testSlowLimitMovesToISO() {
        let f = Bracketing.frames(for: rec(8, 15, 125))
        XCTAssertEqual(f[2].shutter, 30)
        XCTAssertEqual(f[2].iso, 250)
    }

    func testEveryFrameIsTheRightBrightness() {
        for t in [1.0 / 4000, 1.0 / 500, 1.0 / 30, 2, 30] {
            for iso in [125, 800, 12800] {
                let r = rec(5.6, t, iso)
                for frame in Bracketing.frames(for: r) {
                    let change = log2(frame.shutter / t) + log2(Double(frame.iso) / Double(iso))
                    // Only when both the shutter and the ISO have hit the camera's limits can a frame fall short.
                    let atLimits = (frame.shutter <= ExposureEngine.fastest * 1.01 || frame.shutter >= ExposureEngine.longest * 0.99)
                        && (frame.iso == 125 || frame.iso == 12800)
                    if !atLimits {
                        XCTAssertEqual(change, frame.offset, accuracy: 0.34, "t \(t) iso \(iso) offset \(frame.offset)")
                    }
                }
            }
        }
    }

    func testHighContrastThreshold() {
        XCTAssertFalse(Bracketing.isHighContrast(nil))
        XCTAssertFalse(Bracketing.isHighContrast(6))
        XCTAssertTrue(Bracketing.isHighContrast(9.5))
    }

    func testStepOnlyForMeteredPlans() {
        XCTAssertNotNil(Bracketing.step(for: rec(8, 1.0 / 250, 200)))
        let kit = lens("xf1650")
        XCTAssertNil(Bracketing.step(for: ExposureEngine.recommend(ev: -6, shot: .astro, lens: kit)))
        XCTAssertNil(Bracketing.step(for: ExposureEngine.recommendFlash(ev: 14, shot: .portrait, lens: kit)))
        let step = Bracketing.step(for: rec(8, 1.0 / 250, 200))!
        XCTAssertEqual(step.title, "Bracket: 1/250, 1/1000, 1/60")
        XCTAssertEqual(step.control, .shutterDial)
    }
}

final class ContrastTests: XCTestCase {
    func testFlatFrameHasNoContrast() {
        var h = [Int](repeating: 0, count: 256)
        h[128] = 1000
        XCTAssertEqual(CameraManager.contrastStops(histogram: h, samples: 1000)!, 0, accuracy: 1e-9)
    }

    func testDarkAndBrightHalves() {
        var h = [Int](repeating: 0, count: 256)
        h[10] = 500
        h[250] = 500
        let stops = CameraManager.contrastStops(histogram: h, samples: 1000)!
        XCTAssertEqual(stops, 2.2 * log2(250.0 / 10), accuracy: 1e-6)
        XCTAssertTrue(Bracketing.isHighContrast(stops))
    }

    func testBlackIsFloored() {
        var h = [Int](repeating: 0, count: 256)
        h[0] = 500
        h[255] = 500
        XCTAssertEqual(CameraManager.contrastStops(histogram: h, samples: 1000)!, 2.2 * log2(255.0 / 4), accuracy: 1e-6)
        XCTAssertNil(CameraManager.contrastStops(histogram: h, samples: 0))
    }
}
