import AVFoundation
import Combine
import CoreImage
import UIKit
import Vision

/// Uses the iPhone camera as a reflected light meter and on-device scene recogniser.
final class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()

    /// Scene brightness as EV at ISO 100.
    @Published var ev100: Double?
    @Published var phoneReading = ""
    @Published var detectedShot: ShotType?
    @Published var detectedReason = ""
    @Published var permissionDenied = false

    private let sessionQueue = DispatchQueue(label: "camera.session")
    private let videoQueue = DispatchQueue(label: "camera.video")
    private var device: AVCaptureDevice?
    private var configured = false
    private var smoothedEV: Double?
    private var lastPublish = Date.distantPast
    private var lastClassify = Date.distantPast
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
        let ev = defaults.object(forKey: "demoEV") != nil ? defaults.double(forKey: "demoEV") : 13
        let shot = ShotType(rawValue: defaults.string(forKey: "demoShot") ?? "") ?? .landscape
        let phoneISO = ev < 8 ? 800.0 : 50.0
        let t = ExposureEngine.time(n: 1.8, iso: phoneISO, ev: ev)
        ev100 = ev
        phoneReading = "Demo · iPhone: f/1.8 · \(Scales.shutterLabel(t)) · ISO \(Int(phoneISO))"
        detectedShot = shot
        detectedReason = "demo scene"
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

        let now = Date()
        if now.timeIntervalSince(lastPublish) > 0.25 {
            lastPublish = now
            let reading = "iPhone: \(Scales.apertureLabel(n)) · \(Scales.shutterLabel(t)) · ISO \(Int(iso))"
            DispatchQueue.main.async {
                self.ev100 = smoothed
                self.phoneReading = reading
            }
        }

        if now.timeIntervalSince(lastClassify) > 1.5, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) {
            lastClassify = now
            classify(pixels, ev: smoothed)
        }
    }

    private func classify(_ pixels: CVPixelBuffer, ev: Double) {
        let classifyRequest = VNClassifyImageRequest()
        let faceRequest = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .right, options: [:])
        try? handler.perform([classifyRequest, faceRequest])

        let faces = faceRequest.results ?? []
        let bigFace = faces.contains { $0.boundingBox.width * $0.boundingBox.height > 0.02 }
        let labels = (classifyRequest.results ?? [])
            .filter { $0.confidence > 0.25 }
            .prefix(12)
            .map { $0.identifier }

        let decision = SceneDetector.decide(ev: ev, bigFace: bigFace, labels: Array(labels))
        DispatchQueue.main.async {
            self.detectedShot = decision.shot
            self.detectedReason = decision.reason
        }
    }
}

enum SceneDetector {
    static let actionWords = ["sport", "dog", "cat", "animal", "bird", "car", "bicycle", "vehicle", "ball",
                              "horse", "motorcycle", "skateboard", "surf", "ski", "train", "aircraft"]
    static let landscapeWords = ["mountain", "sky", "landscape", "beach", "waterfall", "lake", "ocean", "sea",
                                 "field", "forest", "sunset", "sunrise", "shore", "hill", "canyon", "desert",
                                 "cloud", "river", "valley", "grass", "tree"]

    static func decide(ev: Double, bigFace: Bool, labels: [String]) -> (shot: ShotType, reason: String) {
        let evText = String(format: "EV %.0f", ev)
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

    private static func pretty(_ label: String) -> String {
        label.replacingOccurrences(of: "_", with: " ")
    }
}
