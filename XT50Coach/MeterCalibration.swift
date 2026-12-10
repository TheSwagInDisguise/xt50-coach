import Foundation
import ImageIO
import PhotosUI
import SwiftUI

// MARK: - Reading log

/// The app's raw (uncalibrated) light readings with timestamps, kept on the phone for two weeks,
/// so photos taken on the X-T50 can later be matched with what the app read at that moment.
final class ReadingLog: @unchecked Sendable {
    static let shared = ReadingLog()

    struct Sample: Codable {
        let t: TimeInterval
        let ev: Double
    }

    private let queue = DispatchQueue(label: "reading.log")
    private var samples: [Sample] = []
    private var lastRecord: TimeInterval = 0
    private var lastSave = Date.distantPast
    private static let keep: TimeInterval = 14 * 86400

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("readings.json")
    }()

    private init() {
        queue.async { self.load() }
    }

    /// Called with every published reading; stores at most one sample a second.
    func record(ev: Double, at date: Date = Date()) {
        queue.async {
            let t = date.timeIntervalSince1970
            guard t - self.lastRecord >= 1 else { return }
            self.lastRecord = t
            self.samples.append(Sample(t: t, ev: ev))
            if date.timeIntervalSince(self.lastSave) > 20 { self.save() }
        }
    }

    func flush() {
        queue.async { self.save() }
    }

    /// The app's reading at the moment a photo was taken: the median of the samples in the few seconds
    /// around the closest one, if any sample is within `window` seconds.
    func reading(near date: Date, window: TimeInterval = 90) -> (ev: Double, gap: TimeInterval)? {
        queue.sync {
            let t = date.timeIntervalSince1970
            let near = samples.filter { abs($0.t - t) <= window }
            guard let closest = near.min(by: { abs($0.t - t) < abs($1.t - t) }) else { return nil }
            let around = near.filter { abs($0.t - closest.t) <= 5 }.map(\.ev).sorted()
            return (around[around.count / 2], abs(closest.t - t))
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let stored = try? JSONDecoder().decode([Sample].self, from: data) else { return }
        let cutoff = Date().timeIntervalSince1970 - Self.keep
        samples = stored.filter { $0.t > cutoff } + samples
    }

    private func save() {
        let cutoff = Date().timeIntervalSince1970 - Self.keep
        samples.removeAll { $0.t < cutoff }
        if let data = try? JSONEncoder().encode(samples) {
            try? data.write(to: url, options: .atomic)
        }
        lastSave = Date()
    }
}

// MARK: - Photo analysis

/// One X-T50 photo compared with the app's reading at the time it was taken.
struct PhotoMatch: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    /// Stops to add to the app's raw reading to agree with the camera; nil if the photo couldn't be used.
    let offset: Double?
}

enum PhotoCalibrator {
    /// Correct exposure: average linear brightness of a typical scene, as a camera meter aims for.
    private static let target = 0.18

    static func analyse(_ data: Data) -> PhotoMatch {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] else {
            return skip("Photo", "No shooting details in this file. Photos saved from Fujifilm's XApp keep them.")
        }
        let model = (props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] as? String ?? "Unknown camera"
        guard let t = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue, t > 0,
              let n = (exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue, n > 0,
              let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.doubleValue, iso > 0 else {
            return skip(model, "Shutter speed, aperture or ISO is missing from this file.")
        }
        let title = "\(Scales.apertureLabel(n)) · \(Scales.shutterLabel(t)) · ISO \(Int(iso))"
        if let flash = (exif[kCGImagePropertyExifFlash] as? NSNumber)?.intValue, flash & 1 == 1 {
            return skip(title, "The flash fired, so the photo's brightness doesn't show the room's light.")
        }
        guard let date = captureDate(exif) else {
            return skip(title, "No time stamp, so it can't be matched to a reading.")
        }

        // The scene brightness these settings were right for.
        let settingsEV = log2(n * n / t) - log2(iso / 100)
        let program = (exif[kCGImagePropertyExifExposureProgram] as? NSNumber)?.intValue ?? 0
        let trueEV: Double
        let how: String
        if program >= 2 {
            // AUTO, P, A or S: the camera's own meter chose the exposure. Undo any exposure compensation.
            let bias = (exif[kCGImagePropertyExifExposureBiasValue] as? NSNumber)?.doubleValue ?? 0
            trueEV = settingsEV + bias
            how = "Camera's meter"
        } else {
            // Manual: judge from how bright the photo came out.
            guard let error = brightnessError(source) else {
                return skip(title, "Couldn't read the photo's pixels.")
            }
            trueEV = settingsEV + error
            how = abs(error) < 0.2 ? "Manual, well exposed" : String(format: "Manual, came out %+.1f stops", error)
        }

        guard let reading = ReadingLog.shared.reading(near: date) else {
            return skip(title, "No app reading within 90 s of \(date.formatted(date: .abbreviated, time: .shortened)). Keep the app open on the scene while you shoot.")
        }
        let offset = trueEV - reading.ev
        let detail = "\(how) · camera EV \(String(format: "%.1f", trueEV)) · app EV \(String(format: "%.1f", reading.ev)) · \(Int(reading.gap)) s apart · \(model)"
        return PhotoMatch(title: title, detail: detail, offset: offset)
    }

    private static func skip(_ title: String, _ reason: String) -> PhotoMatch {
        PhotoMatch(title: title, detail: reason, offset: nil)
    }

    private static func captureDate(_ exif: [CFString: Any]) -> Date? {
        guard let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        if let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String, let zone = timeZone(offset) {
            formatter.timeZone = zone
        } else {
            formatter.timeZone = .current
        }
        return formatter.date(from: text)
    }

    /// "+10:00" → a fixed-offset time zone.
    private static func timeZone(_ offset: String) -> TimeZone? {
        let parts = offset.dropFirst().split(separator: ":").compactMap { Int($0) }
        guard let sign = offset.first, sign == "+" || sign == "-", parts.count == 2 else { return nil }
        let seconds = (parts[0] * 3600 + parts[1] * 60) * (sign == "-" ? -1 : 1)
        return TimeZone(secondsFromGMT: seconds)
    }

    /// Stops the photo is brighter (+) or darker (−) than a correct exposure, from its average linear brightness.
    private static func brightnessError(_ source: CGImageSource) -> Double? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 256,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let w = thumb.width, h = thumb.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.draw(thumb, in: CGRect(x: 0, y: 0, width: w, height: h))
        var lut = [Double](repeating: 0, count: 256)
        for i in 0..<256 {
            let c = Double(i) / 255
            lut[i] = c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        var sum = 0.0
        for p in stride(from: 0, to: pixels.count, by: 4) {
            sum += 0.2126 * lut[Int(pixels[p])] + 0.7152 * lut[Int(pixels[p + 1])] + 0.0722 * lut[Int(pixels[p + 2])]
        }
        let mean = sum / Double(w * h)
        guard mean > 0 else { return nil }
        return min(max(log2(mean / target), -5), 5)
    }
}

// MARK: - Screen

/// Settings → Match your X-T50: learn a correction for the app's light readings from photos taken on the camera.
struct CalibrationView: View {
    @AppStorage("meterCalibration") private var calibration = 0.0
    @AppStorage("meterCalibrationPhotos") private var calibrationPhotos = 0
    @State private var picked: [PhotosPickerItem] = []
    @State private var results: [PhotoMatch] = []
    @State private var working = false

    private var offsets: [Double] { results.compactMap(\.offset).sorted() }
    private var median: Double? { offsets.isEmpty ? nil : offsets[offsets.count / 2] }
    private var spread: Double? {
        guard let median else { return nil }
        let deviations = offsets.map { abs($0 - median) }.sorted()
        return deviations[deviations.count / 2]
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Correction")
                    Spacer()
                    Text(Self.stops(calibration)).font(Theme.mono(15, .bold)).monospacedDigit()
                }
                Stepper("Adjust by ⅓ stop", value: $calibration, in: -5...5, step: 1.0 / 3)
                if calibration != 0 {
                    Button("Reset to 0", role: .destructive) {
                        calibration = 0
                        calibrationPhotos = 0
                    }
                }
            } footer: {
                Text(calibration == 0
                     ? "The app's readings are used as the iPhone measures them."
                     : "Every light reading is shifted by \(Self.stops(calibration))\(calibrationPhotos > 0 ? ", learned from \(calibrationPhotos) photos" : ""). Negative means the iPhone was reading brighter than your camera.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    step(1, "Keep this app open and pointed at the scene while you shoot. It notes its reading every second.")
                    step(2, "Take the photo on the X-T50. AUTO or A mode works best; manual photos are judged by how bright they came out.")
                    step(3, "Let Fujifilm's XApp copy the photos to your iPhone (it also keeps the camera's clock in sync).")
                    step(4, "Choose them here. Five or more photos in different light gives a steadier answer.")
                }
                .padding(.vertical, 4)
                PhotosPicker(selection: $picked, maxSelectionCount: 50, matching: .images, preferredItemEncoding: .current) {
                    Label("Choose X-T50 photos", systemImage: "photo.on.rectangle.angled")
                }
                if working {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Reading photos…").font(Theme.mono(12))
                    }
                }
            } header: {
                Text("Learn from your photos")
            }

            if !results.isEmpty {
                Section("Result") {
                    if let median, let spread {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(summary(median))
                                .font(Theme.mono(14, .bold))
                            Text("From \(offsets.count) of \(results.count) photos. " + (offsets.count < 3
                                 ? "Add a few more photos to be sure."
                                 : spread < 0.5 ? "The photos agree closely."
                                 : String(format: "They vary by about ±%.1f stops, so framing or mixed light differed between shots. More photos will steady it.", spread)))
                                .font(.footnote)
                                .foregroundStyle(Theme.inkMuted)
                        }
                        Button {
                            calibration = (median * 3).rounded() / 3
                            calibrationPhotos = offsets.count
                        } label: {
                            Text("Use \(Self.stops((median * 3).rounded() / 3))")
                        }
                        .buttonStyle(SignalButtonStyle())
                        .listRowInsets(EdgeInsets())
                    } else {
                        Text("None of these photos could be matched to an app reading. See the notes below.")
                            .font(.footnote)
                    }
                }
                Section("Photos") {
                    ForEach(results) { match in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(match.title).font(Theme.mono(13, .bold))
                                Spacer()
                                Text(match.offset.map { Self.stops($0) } ?? "skipped")
                                    .font(Theme.mono(12, .bold))
                                    .foregroundStyle(match.offset == nil ? Theme.inkMuted : Theme.signalText)
                            }
                            Text(match.detail).font(.caption).foregroundStyle(Theme.inkMuted)
                        }
                    }
                }
            }
        }
        .specForm()
        .navigationTitle("Match your X-T50")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: picked) { _, items in load(items) }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)").font(Theme.mono(11, .bold)).frame(width: 18, height: 18)
                .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            Text(text).font(.footnote)
        }
    }

    private func summary(_ median: Double) -> String {
        if abs(median) < 0.2 { return "The app already agrees with your camera." }
        return String(format: "The iPhone read %.1f stops %@ than your X-T50.", abs(median), median < 0 ? "brighter" : "darker")
    }

    private func load(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        working = true
        results = []
        ReadingLog.shared.flush()
        Task {
            var found: [PhotoMatch] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    found.append(PhotoMatch(title: "Photo", detail: "Couldn't load this photo.", offset: nil))
                    continue
                }
                let match = await Task.detached(priority: .userInitiated) { PhotoCalibrator.analyse(data) }.value
                found.append(match)
            }
            results = found
            working = false
            picked = []
        }
    }

    static func stops(_ value: Double) -> String {
        if abs(value) < 0.05 { return "±0 stops" }
        return String(format: "%+.1f stops", value).replacingOccurrences(of: "-", with: "−")
    }
}
