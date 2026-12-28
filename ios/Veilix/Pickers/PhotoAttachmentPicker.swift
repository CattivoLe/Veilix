//
//  PhotoAttachmentPicker.swift
//  Veilix
//
//  Gallery picker for a photo to hide, as opposed to `PhotoLibraryPicker`,
//  which picks the carrier. Hands back the file's bytes untouched: they are
//  recompressed (and stripped of metadata) by `PhotoAttachmentCompressor`.
//

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct PhotoAttachmentPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (Data) -> Void
    var onError: ((String) -> Void)? = nil

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = 1
        config.filter = .images
        config.preferredAssetRepresentationMode = .current

        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoAttachmentPicker

        init(_ parent: PhotoAttachmentPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.isPresented = false

            guard let provider = results.first?.itemProvider,
                  provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { return }

            let parent = self.parent
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                let failure = data == nil
                    ? (error?.localizedDescription ?? String(localized: L10n.Error.imageDecodeFailed))
                    : nil
                Task { @MainActor in
                    if let data {
                        parent.onPick(data)
                    } else if let failure {
                        parent.onError?(failure)
                    }
                }
            }
        }
    }
}
