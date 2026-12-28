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
import UniformTypeIdentifiers

struct PhotoLibraryPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (PickedImage) -> Void
    var onError: ((String) -> Void)? = nil

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = 1
        config.filter = .images
        // The stored bytes, not a transcoded copy: hidden data depends on the
        // exact pixels, and the file's real format is what diagnostics report.
        config.preferredAssetRepresentationMode = .current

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
                  provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { return }

            let parent = self.parent
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                let picked = data.flatMap(PickedImage.init(data:))
                let failure: String? = picked == nil
                    ? (error?.localizedDescription ?? String(localized: L10n.Error.imageDecodeFailed))
                    : nil
                Task { @MainActor in
                    if let picked {
                        parent.onPick(picked)
                    } else if let failure {
                        parent.onError?(failure)
                    }
                }
            }
        }
    }
}
