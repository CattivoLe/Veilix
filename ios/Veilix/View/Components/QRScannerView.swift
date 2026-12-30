//
//  QRScannerView.swift
//  Veilix
//
//  Live camera that reads one QR code. Frames are never kept.
//

import AVFoundation
import SwiftUI

struct QRScannerView: UIViewRepresentable {
    let onFound: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.videoGravity = .resizeAspectFill
        view.previewLayer.session = context.coordinator.session
        context.coordinator.start()
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) { }

    static func dismantleUIView(_ view: PreviewView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        /// The picture has to turn with the interface.
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let connection = previewLayer.connection, let scene = window?.windowScene else { return }
            let orientation = AVCaptureVideoOrientation(rawValue: scene.interfaceOrientation.rawValue)
            if let orientation, connection.isVideoOrientationSupported {
                connection.videoOrientation = orientation
            }
        }
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        nonisolated(unsafe) let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "veilix.qr")
        private let onFound: (String) -> Void
        private var isDone = false

        init(onFound: @escaping (String) -> Void) {
            self.onFound = onFound
        }

        nonisolated deinit { }

        func start() {
            guard
                let camera = AVCaptureDevice.default(for: .video),
                let input = try? AVCaptureDeviceInput(device: camera),
                session.canAddInput(input)
            else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            queue.async { [session] in session.startRunning() }
        }

        func stop() {
            queue.async { [session] in session.stopRunning() }
        }

        nonisolated func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput objects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            guard let text = objects.lazy.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first
            else { return }
            // Delivered on the main queue, as asked above.
            MainActor.assumeIsolated {
                guard !isDone else { return }
                isDone = true
                onFound(text)
            }
        }
    }
}
