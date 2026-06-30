//
//  FileImagePicker.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import SwiftUI
import UniformTypeIdentifiers

struct FileImagePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Binding var isPresented: Bool

    var onError: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.image],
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

            let loaded: UIImage?
            let failure: String?
            do {
                let data = try Data(contentsOf: url)
                if let image = UIImage(data: data) {
                    loaded = image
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
                if let loaded { parent.image = loaded }
                else if let failure { parent.onError?(failure) }
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.isPresented = false
        }
    }
}
