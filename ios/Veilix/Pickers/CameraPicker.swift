//
//  CameraPicker.swift
//  Veilix
//
//  Thin UIImagePickerController wrapper for the camera. Camera capture isn't
//  available through PHPickerViewController, so we keep UIImagePicker
//  specifically for `.camera` — that path requires NSCameraUsageDescription
//  (already set in Info.plist).
//

import SwiftUI

struct CameraPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (PickedImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = .camera
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
}

// MARK: - Coordinator

extension CameraPicker {
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onPick(PickedImage(image: image, format: .camera))
            }
            parent.isPresented = false
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.isPresented = false
        }
    }
}
