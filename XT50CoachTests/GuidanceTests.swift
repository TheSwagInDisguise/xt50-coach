import XCTest
@testable import XT50Coach

final class GuidanceTests: XCTestCase {
    let kit = lens("xf1650")
    let xc = lens("xc1545")

    func rec(_ n: Double, _ t: Double, _ iso: Int, flash: FlashPlan? = nil, ignoresMeter: Bool = false) -> Recommendation {
        Recommendation(aperture: n, shutter: t, iso: iso, priority: "", reasoning: "", warnings: [],
                       ignoresMeter: ignoresMeter, flash: flash)
    }

    func titles(_ steps: [ControlStep]) -> [String] { steps.map(\.title) }

    // MARK: Shutter speed dial position

    func testDialSnapsToNearestFullStop() {
        XCTAssertEqual(Guidance.dialPosition(for: rec(2.8, 1.0 / 640, 125))!, 1.0 / 500, accuracy: 1e-9)
        XCTAssertEqual(Guidance.dialPosition(for: rec(2.8, 1.0 / 250, 125))!, 1.0 / 250, accuracy: 1e-9)
        XCTAssertEqual(Guidance.dialPosition(for: rec(2.8, 1.0 / 800, 125))!, 1.0 / 1000, accuracy: 1e-9)
        XCTAssertEqual(Guidance.dialPosition(for: rec(2.8, 1, 125))!, 1, accuracy: 1e-9)
    }

    func testLongExposureUsesT() {
        XCTAssertNil(Guidance.dialPosition(for: rec(8, 2, 125)))
        XCTAssertNil(Guidance.dialPosition(for: rec(8, 30, 125)))
        let steps = Guidance.steps(for: rec(8, 6, 125), shot: .night, lens: kit)
        XCTAssertTrue(titles(steps).contains("Shutter speed dial → T"))
        XCTAssertTrue(titles(steps).contains("Rear command dial → 6s"))
        XCTAssertTrue(titles(steps).contains("Long exposure NR → ON"))
        XCTAssertTrue(titles(steps).contains("Self-timer → 2 seconds"))
    }

    func testFlashDialNeverFasterThanSync() {
        let flash = FlashPlan(role: .fill, mode: "STANDARD", reach: 1, compensation: -1)
        let dial = Guidance.dialPosition(for: rec(11, 1.0 / 160, 125, flash: flash))!
        XCTAssertEqual(dial, 1.0 / 125, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(dial, ExposureEngine.flashSync)
    }

    func testRearDialFineTuneOnlyWhenNeeded() {
        let between = Guidance.steps(for: rec(2.8, 1.0 / 640, 125), shot: .portrait, lens: kit)
        XCTAssertTrue(titles(between).contains("Shutter speed dial → 1/500"))
        XCTAssertTrue(titles(between).contains("Rear command dial → 1/640"))
        let onDial = Guidance.steps(for: rec(2.8, 1.0 / 250, 125), shot: .portrait, lens: kit)
        XCTAssertTrue(titles(onDial).contains("Shutter speed dial → 1/250"))
        XCTAssertFalse(onDial.contains { $0.control == .rearDial })
    }

    // MARK: Aperture ring vs front command dial

    func testRingLensUsesApertureRing() {
        let steps = Guidance.steps(for: rec(5.6, 1.0 / 250, 400), shot: .everyday, lens: kit)
        XCTAssertTrue(titles(steps).contains("Aperture ring → f/5.6"))
        XCTAssertFalse(steps.contains { $0.control == .frontDial })
    }

    func testXCLensUsesFrontDial() {
        let steps = Guidance.steps(for: rec(5.6, 1.0 / 250, 400), shot: .everyday, lens: xc)
        XCTAssertTrue(titles(steps).contains("Front command dial → f/5.6"))
        XCTAssertFalse(steps.contains { $0.control == .apertureRing })
        let detail = steps.first { $0.control == .frontDial }!.detail
        XCTAssertTrue(detail.contains("zoom first"), "zoom lenses are told to zoom before setting the aperture")
    }

    func testXCPrimeHasNoZoomAdvice() {
        let steps = Guidance.steps(for: rec(2.8, 1.0 / 250, 400), shot: .everyday, lens: lens("xc35"))
        let detail = steps.first { $0.control == .frontDial }!.detail
        XCTAssertFalse(detail.contains("zoom first"))
    }

    // MARK: Order and common steps

    func testFirstStepIsAutoLeverAndOrderIsSensible() {
        let steps = Guidance.steps(for: rec(5.6, 1.0 / 250, 400), shot: .everyday, lens: kit)
        XCTAssertEqual(steps.first?.control, .autoLever)
        XCTAssertEqual(steps.last?.control, .shutterButton)
        let controls = steps.map(\.control)
        XCTAssertLessThan(controls.firstIndex(of: .shutterDial)!, controls.firstIndex(of: .apertureRing)!)
        XCTAssertLessThan(controls.firstIndex(of: .apertureRing)!, controls.firstIndex(of: .qButton)!)
        XCTAssertTrue(titles(steps).contains("ISO → 400"))
        XCTAssertTrue(titles(steps).contains("Exposure compensation dial → 0"))
        XCTAssertTrue(titles(steps).contains { $0.hasPrefix("Film simulation") })
    }

    func testStepIDsAreUnique() {
        for shot in ShotType.allCases {
            for lens in Lens.all {
                for flash in [false, true] {
                    let r = flash ? ExposureEngine.recommendFlash(ev: 6, shot: shot, lens: lens)
                                  : ExposureEngine.recommend(ev: 6, shot: shot, lens: lens)
                    let ids = Guidance.steps(for: r, shot: shot, lens: lens).map(\.id)
                    XCTAssertEqual(ids.count, Set(ids).count, "\(shot) \(lens.id) flash \(flash): \(ids)")
                }
            }
        }
    }

    func testMeterBiasIsExplained() {
        var r = rec(2.8, 1.0 / 60, 800)
        r.meterBias = -1
        let step = Guidance.steps(for: r, shot: .lowLight, lens: kit).first { $0.control == .expCompDial }!
        XCTAssertTrue(step.detail.contains("-1.0"))
    }

    // MARK: Astro

    func testAstroAddsManualFocusAndIgnoresMeter() {
        let r = ExposureEngine.recommend(ev: -6, shot: .astro, lens: kit)
        let steps = Guidance.steps(for: r, shot: .astro, lens: kit)
        XCTAssertTrue(titles(steps).contains("Focus mode selector → M"))
        XCTAssertTrue(titles(steps).contains { $0.contains("ignore the meter") })
        XCTAssertEqual(steps.last?.title, "Test shot and zoom in")
    }

    // MARK: Flash

    func testFlashSteps() {
        let r = ExposureEngine.recommendFlash(ev: 7, shot: .portrait, lens: kit)
        let steps = Guidance.steps(for: r, shot: .portrait, lens: kit)
        let t = titles(steps)
        XCTAssertEqual(steps[1].control, .flashLever, "raise the flash right after leaving AUTO")
        XCTAssertTrue(t.contains("Shutter type → MECHANICAL SHUTTER"))
        XCTAssertTrue(t.contains("Flash → TTL · STANDARD"))
        XCTAssertTrue(t.contains("Red-eye removal → FLASH"))
        XCTAssertEqual(steps.last?.title, "Test shot and adjust")
        let dial = steps.first { $0.control == .shutterDial }!
        XCTAssertTrue(dial.detail.contains("1/180"))
    }

    func testFlashFillShowsCompensation() {
        let r = ExposureEngine.recommendFlash(ev: 14, shot: .landscape, lens: kit)
        let steps = Guidance.steps(for: r, shot: .landscape, lens: kit)
        let ttl = steps.first { $0.title.hasPrefix("Flash → TTL") }!
        XCTAssertTrue(ttl.detail.contains("compensation −1"))
        XCTAssertFalse(titles(steps).contains("Red-eye removal → FLASH"), "red-eye step is for portraits only")
    }

    func testSlowSyncSteps() {
        let r = ExposureEngine.recommendFlash(ev: 3, shot: .night, lens: kit)
        let steps = Guidance.steps(for: r, shot: .night, lens: kit)
        XCTAssertTrue(titles(steps).contains("Flash → TTL · SLOW SYNC."))
        XCTAssertTrue(titles(steps).contains("Self-timer → 2 seconds"))
    }
}

final class FocusStepTests: XCTestCase {
    func steps(_ shot: ShotType) -> [ControlStep] {
        let kit = lens("xf1650")
        return Guidance.steps(for: ExposureEngine.recommend(ev: 10, shot: shot, lens: kit), shot: shot, lens: kit)
    }

    func testActionUsesContinuousFocus() {
        XCTAssertTrue(steps(.action).contains { $0.title == "Focus mode selector → C" })
        XCTAssertFalse(steps(.action).contains { $0.title == "Focus mode selector → S" })
    }

    func testPortraitUsesFaceDetection() {
        let s = steps(.portrait)
        XCTAssertTrue(s.contains { $0.title == "Face/eye detection → on" })
        XCTAssertTrue(s.contains { $0.title == "Focus mode selector → S" })
    }

    func testStillSubjectsUseSingleFocus() {
        for shot in [ShotType.landscape, .everyday, .lowLight, .night] {
            XCTAssertTrue(steps(shot).contains { $0.title == "Focus mode selector → S" }, "\(shot)")
        }
    }

    func testAstroOnlyManualFocus() {
        let s = steps(.astro).filter { $0.control == .focusSelector }
        XCTAssertEqual(s.map(\.title), ["Focus mode selector → M"])
    }

    func testFocusComesAfterExposureSettings() {
        let controls = steps(.action).map(\.control)
        XCTAssertLessThan(controls.firstIndex(of: .shutterDial)!, controls.firstIndex(of: .focusSelector)!)
    }
}
