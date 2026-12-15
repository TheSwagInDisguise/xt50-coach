import AVFoundation
import SwiftUI

/// Live camera picture. Only one preview should be attached to the session at a time: the main viewfinder lets go
/// (`isActive: false`) while calibration mode shows its own, and a preview attaches on the next run-loop turn so
/// the other one has already let go.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var isActive = true
    /// Hands the preview layer out so taps can be converted to camera coordinates.
    var onLayer: ((AVCaptureVideoPreviewLayer) -> Void)? = nil

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        /// The session this view should show; nil while another preview has it.
        var wanted: AVCaptureSession?

        func sync(_ session: AVCaptureSession?) {
            wanted = session
            guard previewLayer.session !== session else { return }
            if session == nil {
                previewLayer.session = nil
            } else {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.previewLayer.session !== self.wanted else { return }
                    self.previewLayer.session = self.wanted
                }
            }
        }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        view.sync(isActive ? session : nil)
        onLayer?(view.previewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.sync(isActive ? session : nil)
    }

    static func dismantleUIView(_ uiView: PreviewView, coordinator: ()) {
        uiView.wanted = nil
        uiView.previewLayer.session = nil
    }
}
