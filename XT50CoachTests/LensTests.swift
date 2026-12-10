import XCTest
@testable import XT50Coach

final class LensTests: XCTestCase {
    let kit = lens("xf1650")      // 16-50mm f/2.8-4.8
    let xc = lens("xc1545")       // 15-45mm f/3.5-5.6
    let tele = lens("xf70300")    // 70-300mm f/4-5.6

    func testWidestApertureFollowsZoom() {
        XCTAssertEqual(kit.widest(at: 16), 2.8)
        XCTAssertEqual(kit.widest(at: 50), 4.8)
        XCTAssertEqual(xc.widest(at: 15), 3.5)
        XCTAssertEqual(xc.widest(at: 45), 5.6)
        XCTAssertEqual(tele.widest(at: 300), 5.6)
        // In between it closes gradually and never goes below the wide end or past the long end.
        var previous = 0.0
        for f in stride(from: 16.0, through: 50, by: 1) {
            let n = kit.widest(at: f)
            XCTAssertGreaterThanOrEqual(n, previous, "\(f)mm")
            XCTAssertGreaterThanOrEqual(n, 2.8)
            XCTAssertLessThanOrEqual(n, 4.8)
            previous = n
        }
        XCTAssertGreaterThan(kit.widest(at: 35), 2.8)
        XCTAssertLessThan(kit.widest(at: 35), 4.8)
    }

    func testOutOfRangeIsClamped() {
        XCTAssertEqual(kit.widest(at: 5), 2.8)
        XCTAssertEqual(kit.widest(at: 500), 4.8)
        XCTAssertEqual(kit.at(500).focal, 50)
    }

    func testPrimeIsUnchanged() {
        let prime = lens("xf35")
        XCTAssertEqual(prime.widest(at: 10), 1.4)
        XCTAssertEqual(prime.at(80), prime)
        XCTAssertEqual(prime.focalStops, [35])
    }

    func testAtFixesTheFocalLength() {
        let zoomed = kit.at(35)
        XCTAssertFalse(zoomed.isZoom)
        XCTAssertEqual(zoomed.focal, 35)
        XCTAssertEqual(zoomed.shortest, 35)
        XCTAssertEqual(zoomed.widest, kit.widest(at: 35))
        XCTAssertEqual(zoomed.zoomRange, 16...50)
        XCTAssertEqual(zoomed.hasRing, kit.hasRing)
    }

    func testFocalStops() {
        XCTAssertEqual(kit.focalStops, [16, 18, 23, 27, 35, 50])
        XCTAssertEqual(xc.focalStops, [15, 18, 23, 27, 35, 45])
        XCTAssertEqual(tele.focalStops, [70, 100, 135, 200, 300])
    }

    // MARK: The engine follows the zoom

    func testHandHoldingLimitFollowsZoom() {
        // Dim light, landscape: the slowest shutter is 1/(focal × 1.5).
        let wide = ExposureEngine.recommend(ev: 6, shot: .landscape, lens: kit.at(16))
        let long = ExposureEngine.recommend(ev: 6, shot: .landscape, lens: kit.at(50))
        XCTAssertGreaterThan(wide.shutter, long.shutter)
        XCTAssertEqual(long.shutter, 1.0 / 80, accuracy: 1e-9)
        XCTAssertEqual(wide.shutter, 1.0 / 25, accuracy: 1e-9)
    }

    func testWidestApertureUsedWhenZoomedIn() {
        let r = ExposureEngine.recommend(ev: 8, shot: .lowLight, lens: kit.at(50))
        XCTAssertEqual(r.aperture, 4.8)
        XCTAssertFalse(r.warnings.contains { $0.contains("zoomed out") }, "no warning: the zoom position is known")
    }

    func testStarTrailLimitFollowsZoom() {
        let wide = ExposureEngine.recommend(ev: -6, shot: .astro, lens: kit.at(16))
        let long = ExposureEngine.recommend(ev: -6, shot: .astro, lens: kit.at(50))
        XCTAssertEqual(wide.shutter, 13)
        XCTAssertLessThanOrEqual(long.shutter, 300 / (50 * 1.5) * 1.05)
        XCTAssertEqual(long.aperture, 4.8)
        XCTAssertTrue(long.warnings.contains { $0.contains("Zoom out to 16mm") })
        XCTAssertFalse(wide.warnings.contains { $0.contains("Zoom out") })
    }

    func testZoomedSweepStaysSettable() {
        for base in Lens.all where base.isZoom {
            for f in base.focalStops {
                let l = base.at(f)
                for shot in ShotType.allCases {
                    for step in -6...18 {
                        let ev = Double(step)
                        let r = ExposureEngine.recommend(ev: ev, shot: shot, lens: l)
                        let where_ = "\(base.id)@\(f) \(shot) EV \(ev)"
                        XCTAssertTrue(l.settableApertures.contains(r.aperture), where_)
                        XCTAssertGreaterThanOrEqual(r.aperture, l.widest - 0.01, where_)
                        if shot != .astro && !isClipped(r) {
                            XCTAssertEqual(exposureError(r, ev: ev), 0, accuracy: 0.6, where_)
                        }
                    }
                }
            }
        }
    }

    func testApertureStripPlacesInBetweenValues() {
        XCTAssertEqual(ApertureStrip.position(2.8), 9)
        let p = ApertureStrip.position(4.8)
        XCTAssertGreaterThan(p, 13)   // f/4.5
        XCTAssertLessThan(p, 14)      // f/5
        XCTAssertEqual(ApertureStrip.position(0.95), 0)
        XCTAssertEqual(ApertureStrip.position(32), Double(Scales.apertures.count - 1))
    }

    // MARK: Remembered per lens

    func testZoomMemory() {
        var text = ""
        XCTAssertEqual(ZoomMemory.focal(for: kit, in: text), 16, "defaults to the wide end")
        text = ZoomMemory.storing(35, for: kit, in: text)
        text = ZoomMemory.storing(45, for: xc, in: text)
        XCTAssertEqual(ZoomMemory.focal(for: kit, in: text), 35)
        XCTAssertEqual(ZoomMemory.focal(for: xc, in: text), 45)
        text = ZoomMemory.storing(23, for: kit, in: text)
        XCTAssertEqual(ZoomMemory.focal(for: kit, in: text), 23)
        XCTAssertEqual(ZoomMemory.focal(for: xc, in: text), 45)
        XCTAssertEqual(ZoomMemory.focal(for: lens("xf35"), in: text), 35, "primes have one focal length")
        XCTAssertEqual(ZoomMemory.focal(for: kit, in: "xf1650=999"), 50, "clamped")
        XCTAssertEqual(ZoomMemory.parse("garbage;;a=b;xf1650=18"), ["xf1650": 18])
    }
}
