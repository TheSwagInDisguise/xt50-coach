import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import XT50Coach

final class PhotoCalibratorTests: XCTestCase {
    /// sRGB value whose linear brightness is the 18% a meter aims for.
    static let midGrey: UInt8 = 118

    /// A flat grey JPEG with the given EXIF, like a photo straight off the camera.
    func photo(grey: UInt8, exif: [CFString: Any], model: String = "X-T50") -> Data {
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

    func exif(n: Double, t: Double, iso: Int, program: Int, bias: Double = 0, flash: Int = 0,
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
        let data = photo(grey: Self.midGrey, exif: exif(n: 8, t: 1.0 / 125, iso: 100, program: 1))
        let r = PhotoCalibrator.analyse(data)
        XCTAssertEqual(r.ev!, 12.97, accuracy: 0.1)
        XCTAssertEqual(r.how, "Manual, well exposed")
        XCTAssertEqual(r.model, "X-T50")
        XCTAssertEqual(r.title, "f/8 · 1/125 · ISO 100")
    }

    func testManualPhotoOverexposedByOneStop() {
        // Twice the linear light of mid grey: sRGB ≈ 161.
        let data = photo(grey: 161, exif: exif(n: 8, t: 1.0 / 125, iso: 100, program: 1))
        let r = PhotoCalibrator.analyse(data)
        // The photo came out a stop bright, so the scene was a stop brighter than the settings assumed.
        XCTAssertEqual(r.ev!, 13.97, accuracy: 0.15)
        XCTAssertTrue(r.how.hasPrefix("Manual, came out +1.0"), r.how)
    }

    func testAperturePriorityUndoesCompensation() {
        let data = photo(grey: 200, exif: exif(n: 4, t: 1.0 / 250, iso: 200, program: 3, bias: -1))
        let r = PhotoCalibrator.analyse(data)
        // −1 compensation gave a stop less than the meter wanted, so the scene was a stop darker than the settings suit.
        let expected = PhotoCalibrator.settingsEV(n: 4, t: 1.0 / 250, iso: 200) - 1
        XCTAssertEqual(r.ev!, expected, accuracy: 0.01)
        XCTAssertEqual(r.how, "Camera's meter")
    }

    func testFlashPhotoIsRejected() {
        let data = photo(grey: Self.midGrey, exif: exif(n: 4, t: 1.0 / 125, iso: 400, program: 1, flash: 1))
        let r = PhotoCalibrator.analyse(data)
        XCTAssertNil(r.ev)
        XCTAssertTrue(r.how.contains("flash fired"))
    }

    func testCaptureDateUsesOffset() {
        let data = photo(grey: Self.midGrey, exif: exif(n: 8, t: 1.0 / 125, iso: 100, program: 1,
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
