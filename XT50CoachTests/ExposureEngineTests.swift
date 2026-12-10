import XCTest
@testable import XT50Coach

func lens(_ id: String) -> Lens { Lens.all.first { $0.id == id }! }

/// Stops the settings are off from a correct exposure of `ev` (positive = too bright).
func exposureError(_ r: Recommendation, ev: Double) -> Double {
    log2(r.shutter) + log2(Double(r.iso) / 100) + ev - 2 * log2(r.aperture)
}

/// The recommendation says it can't reach a correct exposure.
func isClipped(_ r: Recommendation) -> Bool {
    r.warnings.contains {
        $0.localizedCaseInsensitiveContains("too bright") || $0.localizedCaseInsensitiveContains("very dark")
            || $0.localizedCaseInsensitiveContains("too dark")
    }
}

final class ExposureEngineTests: XCTestCase {
    let kit = lens("xf1650")
    let shotsOnHand: [ShotType] = [.portrait, .landscape, .action, .everyday, .lowLight, .night]

    // MARK: Every shot type

    func testPortraitOpensWide() {
        let r = ExposureEngine.recommend(ev: 12, shot: .portrait, lens: kit)
        XCTAssertEqual(r.aperture, 2.8)
        XCTAssertEqual(r.shutter, 1.0 / 640, accuracy: 1e-9)
        XCTAssertEqual(r.iso, 125)
    }

    func testPortraitWithFastPrimeStopsAtF2() {
        let r = ExposureEngine.recommend(ev: 12, shot: .portrait, lens: lens("xf35"))
        XCTAssertEqual(r.aperture, 2.0)
    }

    func testLandscapeUsesF8() {
        let r = ExposureEngine.recommend(ev: 14, shot: .landscape, lens: kit)
        XCTAssertEqual(r.aperture, 8)
        XCTAssertEqual(r.shutter, 1.0 / 320, accuracy: 1e-9)
        XCTAssertEqual(r.iso, 125)
        XCTAssertTrue(r.warnings.isEmpty, "\(r.warnings)")
    }

    func testActionFreezesAt1000() {
        let r = ExposureEngine.recommend(ev: 12, shot: .action, lens: kit)
        XCTAssertEqual(r.shutter, 1.0 / 1000, accuracy: 1e-9)
        XCTAssertEqual(r.aperture, 2.8)
        XCTAssertEqual(r.iso, 200)
    }

    func testActionInBrightLightClosesDown() {
        let r = ExposureEngine.recommend(ev: 15, shot: .action, lens: kit)
        XCTAssertEqual(r.shutter, 1.0 / 1000, accuracy: 1e-9)
        XCTAssertEqual(r.aperture, 6.3)
        XCTAssertEqual(r.iso, 125)
    }

    func testEverydayUsesF56() {
        let r = ExposureEngine.recommend(ev: 10, shot: .everyday, lens: kit)
        XCTAssertEqual(r.aperture, 5.6)
        XCTAssertEqual(r.shutter, 1.0 / 250, accuracy: 1e-9)
        XCTAssertEqual(r.iso, 800)
    }

    func testLowLightRaisesISOAtHandheldLimit() {
        let r = ExposureEngine.recommend(ev: 8, shot: .lowLight, lens: kit)
        XCTAssertEqual(r.aperture, 2.8)
        XCTAssertEqual(r.shutter, 1.0 / 60, accuracy: 1e-9)
        XCTAssertEqual(r.iso, 200)
    }

    func testNightTripodKeepsBaseISO() {
        let r = ExposureEngine.recommend(ev: 3, shot: .night, lens: kit)
        XCTAssertEqual(r.aperture, 8)
        XCTAssertEqual(r.shutter, 6)
        XCTAssertEqual(r.iso, 125)
    }

    func testNightTripodOpensUpBeforeRaisingISO() {
        let r = ExposureEngine.recommend(ev: -4, shot: .night, lens: kit)
        XCTAssertEqual(r.aperture, 2.8)
        XCTAssertEqual(r.shutter, 30)
        XCTAssertEqual(r.iso, 400)
    }

    // MARK: Every value is one the camera can set, and correctly exposed unless it says otherwise

    func testSweepAllLensesShotsAndLight() {
        for lens in Lens.all {
            for shot in shotsOnHand {
                for step in -20...44 {
                    let ev = Double(step) / 2
                    let r = ExposureEngine.recommend(ev: ev, shot: shot, lens: lens)
                    let where_ = "\(lens.id) \(shot) EV \(ev)"
                    XCTAssertTrue(Scales.apertures.contains(r.aperture), where_)
                    XCTAssertGreaterThanOrEqual(r.aperture, lens.widest - 0.01, where_)
                    XCTAssertTrue(Scales.shutters.contains(r.shutter), where_)
                    XCTAssertTrue(Scales.isos.contains(r.iso), where_)
                    XCTAssertFalse(r.ignoresMeter, where_)
                    XCTAssertNil(r.flash, where_)
                    if !isClipped(r) {
                        XCTAssertEqual(exposureError(r, ev: ev), 0, accuracy: 0.6, where_)
                    }
                }
            }
        }
    }

    // MARK: Extremes

    func testVeryBrightStopsDownAndWarns() {
        let r = ExposureEngine.recommend(ev: 18, shot: .landscape, lens: kit)
        XCTAssertEqual(r.shutter, 1.0 / 4000, accuracy: 1e-9)
        XCTAssertEqual(r.aperture, 9)
        XCTAssertTrue(r.warnings.contains { $0.contains("Too bright") })
    }

    func testBeyondF22WarnsForEveryShot() {
        for shot in shotsOnHand {
            let r = ExposureEngine.recommend(ev: 22, shot: shot, lens: kit)
            XCTAssertEqual(r.aperture, 22, "\(shot)")
            XCTAssertTrue(isClipped(r), "\(shot): \(r.warnings)")
        }
    }

    func testVeryDarkHandheldMaxesISOAndWarns() {
        let r = ExposureEngine.recommend(ev: -2, shot: .lowLight, lens: kit)
        XCTAssertEqual(r.iso, 12800)
        XCTAssertEqual(r.aperture, 2.8)
        XCTAssertTrue(r.warnings.contains { $0.contains("very dark") })
    }

    func testTooDarkForTripodWarns() {
        let r = ExposureEngine.recommend(ev: -10, shot: .night, lens: kit)
        XCTAssertEqual(r.shutter, 30)
        XCTAssertEqual(r.iso, 12800)
        XCTAssertTrue(isClipped(r), "\(r.warnings)")
    }

    func testPlentyOfLightForTripodSaysSo() {
        let r = ExposureEngine.recommend(ev: 14, shot: .night, lens: kit)
        XCTAssertTrue(r.warnings.contains { $0.contains("don't really need a tripod") })
    }

    func testZoomWarnsWhenApertureNeedsWideEnd() {
        let r = ExposureEngine.recommend(ev: 12, shot: .portrait, lens: kit)
        XCTAssertTrue(r.warnings.contains { $0.contains("zoomed out") })
        let prime = ExposureEngine.recommend(ev: 12, shot: .portrait, lens: lens("xf35"))
        XCTAssertFalse(prime.warnings.contains { $0.contains("zoomed out") })
    }

    func testSlowShutterWarnsAboutHandHolding() {
        let r = ExposureEngine.recommend(ev: -2, shot: .lowLight, lens: kit)
        XCTAssertTrue(r.warnings.contains { $0.contains("hand-holding") })
    }

    // MARK: Astro

    func testAstroDarkSky() {
        let r = ExposureEngine.recommend(ev: -6, shot: .astro, lens: kit)
        XCTAssertTrue(r.ignoresMeter)
        XCTAssertEqual(r.aperture, 2.8)
        XCTAssertEqual(r.shutter, 13)   // 300 / (16mm × 1.5) = 12.5 s
        XCTAssertEqual(r.iso, 4000)
        XCTAssertTrue(r.warnings.contains { $0.contains("Zoom out to 16mm") })
    }

    func testAstroBelowMeterRangeUsesDarkSky() {
        let r = ExposureEngine.recommend(ev: -10, shot: .astro, lens: kit)
        XCTAssertEqual(r.shutter, 13)
        XCTAssertEqual(r.iso, 5000)
    }

    func testAstroShutterNeverExceedsTrailLimit() {
        for lens in Lens.all {
            for ev in stride(from: -12.0, through: 4, by: 1) {
                let r = ExposureEngine.recommend(ev: ev, shot: .astro, lens: lens)
                let limit = min(25, 300 / (lens.shortest * 1.5))
                XCTAssertLessThanOrEqual(r.shutter, limit * 1.05, "\(lens.id) EV \(ev)")
                XCTAssertEqual(r.aperture, Scales.nearest(lens.widest, in: Scales.apertures), "\(lens.id)")
                if ev < -3 { XCTAssertGreaterThanOrEqual(r.iso, 1600, "\(lens.id) EV \(ev)") }
            }
        }
    }

    func testAstroLongLensWarns() {
        let r = ExposureEngine.recommend(ev: -6, shot: .astro, lens: lens("xf70300"))
        XCTAssertEqual(r.iso, 12800)
        XCTAssertTrue(r.warnings.contains { $0.contains("Even ISO") })
        XCTAssertTrue(r.warnings.contains { $0.contains("stars trail") })
    }

    func testAstroInBrightLightShortensExposure() {
        let r = ExposureEngine.recommend(ev: 8, shot: .astro, lens: kit)
        XCTAssertEqual(r.iso, 125)
        XCTAssertEqual(r.shutter, 1.0 / 40, accuracy: 1e-9)
        XCTAssertTrue(r.warnings.contains { $0.contains("a lot of light") })
    }

    // MARK: Flash

    func testFlashReachFormula() {
        XCTAssertEqual(ExposureEngine.flashReach(aperture: 3.9, iso: 100), 1, accuracy: 1e-9)
        XCTAssertEqual(ExposureEngine.flashReach(aperture: 2.8, iso: 400), 3.9 * 2 / 2.8, accuracy: 1e-9)
    }

    func testFillFlashInDaylightHoldsSyncSpeed() {
        let r = ExposureEngine.recommendFlash(ev: 14, shot: .portrait, lens: kit)
        XCTAssertEqual(r.flash?.role, .fill)
        XCTAssertEqual(r.flash?.mode, "STANDARD")
        XCTAssertEqual(r.flash?.compensation, -1)
        XCTAssertEqual(r.shutter, ExposureEngine.flashSync, accuracy: 1e-9)
        XCTAssertEqual(r.aperture, 11)
        XCTAssertEqual(r.iso, 125)
        XCTAssertEqual(r.meterBias, 0)
        XCTAssertTrue(r.warnings.contains { $0.contains("can't sync faster") })
    }

    func testFillFlashTooBright() {
        let r = ExposureEngine.recommendFlash(ev: 18, shot: .portrait, lens: kit)
        XCTAssertEqual(r.flash?.role, .fill)
        XCTAssertEqual(r.aperture, 22)
        XCTAssertTrue(r.warnings.contains { $0.contains("Too bright to use the flash") })
        XCTAssertTrue(r.warnings.contains { $0.contains("only reaches") })
    }

    func testMainFlashIndoors() {
        let r = ExposureEngine.recommendFlash(ev: 7, shot: .portrait, lens: kit)
        XCTAssertEqual(r.flash?.role, .main)
        XCTAssertEqual(r.aperture, 2.8)
        XCTAssertEqual(r.shutter, 1.0 / 60, accuracy: 1e-9)
        XCTAssertEqual(r.iso, 200)
        XCTAssertEqual(r.flash?.reach ?? 0, 1.97, accuracy: 0.01)
        XCTAssertLessThan(r.meterBias, 0)
    }

    func testSlowSyncOnTripod() {
        let r = ExposureEngine.recommendFlash(ev: 3, shot: .night, lens: kit)
        XCTAssertEqual(r.flash?.role, .slowSync)
        XCTAssertEqual(r.flash?.mode, "SLOW SYNC.")
        XCTAssertEqual(r.aperture, 4)
        XCTAssertEqual(r.shutter, 0.5)
        XCTAssertEqual(r.iso, 400)
        XCTAssertTrue(r.warnings.contains { $0.contains("Use a tripod") })
    }

    func testFlashNeverExceedsSyncSpeed() {
        for lens in Lens.all {
            for shot in ShotType.allCases {
                for ev in stride(from: -6.0, through: 20, by: 1) {
                    let r = ExposureEngine.recommendFlash(ev: ev, shot: shot, lens: lens)
                    let where_ = "\(lens.id) \(shot) EV \(ev)"
                    XCTAssertNotNil(r.flash, where_)
                    XCTAssertGreaterThanOrEqual(r.shutter, ExposureEngine.flashSync * 0.99, where_)
                    XCTAssertGreaterThanOrEqual(r.aperture, lens.widest - 0.01, where_)
                    XCTAssertTrue(Scales.isos.contains(r.iso), where_)
                    XCTAssertGreaterThanOrEqual(r.meterBias, -3, where_)
                    XCTAssertLessThanOrEqual(r.meterBias, 0, where_)
                    if let flash = r.flash {
                        XCTAssertEqual(flash.reach, ExposureEngine.flashReach(aperture: r.aperture, iso: r.iso), accuracy: 1e-9)
                        if flash.role == .slowSync { XCTAssertTrue(shot == .night || shot == .astro, where_) }
                    }
                }
            }
        }
    }

    // MARK: Helpers

    func testStopsBetweenSettings() {
        let a = (n: 2.8, t: 1.0 / 125, iso: 400.0)
        let b = (n: 5.6, t: 1.0 / 125, iso: 400.0)
        XCTAssertEqual(ExposureEngine.stops(a, vs: b), 2, accuracy: 1e-9)
        XCTAssertEqual(ExposureEngine.stops((n: 4, t: 1.0 / 60, iso: 200), vs: (n: 4, t: 1.0 / 125, iso: 100)), 2.06, accuracy: 0.01)
    }

    func testLabels() {
        XCTAssertEqual(Scales.shutterLabel(1.0 / 250), "1/250")
        XCTAssertEqual(Scales.shutterLabel(2.5), "2.5s")
        XCTAssertEqual(Scales.shutterLabel(30), "30s")
        XCTAssertEqual(Scales.shutterLabel(0.6), "0.6s")
        XCTAssertEqual(Scales.apertureLabel(2.8), "f/2.8")
        XCTAssertEqual(Scales.apertureLabel(11), "f/11")
        XCTAssertEqual(Scales.apertureLabel(8), "f/8")
    }
}
