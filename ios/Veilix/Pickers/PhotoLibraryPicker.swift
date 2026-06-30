//
//  PhotoLibraryPicker.swift
//  Veilix
//
//  PHPickerViewController-based gallery picker. Runs out-of-process, doesn't
//  require NSPhotoLibraryUsageDescription, and has smooth presentation
//  animation even on first launch (unlike the legacy UIImagePickerController).
//

import SwiftUI
import PhotosUI

struct PhotoLibraryPicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Binding var isPresented: Bool
    var onError: ((String) -> Void)? = nil

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = 1
        config.filter = .images
        // Use compatible representation so we get UIImage-friendly types
        // (HEIC gets transcoded to a usable format).
        config.preferredAssetRepresentationMode = .compatible

        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
}

// MARK: - Coordinator

extension PhotoLibraryPicker {
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoLibraryPicker

        init(_ parent: PhotoLibraryPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.isPresented = false

            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }

            let parent = self.parent
            provider.loadObject(ofClass: UIImage.self) { reading, error in
                let loaded = reading as? UIImage
                let failure: String? = loaded == nil
                    ? (error?.localizedDescription ?? String(localized: L10n.Error.imageDecodeFailed))
                    : nil
                Task { @MainActor in
                    if let loaded {
                        parent.image = loaded
                    } else if let failure {
                        parent.onError?(failure)
                    }
                }
            }
        }
    }
}
