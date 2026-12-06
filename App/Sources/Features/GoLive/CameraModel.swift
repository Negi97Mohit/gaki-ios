import AVFoundation
import Observation
import SwiftUI

/// Sendable wrapper so the capture session can be started and stopped off the main thread.
final class CaptureBox: @unchecked Sendable {
    let session = AVCaptureSession()
}

@MainActor
@Observable
final class CameraModel {
    enum Access { case unknown, granted, denied }

    private(set) var access: Access = .unknown
    @ObservationIgnored let box = CaptureBox()
    @ObservationIgnored private var configured = false
    @ObservationIgnored private let queue = DispatchQueue(label: "com.gaki.camera")

    func start() async {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        access = granted ? .granted : .denied
        guard granted else { return }
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        configureIfNeeded()
        let box = self.box
        queue.async {
            if !box.session.isRunning { box.session.startRunning() }
        }
    }

    func stop() {
        let box = self.box
        queue.async {
            if box.session.isRunning { box.session.stopRunning() }
        }
    }

    private func configureIfNeeded() {
        guard !configured else { return }
        configured = true
        let session = box.session
        session.beginConfiguration()
        session.sessionPreset = .high
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }
        session.commitConfiguration()
    }
}

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        // layerClass guarantees this type.
        layer as! AVCaptureVideoPreviewLayer
    }
}

struct CameraPreview: UIViewRepresentable {
    let box: CaptureBox

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = box.session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}
}
