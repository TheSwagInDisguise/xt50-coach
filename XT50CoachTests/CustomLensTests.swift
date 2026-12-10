import XCTest
@testable import XT50Coach

final class CustomLensTests: XCTestCase {
    func testPrimeBecomesLens() {
        let c = CustomLens(id: "custom-a", name: "Viltrox 75mm f/1.2", shortest: 75, longest: 75, widest: 1.2,
                           widestTele: 1.2, hasRing: true)
        let l = c.lens
        XCTAssertEqual(l.id, "custom-a")
        XCTAssertEqual(l.name, "Viltrox 75mm f/1.2")
        XCTAssertFalse(l.isZoom)
        XCTAssertEqual(l.focal, 75)
        XCTAssertEqual(l.widest, 1.2)
        XCTAssertNil(l.widestTele)
        XCTAssertTrue(c.problems.isEmpty)
    }

    func testZoomBecomesLens() {
        let c = CustomLens(id: "custom-z", name: "", shortest: 18, longest: 135, widest: 3.5, widestTele: 5.6, hasRing: false)
        let l = c.lens
        XCTAssertTrue(l.isZoom)
        XCTAssertEqual(l.shortest, 18)
        XCTAssertEqual(l.focal, 135)
        XCTAssertEqual(l.widestTele, 5.6)
        XCTAssertFalse(l.hasRing)
        XCTAssertEqual(c.displayName, "Custom 18-135mm f/3.5-5.6")
        XCTAssertEqual(l.widest(at: 135), 5.6)
        // The engine and the steps work with it.
        let r = ExposureEngine.recommend(ev: 10, shot: .everyday, lens: l.at(50))
        XCTAssertGreaterThanOrEqual(r.aperture, l.widest(at: 50))
        let steps = Guidance.steps(for: r, shot: .everyday, lens: l)
        XCTAssertTrue(steps.contains { $0.control == .frontDial })
    }

    func testDisplayNameForUnnamedPrime() {
        let c = CustomLens(name: "  ", shortest: 33, longest: 33, widest: 1.4, widestTele: 1.4, hasRing: true)
        XCTAssertEqual(c.displayName, "Custom 33mm f/1.4")
    }

    func testValidation() {
        XCTAssertFalse(CustomLens(shortest: 50, longest: 20, widest: 2, widestTele: 2).problems.isEmpty)
        XCTAssertFalse(CustomLens(shortest: 18, longest: 55, widest: 4, widestTele: 2.8).problems.isEmpty)
        XCTAssertFalse(CustomLens(shortest: 2, longest: 2, widest: 2, widestTele: 2).problems.isEmpty)
        XCTAssertFalse(CustomLens(shortest: 35, longest: 35, widest: 0.5, widestTele: 0.5).problems.isEmpty)
        XCTAssertTrue(CustomLens(shortest: 18, longest: 55, widest: 2.8, widestTele: 4).problems.isEmpty)
    }

    func testStorageRoundTrip() {
        let a = CustomLens(id: "custom-1", name: "A", shortest: 12, longest: 12, widest: 2, widestTele: 2, hasRing: false)
        let b = CustomLens(id: "custom-2", name: "B", shortest: 10, longest: 24, widest: 4, widestTele: 4, hasRing: true)
        let text = CustomLens.encode([a, b])
        XCTAssertEqual(CustomLens.decode(text), [a, b])
        XCTAssertEqual(CustomLens.decode(""), [])
        XCTAssertEqual(CustomLens.decode("not json"), [])
        let all = CustomLens.allLenses(text)
        XCTAssertEqual(all.count, Lens.all.count + 2)
        XCTAssertEqual(all.last?.id, "custom-2")
    }
}
