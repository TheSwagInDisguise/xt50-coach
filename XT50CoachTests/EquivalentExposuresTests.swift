import XCTest
@testable import XT50Coach

final class EquivalentExposuresTests: XCTestCase {
    private func rec(n: Double, t: Double, iso: Int = 125) -> Recommendation {
        Recommendation(aperture: n, shutter: t, iso: iso, priority: "", reasoning: "", warnings: [])
    }
    private let kit = Lens.all.first { $0.id == "xf1650" }!.at(16)

    func testSameLightAcrossApertures() {
        let rows = EquivalentExposures.list(for: rec(n: 8, t: 1.0 / 320), lens: kit, shot: .landscape)
        XCTAssertEqual(rows.first?.aperture, 2.8)
        for row in rows {
            // Exposure value of each pair within a third of a stop of the suggestion.
            let ev = log2(row.aperture * row.aperture / row.shutter)
            XCTAssertEqual(ev, log2(64 * 320), accuracy: 0.34, "\(row.aperture)")
        }
        XCTAssertEqual(rows.filter(\.isSuggested).count, 1)
        XCTAssertEqual(rows.first { $0.aperture == 4 }?.shutter ?? 0, 1.0 / 1250, accuracy: 1e-6)
        XCTAssertEqual(rows.first { $0.aperture == 16 }?.shutter ?? 0, 1.0 / 80, accuracy: 1e-6)
    }

    func testSkipsApertureWiderThanLensAndSpeedsOutOfRange() {
        // Very bright: wide apertures would need faster than 1/4000.
        let rows = EquivalentExposures.list(for: rec(n: 16, t: 1.0 / 250), lens: kit, shot: .landscape)
        XCTAssertFalse(rows.contains { $0.aperture < 2.8 })
        XCTAssertFalse(rows.contains { $0.shutter < 1.0 / 4000 })
        XCTAssertFalse(rows.contains { $0.aperture == 2.8 })   // would be 1/8000
    }

    func testOffScaleSuggestionIsIncluded() {
        let rows = EquivalentExposures.list(for: rec(n: 7.1, t: 1.0 / 250), lens: kit, shot: .everyday)
        XCTAssertTrue(rows.contains { $0.aperture == 7.1 && $0.isSuggested })
    }

    func testNotes() {
        let handheld = 1.0 / 24
        XCTAssertTrue(EquivalentExposures.notes(n: 2.8, t: 1.0 / 2000, handheld: handheld, shot: .everyday)
            .contains("shallow focus"))
        XCTAssertTrue(EquivalentExposures.notes(n: 16, t: 1.0 / 4, handheld: handheld, shot: .landscape)
            .contains("tripod"))
        XCTAssertTrue(EquivalentExposures.notes(n: 8, t: 1.0 / 125, handheld: handheld, shot: .action)
            .contains("motion may blur"))
    }
}
