//
//  FileImagePicker.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import SwiftUI
import UniformTypeIdentifiers

struct FileImagePicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (PickedImage) -> Void

    var onError: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.image, .zip],
            asCopy: true
        )
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) { }
}

// MARK: - Coordinator

extension FileImagePicker {
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: FileImagePicker

        init(_ parent: FileImagePicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            parent.isPresented = false

            guard let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let loaded: PickedImage?
            let failure: String?
            do {
                let data = try Data(contentsOf: url)
                if let picked = PickedImage(data: data) {
                    loaded = picked
                    failure = nil
                } else {
                    loaded = nil
                    failure = String(localized: L10n.Error.imageDecodeFailed)
                }
            } catch {
                loaded = nil
                failure = String(localized: L10n.Error.fileLoadingError(error.localizedDescription))
            }

            Task { @MainActor [parent] in
                if let loaded { parent.onPick(loaded) }
                else if let failure { parent.onError?(failure) }
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.isPresented = false
        }
    }
}
