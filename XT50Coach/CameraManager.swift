import AVFoundation
import Combine
import CoreImage
import UIKit
import Vision

/// Uses the iPhone camera as a reflected light meter and on-device scene recogniser.
final class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()

    /// Scene brightness as EV at ISO 100, with the user's calibration applied.
    @Published var ev100: Double?
    /// The iPhone's own reading before calibration (used by calibration mode).
    @Published var rawEV: Double?
    @Published var phoneReading = ""
    @Published var detectedShot: ShotType?
    @Published var detectedReason = ""
    /// What Full Auto is currently seeing (labels, faces, the shot it's leaning towards).
    @Published var observation: SceneObservation?
    @Published var permissionDenied = false
    /// Where the user tapped to meter, as a fraction of the viewfinder (0…1); nil = whole-frame metering.
    @Published private(set) var spot: CGPoint?
    /// Spread between the dark and bright parts of the frame, in stops (2nd to 98th percentile of brightness).
    @Published var contrast: Double?
    /// Set by the viewfinder so taps can be converted to the camera's coordinates.
    weak var previewLayer: AVCaptureVideoPreviewLayer?

    private let sessionQueue = DispatchQueue(label: "camera.session")
    private let videoQueue = DispatchQueue(label: "camera.video")
    private var device: AVCaptureDevice?
    private var configured = false
    private var smoothedEV: Double?
    private var lastPublish = Date.distantPast
    private var lastClassify = Date.distantPast
    /// Hysteresis for Full Auto; only touched on `videoQueue`.
    private var stabilizer = SceneStabilizer()
    /// Pending request for a still frame; only touched on `videoQueue`.
    private var snapshotHandler: ((Data?) -> Void)?
    private static let ciContext = CIContext()

    /// Demo mode: always on in the Simulator (no camera), or launch with `-demo YES`.
    static let isDemo: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        return UserDefaults.standard.bool(forKey: "demo")
        #endif
    }()

    func start() {
        if Self.isDemo {
            loadDemo()
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { self.configureAndRun() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.sessionQueue.async { self.configureAndRun() }
                } else {
                    DispatchQueue.main.async { self.permissionDenied = true }
                }
            }
        default:
            permissionDenied = true
        }
    }

    /// Fake reading for the Simulator and screenshots. Override with `-demoEV 12 -demoShot landscape`.
    private func loadDemo() {
        let defaults = UserDefaults.standard
        // Launch arguments starting with "-" are read as keys, so negative values are written "m6" for -6.
        var ev = defaults.string(forKey: "demoEV").flatMap { Double($0.replacingOccurrences(of: "m", with: "-")) } ?? 13
        // Spot metering in the illustrated scene: the sky is brighter than the ground.
        if let spot { ev += spot.y < 0.55 ? 1 : -1.7 }
        let shot = ShotType(rawValue: defaults.string(forKey: "demoShot") ?? "") ?? .landscape
        let phoneISO = ev < 8 ? 800.0 : 50.0
        let t = ExposureEngine.time(n: 1.8, iso: phoneISO, ev: ev)
        ev100 = ev
        rawEV = ev
        phoneReading = "Demo · iPhone: f/1.8 · \(Scales.shutterLabel(t)) · ISO \(Int(phoneISO))"
        detectedShot = shot
        detectedReason = "demo scene"
        observation = SceneObservation.demo(for: shot, ev: ev)
        contrast = defaults.string(forKey: "demoContrast").flatMap { Double($0) } ?? 6
    }

    // MARK: Tap to meter

    /// Meters at a point of the viewfinder: `normalized` is 0…1 across it, `layerPoint` is in preview-layer points.
    func meter(atNormalized normalized: CGPoint, layerPoint: CGPoint?) {
        spot = normalized
        if Self.isDemo {
            loadDemo()
            return
        }
        guard let layer = previewLayer, let layerPoint else { return }
        let devicePoint = layer.captureDevicePointConverted(fromLayerPoint: layerPoint)
        sessionQueue.async { self.setExposurePoint(devicePoint) }
    }

    /// Back to metering the whole frame.
    func clearSpot() {
        guard spot != nil else { return }
        spot = nil
        if Self.isDemo {
            loadDemo()
            return
        }
        sessionQueue.async { self.setExposurePoint(CGPoint(x: 0.5, y: 0.5)) }
    }

    private func setExposurePoint(_ point: CGPoint) {
        guard let cam = device, cam.isExposurePointOfInterestSupported else { return }
        do {
            try cam.lockForConfiguration()
            cam.exposurePointOfInterest = point
            // The point only takes effect when the exposure mode is set again.
            cam.exposureMode = .continuousAutoExposure
            cam.unlockForConfiguration()
        } catch {}
    }

    /// Brightness spread of a frame in stops: the 98th against the 2nd percentile of luma, converted to linear
    /// light (gamma ≈ 2.2). The darkest values are floored at 4/255, so the answer tops out around 13 stops.
    static func contrastStops(_ pixels: CVPixelBuffer) -> Double? {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        let format = CVPixelBufferGetPixelFormatType(pixels)
        var histogram = [Int](repeating: 0, count: 256)
        var samples = 0
        let videoRange = format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        if CVPixelBufferIsPlanar(pixels) {
            guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return nil }
            let w = CVPixelBufferGetWidthOfPlane(pixels, 0), h = CVPixelBufferGetHeightOfPlane(pixels, 0)
            let row = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0)
            let bytes = base.assumingMemoryBound(to: UInt8.self)
            for y in stride(from: 0, to: h, by: 8) {
                for x in stride(from: 0, to: w, by: 8) {
                    var v = Int(bytes[y * row + x])
                    if videoRange { v = min(255, max(0, (v - 16) * 255 / 219)) }
                    histogram[v] += 1
                    samples += 1
                }
            }
        } else if format == kCVPixelFormatType_32BGRA {
            guard let base = CVPixelBufferGetBaseAddress(pixels) else { return nil }
            let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels)
            let row = CVPixelBufferGetBytesPerRow(pixels)
            let bytes = base.assumingMemoryBound(to: UInt8.self)
            for y in stride(from: 0, to: h, by: 8) {
                for x in stride(from: 0, to: w, by: 8) {
                    let p = y * row + x * 4
                    let v = (722 * Int(bytes[p]) + 7152 * Int(bytes[p + 1]) + 2126 * Int(bytes[p + 2])) / 10000
                    histogram[v] += 1
                    samples += 1
                }
            }
        } else {
            return nil
        }
        return contrastStops(histogram: histogram, samples: samples)
    }

    static func contrastStops(histogram: [Int], samples: Int) -> Double? {
        guard samples > 0 else { return nil }
        func percentile(_ fraction: Double) -> Int {
            let target = Int(Double(samples) * fraction)
            var running = 0
            for (value, count) in histogram.enumerated() {
                running += count
                if running > target { return value }
            }
            return histogram.count - 1
        }
        func linear(_ v: Int) -> Double { pow(Double(max(v, 4)) / 255, 2.2) }
        return log2(linear(percentile(0.98)) / linear(percentile(0.02)))
    }

    /// Grabs the next camera frame as a downscaled JPEG (long side 1024px keeps Claude's image tokens low).
    func captureJPEG(completion: @escaping (Data?) -> Void) {
        videoQueue.async {
            if self.session.isRunning {
                self.snapshotHandler = completion
            } else {
                DispatchQueue.main.async { completion(nil) }
            }
        }
    }

    private static func jpeg(from pixels: CVPixelBuffer, maxDimension: CGFloat) -> Data? {
        var image = CIImage(cvPixelBuffer: pixels).oriented(.right)
        let longest = max(image.extent.width, image.extent.height)
        if longest > maxDimension {
            let scale = maxDimension / longest
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }
        guard let cgImage = ciContext.createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.7)
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func configureAndRun() {
        if !configured {
            session.beginConfiguration()
            session.sessionPreset = .high
            guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: cam),
                  session.canAddInput(input) else {
                session.commitConfiguration()
                return
            }
            session.addInput(input)

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: videoQueue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()

            do {
                try cam.lockForConfiguration()
                if cam.isExposureModeSupported(.continuousAutoExposure) {
                    cam.exposureMode = .continuousAutoExposure
                }
                cam.setExposureTargetBias(0, completionHandler: nil)
                // HDR video and tone mapping make the phone hold its exposure down for highlights and brighten
                // the picture afterwards, which reads as a brighter scene than the X-T50's meter sees.
                if cam.activeFormat.isVideoHDRSupported {
                    cam.automaticallyAdjustsVideoHDREnabled = false
                    cam.isVideoHDREnabled = false
                }
                if cam.activeFormat.isGlobalToneMappingSupported {
                    cam.isGlobalToneMappingEnabled = false
                }
                cam.unlockForConfiguration()
            } catch {}

            device = cam
            configured = true
        }
        if !session.isRunning { session.startRunning() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        if let handler = snapshotHandler, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) {
            snapshotHandler = nil
            let data = Self.jpeg(from: pixels, maxDimension: 1024)
            DispatchQueue.main.async { handler(data) }
        }
        guard let cam = device else { return }
        let t = CMTimeGetSeconds(cam.exposureDuration)
        let iso = Double(cam.iso)
        let n = Double(cam.lensAperture)
        guard t > 0, iso > 0, n > 0, t.isFinite else { return }

        // EV the phone's current settings expose for, corrected by how far it is from its own target.
        let ev = log2(n * n / t) - log2(iso / 100) + Double(cam.exposureTargetOffset)
        let smoothed = smoothedEV.map { $0 * 0.85 + ev * 0.15 } ?? ev
        smoothedEV = smoothed

        // Correction learned from the user's own X-T50 photos (Settings → Match your X-T50).
        let calibration = UserDefaults.standard.double(forKey: "meterCalibration")
        let now = Date()
        if now.timeIntervalSince(lastPublish) > 0.25 {
            lastPublish = now
            var reading = "iPhone: \(Scales.apertureLabel(n)) · \(Scales.shutterLabel(t)) · ISO \(Int(iso))"
            if abs(calibration) >= 0.05 {
                reading += String(format: " · cal %+.1f", calibration)
            }
            DispatchQueue.main.async {
                self.ev100 = smoothed + calibration
                self.rawEV = smoothed
                self.phoneReading = reading
            }
        }

        if now.timeIntervalSince(lastClassify) > 1.0, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) {
            lastClassify = now
            classify(pixels, ev: smoothed + calibration)
        }
    }

    private func classify(_ pixels: CVPixelBuffer, ev: Double) {
        let classifyRequest = VNClassifyImageRequest()
        let faceRequest = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .right, options: [:])
        try? handler.perform([classifyRequest, faceRequest])
        let contrast = Self.contrastStops(pixels)

        let faces = faceRequest.results ?? []
        let bigFace = faces.contains { $0.boundingBox.width * $0.boundingBox.height > 0.02 }
        let classified = (classifyRequest.results ?? [])
            .filter { $0.confidence > 0.25 }
            .prefix(12)
        let labels = classified.map { $0.identifier }

        let decision = SceneDetector.decide(ev: ev, bigFace: bigFace, labels: Array(labels))
        let stable = stabilizer.update(decision)
        let observation = SceneObservation(
            labels: classified.prefix(4).map { SceneLabel(name: SceneDetector.pretty($0.identifier), confidence: Double($0.confidence)) },
            faces: faces.count, ev: ev, candidate: decision.shot, candidateReason: decision.reason,
            streak: stabilizer.streak, needed: SceneStabilizer.needed)
        DispatchQueue.main.async {
            self.detectedShot = stable.shot
            self.detectedReason = stable.reason
            self.observation = observation
            self.contrast = contrast
        }
    }
}

struct SceneLabel: Hashable {
    let name: String
    let confidence: Double
}

/// One pass of Full Auto's on-device recognition.
struct SceneObservation: Equatable {
    var labels: [SceneLabel]
    var faces: Int
    var ev: Double
    /// What this frame looks like; Full Auto only switches once it has seen it `needed` times in a row.
    var candidate: ShotType
    var candidateReason: String
    var streak: Int
    var needed: Int

    static func demo(for shot: ShotType, ev: Double) -> SceneObservation {
        let labels: [(String, Double)]
        switch shot {
        case .portrait: labels = [("people", 0.91), ("adult", 0.74), ("sky", 0.48)]
        case .landscape: labels = [("mountain", 0.86), ("sky", 0.81), ("hill", 0.52), ("outdoor", 0.44)]
        case .action: labels = [("sport", 0.78), ("ball", 0.61), ("grass", 0.40)]
        case .everyday: labels = [("building", 0.83), ("street", 0.64), ("city", 0.51)]
        case .lowLight: labels = [("building", 0.71), ("night", 0.55), ("street", 0.42)]
        case .night: labels = [("night", 0.80), ("mountain", 0.47), ("moon", 0.41)]
        case .astro: labels = [("night sky", 0.88), ("star", 0.63), ("mountain", 0.37)]
        }
        return SceneObservation(labels: labels.map { SceneLabel(name: $0.0, confidence: $0.1) },
                                faces: shot == .portrait ? 1 : 0, ev: ev, candidate: shot,
                                candidateReason: "demo scene", streak: SceneStabilizer.needed,
                                needed: SceneStabilizer.needed)
    }
}

/// Keeps Full Auto from flickering: a new shot type must win several classifications in a row.
struct SceneStabilizer {
    static let needed = 3
    private(set) var current: (shot: ShotType, reason: String)?
    private var candidate: ShotType?
    private(set) var streak = 0

    mutating func update(_ decision: (shot: ShotType, reason: String)) -> (shot: ShotType, reason: String) {
        if decision.shot == candidate {
            streak += 1
        } else {
            candidate = decision.shot
            streak = 1
        }
        if current == nil || current?.shot == decision.shot || streak >= Self.needed {
            current = decision
        }
        return current ?? decision
    }
}

enum SceneDetector {
    static let actionWords = ["sport", "dog", "cat", "animal", "bird", "car", "bicycle", "vehicle", "ball",
                              "horse", "motorcycle", "skateboard", "surf", "ski", "train", "aircraft"]
    static let landscapeWords = ["mountain", "sky", "landscape", "beach", "waterfall", "lake", "ocean", "sea",
                                 "field", "forest", "sunset", "sunrise", "shore", "hill", "canyon", "desert",
                                 "cloud", "river", "valley", "grass", "tree"]

    static let skyWords = ["sky", "star", "night", "moon", "milky", "aurora", "galaxy"]

    static func decide(ev: Double, bigFace: Bool, labels: [String]) -> (shot: ShotType, reason: String) {
        let evText = String(format: "EV %.0f", ev)
        if ev < 0 && !bigFace {
            if let l = labels.first(where: { matches($0, skyWords) }) {
                return (.astro, "dark sky (\(evText)), saw “\(pretty(l))”")
            }
            if labels.isEmpty && ev < -2 {
                return (.astro, "almost no light (\(evText)) — point at the sky for stars")
            }
        }
        if ev < 3 { return (.night, "very dark (\(evText)) — a tripod will help") }
        if bigFace { return (.portrait, "face detected") }
        if let l = labels.first(where: { matches($0, actionWords) }) { return (.action, "saw “\(pretty(l))”") }
        if ev < 7 { return (.lowLight, "dim light (\(evText))") }
        if let l = labels.first(where: { matches($0, landscapeWords) }) { return (.landscape, "saw “\(pretty(l))”") }
        if let l = labels.first { return (.everyday, "saw “\(pretty(l))”") }
        return (.everyday, "general scene")
    }

    private static func matches(_ label: String, _ words: [String]) -> Bool {
        words.contains { label.lowercased().contains($0) }
    }

    static func pretty(_ label: String) -> String {
        label.replacingOccurrences(of: "_", with: " ")
    }
}
