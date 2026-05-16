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
            picker.dismiss(animated: true)

            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }

            provider.loadObject(ofClass: UIImage.self) { [weak self] reading, error in
                DispatchQueue.main.async {
                    if let image = reading as? UIImage {
                        self?.parent.image = image
                    } else {
                        let message = error?.localizedDescription
                            ?? String(localized: L10n.Error.imageDecodeFailed)
                        self?.parent.onError?(message)
                    }
                }
            }
        }
    }
}
