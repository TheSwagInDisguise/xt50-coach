import Foundation
import ImageIO
import PhotosUI
import SwiftUI

// MARK: - Reference captures

/// Calibration references: the iPhone's raw (uncalibrated) light reading of a scene, a snapshot of it, and when.
/// Photos taken afterwards on the X-T50 are paired with the latest reference before them.
@MainActor
final class CalibrationStore: ObservableObject {
    static let shared = CalibrationStore()

    struct Reference: Codable, Identifiable, Equatable {
        let id: UUID
        let date: Date
        /// Raw EV at ISO 100, before any calibration.
        let ev: Double
        let phone: String
    }

    @Published private(set) var references: [Reference] = []

    private let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Calibration", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    private var indexURL: URL { dir.appendingPathComponent("references.json") }

    private init() {
        if let data = try? Data(contentsOf: indexURL),
           let stored = try? JSONDecoder().decode([Reference].self, from: data) {
            references = stored
        }
    }

    func add(ev: Double, phone: String, jpeg: Data?) {
        let ref = Reference(id: UUID(), date: Date(), ev: ev, phone: phone)
        if let jpeg { try? jpeg.write(to: imageURL(ref.id), options: .atomic) }
        references.append(ref)
        save()
    }

    func remove(_ ref: Reference) {
        try? FileManager.default.removeItem(at: imageURL(ref.id))
        references.removeAll { $0.id == ref.id }
        save()
    }

    func removeAll() {
        for ref in references { try? FileManager.default.removeItem(at: imageURL(ref.id)) }
        references = []
        save()
    }

    func image(_ ref: Reference) -> UIImage? {
        UIImage(contentsOfFile: imageURL(ref.id).path)
    }

    func number(_ ref: Reference) -> Int {
        (references.firstIndex(of: ref) ?? 0) + 1
    }

    /// Suggested match for a photo: the latest reference captured before it (any time earlier).
    /// A minute of slack allows for the camera's clock being slightly off. The user can change it.
    func reference(for photoDate: Date) -> Reference? {
        references
            .filter { $0.date <= photoDate.addingTimeInterval(60) }
            .max { $0.date < $1.date }
    }

    private func imageURL(_ id: UUID) -> URL { dir.appendingPathComponent("\(id.uuidString).jpg") }

    private func save() {
        if let data = try? JSONEncoder().encode(references) { try? data.write(to: indexURL, options: .atomic) }
    }
}

// MARK: - Photo analysis

/// What an X-T50 photo says about the scene's brightness.
struct PhotoReading {
    let date: Date?
    let title: String
    let model: String
    /// Scene EV at ISO 100 that the camera exposed for, or nil if the photo can't be used.
    let ev: Double?
    let how: String
    let thumbnail: UIImage?
}

enum PhotoCalibrator {
    /// Correct exposure: average linear brightness of a typical scene, as a camera meter aims for.
    static let target = 0.18

    static func analyse(_ data: Data) -> PhotoReading {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return PhotoReading(date: nil, title: "Photo", model: "", ev: nil, how: "Couldn't open this file.", thumbnail: nil)
        }
        let thumb = thumbnail(source)
        func fail(_ title: String, _ model: String, _ why: String, _ date: Date? = nil) -> PhotoReading {
            PhotoReading(date: date, title: title, model: model, ev: nil, how: why,
                         thumbnail: thumb.map { UIImage(cgImage: $0) })
        }
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] else {
            return fail("Photo", "", "No shooting details in this file. Photos saved from Fujifilm's XApp keep them.")
        }
        let model = (props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] as? String ?? ""
        let date = captureDate(exif)
        guard let t = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue, t > 0,
              let n = (exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue, n > 0,
              let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.doubleValue, iso > 0 else {
            return fail("Photo", model, "Shutter speed, aperture or ISO is missing from this file.", date)
        }
        let title = "\(Scales.apertureLabel(n)) · \(Scales.shutterLabel(t)) · ISO \(Int(iso))"
        if let flash = (exif[kCGImagePropertyExifFlash] as? NSNumber)?.intValue, flash & 1 == 1 {
            return fail(title, model, "The flash fired, so the photo doesn't show the scene's own light.", date)
        }

        // The scene brightness these settings were right for.
        let settingsEV = Self.settingsEV(n: n, t: t, iso: iso)
        let program = (exif[kCGImagePropertyExifExposureProgram] as? NSNumber)?.intValue ?? 0
        if program >= 2 {
            // AUTO, P, A or S: the camera's own meter chose the exposure. Undo any exposure compensation.
            let bias = (exif[kCGImagePropertyExifExposureBiasValue] as? NSNumber)?.doubleValue ?? 0
            return PhotoReading(date: date, title: title, model: model, ev: settingsEV + bias,
                                how: "Camera's meter", thumbnail: thumb.map { UIImage(cgImage: $0) })
        }
        // Manual: judge from how bright the photo came out.
        guard let thumb, let error = brightnessError(thumb) else {
            return fail(title, model, "Couldn't read the photo's pixels.", date)
        }
        let how = abs(error) < 0.2 ? "Manual, well exposed" : String(format: "Manual, came out %+.1f stops", error)
        return PhotoReading(date: date, title: title, model: model, ev: settingsEV + error, how: how,
                            thumbnail: UIImage(cgImage: thumb))
    }

    /// Scene EV at ISO 100 that a combination of settings exposes correctly.
    static func settingsEV(n: Double, t: Double, iso: Double) -> Double {
        log2(n * n / t) - log2(iso / 100)
    }

    /// Stops a photo is brighter (+) or darker (−) than a correct exposure, from its average linear luminance.
    /// Clamped to ±5 stops: beyond that the picture is clipped and can't say more.
    static func stops(fromMeanLuminance mean: Double) -> Double? {
        guard mean > 0 else { return nil }
        return min(max(log2(mean / target), -5), 5)
    }

    /// sRGB-encoded 0…1 value to linear light.
    static func linear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func thumbnail(_ source: CGImageSource) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 256,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func captureDate(_ exif: [CFString: Any]) -> Date? {
        guard let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        formatter.timeZone = (exif[kCGImagePropertyExifOffsetTimeOriginal] as? String).flatMap(timeZone) ?? .current
        return formatter.date(from: text)
    }

    /// "+10:00" → a fixed-offset time zone.
    static func timeZone(_ offset: String) -> TimeZone? {
        let parts = offset.dropFirst().split(separator: ":").compactMap { Int($0) }
        guard let sign = offset.first, sign == "+" || sign == "-", parts.count == 2 else { return nil }
        let seconds = (parts[0] * 3600 + parts[1] * 60) * (sign == "-" ? -1 : 1)
        return TimeZone(secondsFromGMT: seconds)
    }

    /// Stops the photo is brighter (+) or darker (−) than a correct exposure, from its average linear brightness.
    static func brightnessError(_ image: CGImage) -> Double? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var lut = [Double](repeating: 0, count: 256)
        for i in 0..<256 { lut[i] = linear(Double(i) / 255) }
        var sum = 0.0
        for p in stride(from: 0, to: pixels.count, by: 4) {
            sum += 0.2126 * lut[Int(pixels[p])] + 0.7152 * lut[Int(pixels[p + 1])] + 0.0722 * lut[Int(pixels[p + 2])]
        }
        return stops(fromMeanLuminance: sum / Double(w * h))
    }
}

// MARK: - Calibration mode

/// Full-screen mode: capture reference readings with the phone, then take the same shots on the X-T50.
struct CalibrationModeView: View {
    @ObservedObject var camera: CameraManager
    @ObservedObject private var store = CalibrationStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showCompare = false
    @State private var flashOpacity = 0.0
    @State private var captureCount = 0
    @State private var showSetup = false
    @AppStorage("calibrationSetupSeen") private var setupSeen = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                viewfinder
                panel
            }
            .ignoresSafeArea(edges: .top)
            .background(Theme.ground.ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .navigationDestination(isPresented: $showCompare) { CalibrationView() }
            .sensoryFeedback(.impact, trigger: captureCount)
            .sheet(isPresented: $showSetup) { CalibrationSetupView() }
            .onAppear {
                // The first time, show how to set up the X-T50 before anything else.
                if CameraManager.isDemo {
                    showSetup = UserDefaults.standard.bool(forKey: "demoCalibrationSetup")
                } else if !setupSeen {
                    setupSeen = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showSetup = true }
                }
            }
        }
    }

    private var viewfinder: some View {
        ZStack {
            if CameraManager.isDemo {
                DemoSceneView(shot: .everyday)
            } else {
                CameraPreview(session: camera.session)
            }
            // Centre marker: aim this at the subject.
            Rectangle().strokeBorder(.white.opacity(0.8), lineWidth: 1.5).frame(width: 64, height: 64)
            Color.white.opacity(flashOpacity).allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .overlay(alignment: .top) {
            HStack {
                Text("Calibration mode").font(Theme.mono(12, .bold)).textCase(.uppercase)
                Spacer()
                Text(camera.ev100 == nil ? "EV –" : String(format: "EV %.1f", camera.rawEV ?? 0))
                    .font(Theme.mono(12, .bold)).monospacedDigit()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 28, height: 28)
                }
                .accessibilityLabel("Close calibration mode")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassEffect(.regular, in: .rect(cornerRadius: 12))
            .padding(.horizontal, 16)
            .padding(.top, 58)
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                instruction(1, "Aim the phone at what you're about to photograph and tap Capture.")
                instruction(2, "Take that shot on the X-T50 set up for matching: auto mode selector lever at AUTO, exposure compensation dial at 0, flash down. The framing only needs to be close.")
                instruction(3, "Repeat in a few kinds of light. Captures are kept, so copy the photos over whenever suits you and match them up in Compare.")
            }

            HStack(spacing: 16) {
                Button(action: capture) {
                    ZStack {
                        Circle().fill(Theme.signal).frame(width: 70, height: 70)
                        Circle().strokeBorder(Theme.ground, lineWidth: 2).frame(width: 63, height: 63)
                        Text("CAPTURE").font(Theme.mono(10, .bold)).foregroundStyle(Theme.onSignal)
                    }
                }
                .disabled(camera.rawEV == nil)
                .accessibilityLabel("Capture a reference reading")

                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            if store.references.isEmpty {
                                Text("No references yet").font(Theme.mono(11)).foregroundStyle(Theme.inkMuted)
                            }
                            ForEach(store.references) { ref in
                                referenceTile(ref).id(ref.id)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: store.references.count) { _, _ in
                        if let last = store.references.last { withAnimation { proxy.scrollTo(last.id) } }
                    }
                }
            }

            Button { showSetup = true } label: {
                Text("How to set up the X-T50 ›").font(Theme.mono(12, .bold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.signalText)

            HStack(spacing: 10) {
                Button("Compare with X-T50 photos") { showCompare = true }
                    .buttonStyle(SignalButtonStyle())
                    .disabled(store.references.isEmpty)
                if !store.references.isEmpty {
                    Button("Clear") { store.removeAll() }
                        .buttonStyle(OutlineButtonStyle())
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .background(Theme.ground)
        .overlay(alignment: .top) { Rectangle().fill(Theme.rule).frame(height: 1) }
    }

    private func instruction(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)").font(Theme.mono(10, .bold)).frame(width: 18, height: 18)
                .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            Text(text).font(.footnote).foregroundStyle(Theme.ink)
        }
    }

    private func referenceTile(_ ref: CalibrationStore.Reference) -> some View {
        VStack(spacing: 3) {
            Group {
                if let image = store.image(ref) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Theme.paper
                }
            }
            .frame(width: 52, height: 52)
            .clipped()
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            .overlay(alignment: .topLeading) {
                Text(String(format: "%02d", store.number(ref)))
                    .font(Theme.mono(9, .bold)).foregroundStyle(Theme.onSignal)
                    .padding(.horizontal, 3).background(Theme.signal)
            }
            Text(ref.date.formatted(date: .omitted, time: .shortened)).font(Theme.mono(9)).foregroundStyle(Theme.inkMuted)
        }
        .contextMenu {
            Button("Delete", role: .destructive) { store.remove(ref) }
        }
    }

    private func capture() {
        guard let ev = camera.rawEV else { return }
        let phone = camera.phoneReading
        captureCount += 1
        flashOpacity = 0.7
        withAnimation(.easeOut(duration: 0.35)) { flashOpacity = 0 }
        camera.captureJPEG { data in
            Task { @MainActor in CalibrationStore.shared.add(ev: ev, phone: phone, jpeg: data) }
        }
    }
}

// MARK: - Setting up the camera

/// How to set the X-T50 for the matching shots: its own meter chooses the exposure, with nothing added on top.
/// Wording comes from the control descriptions already checked against the owner's manual.
struct CalibrationSetupView: View {
    var showsDone = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var selected: CameraControl? = .autoLever

    static let steps: [ControlStep] = [
        ControlStep(
            control: .autoLever,
            title: "Auto mode selector lever → AUTO",
            detail: "Top plate, by the shutter speed dial. In AUTO the camera decides the shutter speed, aperture and ISO from its own meter, which is exactly what the app compares with. The shutter speed dial and aperture positions don't matter while it's in AUTO.",
            link: .shootingMode),
        ControlStep(
            control: .expCompDial,
            title: "Exposure compensation dial → 0",
            detail: "Top plate, far right. At 0 the photo shows what the meter itself chose, with nothing made brighter or darker on purpose.",
            link: .exposureComp),
        ControlStep(
            control: .flashLever,
            title: "Flash down",
            detail: "Leave the flash closed (don't flip the ⚡ flash pop-up lever). A flash photo doesn't show the scene's own light, so the app skips it.",
            link: .flash),
        ControlStep(
            control: .shutterButton,
            title: "Same scene, soon after",
            detail: "Point at roughly what the phone captured, half-press to focus and meter, then press fully. Take it within a few minutes, before the light changes.",
            link: .parts),
    ]

    var body: some View {
        if showsDone {
            NavigationStack { content.toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            } }
            .tint(Color.accentColor)
        } else {
            content
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Set up for matching").specHeading()
                    Text("For these shots, let the camera's meter choose the exposure. You'll set everything by hand again afterwards.")
                        .font(.footnote).foregroundStyle(Theme.inkMuted)
                    CameraDiagram(highlight: selected, showsLegend: false)
                    VStack(spacing: 0) {
                        ForEach(Array(Self.steps.enumerated()), id: \.element.id) { index, step in
                            StepRow(number: index + 1, step: step, selected: selected == step.control,
                                    onManual: { openURL($0) }) {
                                withAnimation(.snappy) { selected = step.control }
                            }
                        }
                    }
                }
                .card()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Already in P, A or S?").font(Theme.mono(12, .bold)).textCase(.uppercase)
                    Text("That works too: the meter still picks the exposure, and the app reads its choice from the photo and takes out any exposure compensation. Photos taken in M are judged by how bright they came out instead, which is less exact.")
                        .font(.footnote).foregroundStyle(Theme.inkMuted)
                }
                .card()
            }
            .padding(16)
        }
        .background(Theme.ground)
        .navigationTitle("Set up the X-T50")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Compare and apply

/// Pairs X-T50 photos with the references, shows them side by side and works out the correction.
struct CalibrationView: View {
    @AppStorage("meterCalibration") private var calibration = 0.0
    @AppStorage("meterCalibrationPhotos") private var calibrationPhotos = 0
    @ObservedObject private var store = CalibrationStore.shared
    /// Shown from Settings: opens calibration mode (which needs the live camera).
    var openMode: (() -> Void)? = nil

    struct Pair: Identifiable {
        let id = UUID()
        let photo: PhotoReading
        var reference: CalibrationStore.Reference?
        var include: Bool
        /// The user picked the reference rather than accepting the suggestion.
        var chosen = false
        var offset: Double? {
            guard let ev = photo.ev, let reference else { return nil }
            return ev - reference.ev
        }
    }

    @State private var picked: [PhotosPickerItem] = []
    @State private var pairs: [Pair] = []
    @State private var working = false

    private var offsets: [Double] { pairs.filter(\.include).compactMap(\.offset).sorted() }
    private var median: Double? { offsets.isEmpty ? nil : offsets[offsets.count / 2] }
    private var spread: Double? {
        guard let median else { return nil }
        let deviations = offsets.map { abs($0 - median) }.sorted()
        return deviations[deviations.count / 2]
    }

    var body: some View {
        List {
            SpecSection {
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
                     ? "Light readings are used as the iPhone measures them."
                     : "Every light reading is shifted by \(Self.stops(calibration))\(calibrationPhotos > 0 ? ", learned from \(calibrationPhotos) photos" : ""). Negative means the iPhone was reading brighter than your camera.")
            }

            SpecSection {
                if let openMode {
                    Button {
                        openMode()
                    } label: {
                        Label("Open calibration mode", systemImage: "scope")
                    }
                }
                NavigationLink {
                    CalibrationSetupView(showsDone: false)
                } label: {
                    Label("How to set up the X-T50", systemImage: "dial.low")
                }
                Text(store.references.isEmpty
                     ? "No references yet. In calibration mode, capture the scene with the phone, then take the same shot on the X-T50."
                     : "\(store.references.count) reference\(store.references.count == 1 ? "" : "s") captured. Choose the X-T50 photos you took of them. Each is matched to the latest snapshot before it; tap a snapshot to pick a different one.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
                PhotosPicker(selection: $picked, maxSelectionCount: 50, matching: .images, preferredItemEncoding: .current) {
                    Label("Choose X-T50 photos", systemImage: "photo.on.rectangle.angled")
                }
                .disabled(store.references.isEmpty)
                if working {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Reading photos…").font(Theme.mono(12))
                    }
                }
            } header: {
                Text("Compare with your camera")
            }

            if !pairs.isEmpty {
                SpecSection("Result") {
                    if let median, let spread {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(summary(median)).font(Theme.mono(14, .bold))
                            Text("From \(offsets.count) pair\(offsets.count == 1 ? "" : "s"). " + (offsets.count < 3
                                 ? "A few more in different light will make it surer."
                                 : spread < 0.5 ? "They agree closely."
                                 : String(format: "They vary by about ±%.1f stops; untick any pair that isn't the same scene.", spread)))
                                .font(.footnote)
                                .foregroundStyle(Theme.inkMuted)
                        }
                        let rounded = (median * 3).rounded() / 3
                        Button("Use \(Self.stops(rounded))") {
                            calibration = rounded
                            calibrationPhotos = offsets.count
                        }
                        .buttonStyle(SignalButtonStyle())
                        .listRowInsets(EdgeInsets())
                    } else {
                        Text("No usable pairs yet. See the notes below.").font(.footnote)
                    }
                }
                SpecSection("Pairs") {
                    ForEach($pairs) { $pair in
                        PairRow(pair: $pair, store: store)
                    }
                }
            }
        }
        .specForm()
        .navigationTitle("Match your X-T50")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: picked) { _, items in load(items) }
    }

    private func summary(_ median: Double) -> String {
        if abs(median) < 0.2 { return "The app already agrees with your camera." }
        return String(format: "The iPhone read %.1f stops %@ than your X-T50.", abs(median), median < 0 ? "brighter" : "darker")
    }

    private func load(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        working = true
        Task {
            var found: [Pair] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                let photo = await Task.detached(priority: .userInitiated) { PhotoCalibrator.analyse(data) }.value
                let reference = photo.date.flatMap { store.reference(for: $0) }
                found.append(Pair(photo: photo, reference: reference, include: photo.ev != nil && reference != nil))
            }
            pairs = found.sorted { ($0.photo.date ?? .distantPast) < ($1.photo.date ?? .distantPast) }
            working = false
            picked = []
        }
    }

    static func stops(_ value: Double) -> String {
        if abs(value) < 0.05 { return "±0 stops" }
        return String(format: "%+.1f stops", value).replacingOccurrences(of: "-", with: "−")
    }
}

/// Phone reference and X-T50 photo side by side, with the difference and an include switch.
/// Tapping the phone snapshot lets the user choose which reference this photo belongs to.
private struct PairRow: View {
    @Binding var pair: CalibrationView.Pair
    let store: CalibrationStore
    @State private var choosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button { choosing = true } label: {
                    tile(pair.reference.flatMap { store.image($0) },
                         label: pair.reference.map { String(format: "REF %02d ▾", store.number($0)) } ?? "CHOOSE ▾")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Change which snapshot this photo matches")
                tile(pair.photo.thumbnail, label: "X-T50")
                VStack(alignment: .leading, spacing: 3) {
                    Text(pair.photo.title).font(Theme.mono(12, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    if let offset = pair.offset {
                        Text(CalibrationView.stops(offset)).font(Theme.mono(14, .bold)).foregroundStyle(Theme.signalText)
                    }
                    Text(detail).font(.caption2).foregroundStyle(Theme.inkMuted).lineLimit(4)
                }
            }
            if pair.offset != nil {
                Toggle("Same scene, use this pair", isOn: $pair.include).font(.footnote)
            }
        }
        .padding(.vertical, 2)
        .opacity(pair.offset == nil || pair.include ? 1 : 0.55)
        .sheet(isPresented: $choosing) {
            ReferencePicker(store: store, selected: pair.reference) { ref in
                pair.reference = ref
                pair.chosen = true
                pair.include = ref != nil && pair.photo.ev != nil
            }
        }
    }

    private var detail: String {
        guard let ev = pair.photo.ev else { return pair.photo.how }
        let taken = pair.photo.date.map { " Taken \($0.formatted(date: .abbreviated, time: .shortened))." } ?? ""
        guard let ref = pair.reference else {
            return "No snapshot matched. Tap Choose to pick one.\(taken)"
        }
        return "\(pair.photo.how): EV \(String(format: "%.1f", ev)). Phone: EV \(String(format: "%.1f", ref.ev)), \(ref.date.formatted(date: .abbreviated, time: .shortened))\(pair.chosen ? "" : " (suggested by time)").\(taken)"
    }

    private func tile(_ image: UIImage?, label: String) -> some View {
        VStack(spacing: 2) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Theme.paper
                }
            }
            .frame(width: 64, height: 64)
            .clipped()
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            Text(label).font(Theme.mono(9, .bold)).foregroundStyle(Theme.inkMuted)
        }
    }
}

/// Grid of captured snapshots to match a photo with.
private struct ReferencePicker: View {
    @ObservedObject var store: CalibrationStore
    let selected: CalibrationStore.Reference?
    let onPick: (CalibrationStore.Reference?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 12) {
                    ForEach(store.references.reversed()) { ref in
                        Button {
                            onPick(ref)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Group {
                                    if let image = store.image(ref) {
                                        Image(uiImage: image).resizable().scaledToFill()
                                    } else {
                                        Theme.paper
                                    }
                                }
                                .frame(height: 100)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .overlay(Rectangle().strokeBorder(ref == selected ? Theme.signal : Theme.rule,
                                                                  lineWidth: ref == selected ? 3 : 1))
                                .overlay(alignment: .topLeading) {
                                    Text(String(format: "%02d", store.number(ref)))
                                        .font(Theme.mono(10, .bold)).foregroundStyle(Theme.onSignal)
                                        .padding(.horizontal, 4).background(Theme.signal)
                                }
                                Text(ref.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(Theme.mono(10)).foregroundStyle(Theme.ink)
                                Text(String(format: "EV %.1f", ref.ev)).font(Theme.mono(10)).foregroundStyle(Theme.inkMuted)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                Button("No match: leave this photo out") {
                    onPick(nil)
                    dismiss()
                }
                .buttonStyle(OutlineButtonStyle())
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .navigationTitle("Which snapshot is this?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}
