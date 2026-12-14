import ImageIO
import PhotosUI
import SwiftUI

/// What one X-T50 photo says about its own exposure, and the settings that would have been right.
struct ShotReview {
    let photo: PhotoReading
    let n: Double
    let t: Double
    let iso: Double
    let focal: Double?
    /// Stops the photo is brighter (+) or darker (−) than a correct exposure.
    let error: Double
    /// Share of pixels at or near pure white / pure black.
    let highlights: Double
    let shadows: Double
    /// Luminance histogram, 32 bins summing to 1.
    let histogram: [Double]
    let flashFired: Bool
    let correction: ShotReviewer.Correction

    var isWellExposed: Bool { abs(error) < 0.3 }
}

enum ShotReviewer {
    struct Correction: Equatable {
        let shutter: Double
        let iso: Int
        /// Stops still missing (+ still too bright, − still too dark) once the camera's limits are reached.
        let remaining: Double
    }

    /// Settings at the same aperture that would have exposed correctly. Too bright: lower the ISO first
    /// (cleaner), then a faster shutter. Too dark: a slower shutter down to the hand-holding limit
    /// (1/(focal × 1.5)) or the original speed if that was already slower, then raise the ISO.
    /// Exposures over half a second count as a tripod shot and may go up to 30 s.
    static func correction(t: Double, iso: Double, error: Double, focal: Double?) -> Correction {
        let factor = pow(2, -error)
        var newT: Double
        var newS: Double
        if factor < 1 {
            newS = max(ExposureEngine.baseISO, iso * factor)
            newT = max(ExposureEngine.fastest, t * iso * factor / newS)
        } else {
            let handheld = focal.map { 1 / ($0 * 1.5) } ?? 1.0 / 60
            let limit = t > 0.5 ? ExposureEngine.longest : max(t, handheld)
            newT = min(limit, t * factor)
            newS = min(ExposureEngine.maxISO, iso * t * factor / newT)
        }
        let snappedT = Scales.nearest(newT, in: Scales.shutters)
        let snappedS = Scales.nearestISO(newS)
        let remaining = log2((t * iso * factor) / (snappedT * Double(snappedS)))
        return Correction(shutter: snappedT, iso: snappedS, remaining: abs(remaining) < 0.34 ? 0 : -remaining)
    }

    static func verdict(_ error: Double) -> String {
        if abs(error) < 0.3 { return "Well exposed" }
        return String(format: "%.1f stops %@", abs(error), error > 0 ? "over" : "under")
    }

    static func review(_ data: Data) -> Result<ShotReview, ReviewError> {
        let photo = PhotoCalibrator.analyse(data)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] else {
            return .failure(ReviewError("No shooting details in this file. Photos copied with Fujifilm's app keep them.", photo))
        }
        guard let t = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue, t > 0,
              let n = (exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue, n > 0,
              let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.doubleValue, iso > 0 else {
            return .failure(ReviewError("Shutter speed, aperture or ISO is missing from this file.", photo))
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 256,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let stats = stats(thumb), let error = PhotoCalibrator.stops(fromMeanLuminance: stats.mean) else {
            return .failure(ReviewError("Couldn't read the photo's pixels.", photo))
        }
        let focal = (exif[kCGImagePropertyExifFocalLength] as? NSNumber)?.doubleValue
        let flash = ((exif[kCGImagePropertyExifFlash] as? NSNumber)?.intValue ?? 0) & 1 == 1
        return .success(ShotReview(photo: photo, n: n, t: t, iso: iso, focal: focal, error: error,
                                   highlights: stats.highlights, shadows: stats.shadows,
                                   histogram: stats.histogram, flashFired: flash,
                                   correction: correction(t: t, iso: iso, error: error, focal: focal)))
    }

    struct ReviewError: Error {
        let message: String
        let photo: PhotoReading
        init(_ message: String, _ photo: PhotoReading) {
            self.message = message
            self.photo = photo
        }
    }

    struct Stats {
        let mean: Double
        let highlights: Double
        let shadows: Double
        let histogram: [Double]
    }

    /// Mean linear luminance, clipped shares and a 32-bin histogram of the sRGB luma.
    static func stats(_ image: CGImage) -> Stats? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var lut = [Double](repeating: 0, count: 256)
        for i in 0..<256 { lut[i] = PhotoCalibrator.linear(Double(i) / 255) }
        var sum = 0.0
        var bins = [Double](repeating: 0, count: 32)
        var bright = 0, dark = 0
        for p in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[p]), g = Int(pixels[p + 1]), b = Int(pixels[p + 2])
            sum += 0.2126 * lut[r] + 0.7152 * lut[g] + 0.0722 * lut[b]
            let luma = (2126 * r + 7152 * g + 722 * b) / 10000
            bins[min(31, luma / 8)] += 1
            if max(r, g, b) >= 250 { bright += 1 }
            if max(r, g, b) <= 5 { dark += 1 }
        }
        let count = Double(w * h)
        return Stats(mean: sum / count, highlights: Double(bright) / count, shadows: Double(dark) / count,
                     histogram: bins.map { $0 / count })
    }
}

extension ShotReview {
    /// A built-in example for screenshots: a landscape that came out 1.4 stops bright.
    @MainActor static func demo() -> ShotReview {
        let raw: [Double] = (0..<32).map { i in
            let x = Double(i) / 31
            return exp(-pow((x - 0.74) / 0.17, 2)) + (i == 31 ? 0.5 : 0) + 0.04
        }
        let total = raw.reduce(0, +)
        let renderer = ImageRenderer(content: DemoSceneView(shot: .landscape).frame(width: 176, height: 176).brightness(0.18))
        renderer.scale = 2
        let photo = PhotoReading(date: nil, title: "f/8 · 1/125 · ISO 400", model: "X-T50", ev: nil, how: "",
                                 thumbnail: renderer.uiImage)
        return ShotReview(photo: photo, n: 8, t: 1.0 / 125, iso: 400, focal: 27, error: 1.4, highlights: 0.06,
                          shadows: 0, histogram: raw.map { $0 / total }, flashFired: false,
                          correction: ShotReviewer.correction(t: 1.0 / 125, iso: 400, error: 1.4, focal: 27))
    }
}

// MARK: - Screen

struct ShotReviewView: View {
    @State private var picked: PhotosPickerItem?
    @State private var result: Result<ShotReview, ShotReviewer.ReviewError>?
    @State private var working = false
    /// Screenshots only: a review computed from a built-in sample instead of a picked photo.
    var demo: ShotReview? = nil

    var body: some View {
        List {
            SpecSection {
                PhotosPicker(selection: $picked, matching: .images, preferredItemEncoding: .current) {
                    Label(result == nil ? "Choose an X-T50 photo" : "Choose another photo", systemImage: "photo")
                }
                if working {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Reading the photo…").font(Theme.mono(12))
                    }
                }
            } footer: {
                Text("The app reads the settings saved in the photo and how bright it came out, then works out what would have been right at the same aperture.")
            }

            switch result {
            case let .success(review)?:
                ReviewSections(review: review)
            case let .failure(error)?:
                SpecSection {
                    Text(error.message).foregroundStyle(Theme.signalText)
                }
            case nil:
                EmptyView()
            }
        }
        .specForm()
        .navigationTitle("Review a shot")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if let demo, result == nil { result = .success(demo) } }
        .onChange(of: picked) { _, item in load(item) }
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        working = true
        Task {
            if let data = try? await item.loadTransferable(type: Data.self) {
                result = await Task.detached(priority: .userInitiated) { ShotReviewer.review(data) }.value
            }
            working = false
            picked = nil
        }
    }
}

private struct ReviewSections: View {
    let review: ShotReview

    var body: some View {
        SpecSection {
            HStack(alignment: .top, spacing: 12) {
                if let thumb = review.photo.thumbnail {
                    Image(uiImage: thumb).resizable().scaledToFill()
                        .frame(width: 88, height: 88).clipped()
                        .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(ShotReviewer.verdict(review.error))
                        .font(Theme.mono(20, .bold))
                        .foregroundStyle(review.isWellExposed ? Theme.ink : Theme.signalText)
                    Text(review.photo.title).font(Theme.mono(12)).foregroundStyle(Theme.inkMuted)
                    if let focal = review.focal {
                        Text("\(Int(focal.rounded()))mm\(review.photo.model.isEmpty ? "" : " · \(review.photo.model)")")
                            .font(Theme.mono(11)).foregroundStyle(Theme.inkMuted)
                    }
                }
            }
            ErrorScale(error: review.error)
                .listRowSeparator(.hidden)
            Histogram(bins: review.histogram)
                .frame(height: 64)
                .listRowSeparator(.hidden)
            HStack {
                Text(String(format: "Clipped highlights %.0f%%", review.highlights * 100))
                Spacer()
                Text(String(format: "Black shadows %.0f%%", review.shadows * 100))
            }
            .font(Theme.mono(10))
            .foregroundStyle(Theme.inkMuted)
            .listRowSeparator(.hidden)
        } header: {
            Text("Exposure")
        }

        SpecSection {
            if review.flashFired {
                Text("The flash fired, so its power decided how bright your subject came out. Change flash compensation in FLASH FUNCTION SETTING rather than the shutter or ISO.")
            } else if review.isWellExposed {
                Text("Nothing to change: \(review.photo.title) was right for this scene.")
            } else {
                let c = review.correction
                HStack(spacing: 0) {
                    cell(Scales.apertureLabel(review.n), "Aperture", changed: false)
                        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    cell(Scales.shutterLabel(c.shutter), "Shutter", changed: abs(log2(c.shutter / review.t)) > 0.1)
                    cell("\(c.iso)", "ISO", changed: abs(log2(Double(c.iso) / review.iso)) > 0.1)
                }
                Text(explanation)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        } header: {
            Text("Right at the same aperture")
        }

        SpecSection {
            Text("The verdict compares the photo's average brightness with the mid grey a meter aims for. Snow, white walls and night scenes are meant to be brighter or darker than average, so judge those by eye and by the clipped percentages.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
    }

    private var explanation: String {
        let c = review.correction
        var parts: [String] = []
        if review.error > 0 {
            parts.append("It came out \(String(format: "%.1f", review.error)) stops too bright. Lower ISO first (it's cleaner), then use a faster shutter.")
        } else {
            parts.append("It came out \(String(format: "%.1f", -review.error)) stops too dark. A slower shutter first, as far as you can hold it steady\(review.focal.map { " (about 1/\(Int(($0 * 1.5).rounded())) at \(Int($0.rounded()))mm)" } ?? ""), then raise ISO.")
        }
        if c.remaining > 0 {
            parts.append(String(format: "Even then it's %.1f stops too bright: close the aperture or use an ND filter.", c.remaining))
        } else if c.remaining < 0 {
            parts.append(String(format: "Even then it's %.1f stops too dark: open the aperture, use a tripod or add light.", -c.remaining))
        }
        return parts.joined(separator: " ")
    }

    private func cell(_ value: String, _ label: String, changed: Bool) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Theme.mono(22, .bold))
                .foregroundStyle(changed ? Theme.signalText : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// −3…+3 scale with a marker at the exposure error, like the camera's exposure indicator.
private struct ErrorScale: View {
    let error: Double

    var body: some View {
        VStack(spacing: 4) {
            Canvas { ctx, size in
                for i in 0...18 {
                    let x = CGFloat(i) / 18 * (size.width - 2) + 1
                    let major = i % 3 == 0
                    let h: CGFloat = i == 9 ? size.height : (major ? size.height * 0.7 : size.height * 0.4)
                    ctx.fill(Path(CGRect(x: x - 0.5, y: size.height - h, width: 1, height: h)),
                             with: .color(Theme.ink.opacity(major ? 0.9 : 0.5)))
                }
                let v = min(max(error, -3), 3)
                let x = CGFloat((v + 3) / 6) * (size.width - 2) + 1
                ctx.fill(Path(CGRect(x: x - 2.5, y: 0, width: 5, height: size.height)), with: .color(Theme.signal))
            }
            .frame(height: 16)
            HStack {
                Text("−3"); Spacer(); Text("0"); Spacer(); Text("+3")
            }
            .font(Theme.mono(9, .medium))
            .foregroundStyle(Theme.inkMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Exposure: \(ShotReviewer.verdict(error))")
    }
}

private struct Histogram: View {
    let bins: [Double]

    var body: some View {
        Canvas { ctx, size in
            let peak = max(bins.max() ?? 0, 0.0001)
            let w = size.width / CGFloat(max(bins.count, 1))
            for (i, v) in bins.enumerated() {
                let h = CGFloat(v / peak) * size.height
                ctx.fill(Path(CGRect(x: CGFloat(i) * w, y: size.height - h, width: max(w - 1, 1), height: h)),
                         with: .color(Theme.ink.opacity(0.75)))
            }
            ctx.fill(Path(CGRect(x: 0, y: size.height - 1, width: size.width, height: 1)), with: .color(Theme.rule))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Brightness histogram")
    }
}
