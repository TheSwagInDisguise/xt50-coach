import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import XT50Coach

final class PhotoCalibratorTests: XCTestCase {
    /// sRGB value whose linear brightness is the 18% a meter aims for.
    static let midGrey: UInt8 = 118

    /// A flat grey JPEG with the given EXIF, like a photo straight off the camera.
    static func photo(grey: UInt8, exif: [CFString: Any], model: String = "X-T50") -> Data {
        let w = 64, h = 48
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            pixels[i] = grey; pixels[i + 1] = grey; pixels[i + 2] = grey; pixels[i + 3] = 255
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let image = ctx.makeImage()!
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        let props: [CFString: Any] = [
            kCGImagePropertyExifDictionary: exif,
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: model],
            kCGImageDestinationLossyCompressionQuality: 1.0,
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return data as Data
    }

    static func exif(n: Double, t: Double, iso: Int, program: Int, bias: Double = 0, flash: Int = 0,
              date: String = "2026:12:01 10:30:00", offset: String? = nil) -> [CFString: Any] {
        var e: [CFString: Any] = [
            kCGImagePropertyExifFNumber: n,
            kCGImagePropertyExifExposureTime: t,
            kCGImagePropertyExifISOSpeedRatings: [iso],
            kCGImagePropertyExifExposureProgram: program,
            kCGImagePropertyExifExposureBiasValue: bias,
            kCGImagePropertyExifFlash: flash,
            kCGImagePropertyExifDateTimeOriginal: date,
        ]
        if let offset { e[kCGImagePropertyExifOffsetTimeOriginal] = offset }
        return e
    }

    // MARK: Maths

    func testSettingsEV() {
        // f/8, 1/125, ISO 100 is about EV 13 (Sunny 16 territory).
        XCTAssertEqual(PhotoCalibrator.settingsEV(n: 8, t: 1.0 / 125, iso: 100), 12.97, accuracy: 0.01)
        // Doubling ISO means the same settings suit a scene one stop darker.
        XCTAssertEqual(PhotoCalibrator.settingsEV(n: 8, t: 1.0 / 125, iso: 200), 11.97, accuracy: 0.01)
        XCTAssertEqual(PhotoCalibrator.settingsEV(n: 1, t: 1, iso: 100), 0, accuracy: 1e-9)
    }

    func testSettingsEVAgreesWithEngine() {
        for ev in stride(from: -4.0, through: 16, by: 2) {
            let t = ExposureEngine.time(n: 4, iso: 400, ev: ev)
            XCTAssertEqual(PhotoCalibrator.settingsEV(n: 4, t: t, iso: 400), ev, accuracy: 1e-9)
        }
    }

    func testStopsFromMeanLuminance() {
        XCTAssertEqual(PhotoCalibrator.stops(fromMeanLuminance: 0.18)!, 0, accuracy: 1e-9)
        XCTAssertEqual(PhotoCalibrator.stops(fromMeanLuminance: 0.36)!, 1, accuracy: 1e-9)
        XCTAssertEqual(PhotoCalibrator.stops(fromMeanLuminance: 0.045)!, -2, accuracy: 1e-9)
        XCTAssertEqual(PhotoCalibrator.stops(fromMeanLuminance: 1e-6)!, -5, "clamped")
        XCTAssertNil(PhotoCalibrator.stops(fromMeanLuminance: 0))
    }

    func testSRGBToLinear() {
        XCTAssertEqual(PhotoCalibrator.linear(0), 0)
        XCTAssertEqual(PhotoCalibrator.linear(1), 1, accuracy: 1e-9)
        XCTAssertEqual(PhotoCalibrator.linear(0.5), 0.214, accuracy: 0.001)
        XCTAssertEqual(PhotoCalibrator.linear(Double(Self.midGrey) / 255), 0.18, accuracy: 0.005)
    }

    func testTimeZoneOffsets() {
        XCTAssertEqual(PhotoCalibrator.timeZone("+10:00")?.secondsFromGMT(), 36000)
        XCTAssertEqual(PhotoCalibrator.timeZone("-05:30")?.secondsFromGMT(), -19800)
        XCTAssertNil(PhotoCalibrator.timeZone("10:00"))
        XCTAssertNil(PhotoCalibrator.timeZone("+10"))
    }

    // MARK: Whole photos

    func testManualPhotoWellExposed() {
        let data = Self.photo(grey: Self.midGrey, exif: Self.exif(n: 8, t: 1.0 / 125, iso: 100, program: 1))
        let r = PhotoCalibrator.analyse(data)
        XCTAssertEqual(r.ev!, 12.97, accuracy: 0.1)
        XCTAssertEqual(r.how, "Manual, well exposed")
        XCTAssertEqual(r.model, "X-T50")
        XCTAssertEqual(r.title, "f/8 · 1/125 · ISO 100")
    }

    func testManualPhotoOverexposedByOneStop() {
        // Twice the linear light of mid grey: sRGB ≈ 161.
        let data = Self.photo(grey: 161, exif: Self.exif(n: 8, t: 1.0 / 125, iso: 100, program: 1))
        let r = PhotoCalibrator.analyse(data)
        // The photo came out a stop bright, so the scene was a stop brighter than the settings assumed.
        XCTAssertEqual(r.ev!, 13.97, accuracy: 0.15)
        XCTAssertTrue(r.how.hasPrefix("Manual, came out +1.0"), r.how)
    }

    func testAperturePriorityUndoesCompensation() {
        let data = Self.photo(grey: 200, exif: Self.exif(n: 4, t: 1.0 / 250, iso: 200, program: 3, bias: -1))
        let r = PhotoCalibrator.analyse(data)
        // −1 compensation gave a stop less than the meter wanted, so the scene was a stop darker than the settings suit.
        let expected = PhotoCalibrator.settingsEV(n: 4, t: 1.0 / 250, iso: 200) - 1
        XCTAssertEqual(r.ev!, expected, accuracy: 0.01)
        XCTAssertEqual(r.how, "Camera's meter")
    }

    func testFlashPhotoIsRejected() {
        let data = Self.photo(grey: Self.midGrey, exif: Self.exif(n: 4, t: 1.0 / 125, iso: 400, program: 1, flash: 1))
        let r = PhotoCalibrator.analyse(data)
        XCTAssertNil(r.ev)
        XCTAssertTrue(r.how.contains("flash fired"))
    }

    func testCaptureDateUsesOffset() {
        let data = Self.photo(grey: Self.midGrey, exif: Self.exif(n: 8, t: 1.0 / 125, iso: 100, program: 1,
                                                       date: "2026:12:01 10:30:00", offset: "+10:00"))
        let r = PhotoCalibrator.analyse(data)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let expected = utc.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 0, minute: 30))!
        XCTAssertEqual(r.date, expected)
    }

    func testGarbageIsRejected() {
        let r = PhotoCalibrator.analyse(Data("not a photo".utf8))
        XCTAssertNil(r.ev)
    }
}

final class ShotReviewTests: XCTestCase {
    func testOverexposedLowersISOFirst() {
        let c = ShotReviewer.correction(t: 1.0 / 125, iso: 200, error: 1, focal: 27)
        XCTAssertEqual(c.iso, 125)
        XCTAssertEqual(c.shutter, 1.0 / 160, accuracy: 1e-9)
        XCTAssertEqual(c.remaining, 0)
    }

    func testUnderexposedSlowsShutterFirst() {
        let c = ShotReviewer.correction(t: 1.0 / 250, iso: 400, error: -2, focal: 23)
        XCTAssertEqual(c.shutter, 1.0 / 60, accuracy: 1e-9)
        XCTAssertEqual(c.iso, 400)
    }

    func testUnderexposedRaisesISOAtHandHoldingLimit() {
        let c = ShotReviewer.correction(t: 1.0 / 60, iso: 800, error: -2, focal: 50)
        XCTAssertEqual(c.shutter, 1.0 / 60, accuracy: 1e-9, "1/60 was already slower than 1/75: keep it")
        XCTAssertEqual(c.iso, 3200)
    }

    func testISOCapLeavesRemainder() {
        let c = ShotReviewer.correction(t: 1.0 / 60, iso: 3200, error: -3, focal: 50)
        XCTAssertEqual(c.iso, 12800)
        XCTAssertEqual(c.remaining, -1, accuracy: 0.1)
    }

    func testTripodShotMayGoLonger() {
        let c = ShotReviewer.correction(t: 2, iso: 125, error: -1, focal: 16)
        XCTAssertEqual(c.shutter, 4)
        XCTAssertEqual(c.iso, 125)
    }

    func testTooBrightAtLimits() {
        let c = ShotReviewer.correction(t: 1.0 / 4000, iso: 125, error: 2, focal: 50)
        XCTAssertEqual(c.shutter, 1.0 / 4000, accuracy: 1e-9)
        XCTAssertEqual(c.iso, 125)
        XCTAssertEqual(c.remaining, 2, accuracy: 0.1)
    }

    func testCorrectionAlwaysRestoresExposureWithinLimits() {
        for error in stride(from: -3.0, through: 3, by: 0.5) {
            let c = ShotReviewer.correction(t: 1.0 / 250, iso: 400, error: error, focal: 35)
            let change = log2(c.shutter * Double(c.iso) / (1.0 / 250 * 400))
            // Achieved change plus what's left equals what was needed (−error), to within ⅓-stop rounding.
            XCTAssertEqual(change - c.remaining, -error, accuracy: 0.34, "error \(error)")
        }
    }

    func testVerdict() {
        XCTAssertEqual(ShotReviewer.verdict(0.1), "Well exposed")
        XCTAssertEqual(ShotReviewer.verdict(1.26), "1.3 stops over")
        XCTAssertEqual(ShotReviewer.verdict(-0.7), "0.7 stops under")
    }

    func testReviewOfARealFile() {
        // Mid grey ×2 (one stop over) at f/8 1/125 ISO 200, 27mm.
        var exif = PhotoCalibratorTests.exif(n: 8, t: 1.0 / 125, iso: 200, program: 1)
        exif[kCGImagePropertyExifFocalLength] = 27.0
        let data = PhotoCalibratorTests.photo(grey: 161, exif: exif)
        switch ShotReviewer.review(data) {
        case let .success(r):
            XCTAssertEqual(r.error, 1, accuracy: 0.15)
            XCTAssertEqual(r.n, 8)
            XCTAssertEqual(r.focal, 27)
            XCTAssertEqual(r.correction.iso, 125)
            XCTAssertEqual(r.histogram.reduce(0, +), 1, accuracy: 1e-9)
            XCTAssertEqual(r.highlights, 0)
            XCTAssertFalse(r.flashFired)
        case let .failure(e):
            XCTFail(e.message)
        }
    }

    func testReviewRejectsFileWithoutEXIF() {
        if case .success = ShotReviewer.review(Data("nope".utf8)) { XCTFail("should fail") }
    }
}
