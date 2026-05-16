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

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(
        context: Context
    ) -> UIDocumentPickerViewController {

        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.image],
            asCopy: true
        )

        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false

        return picker
    }

    func updateUIViewController(
        _ uiViewController: UIDocumentPickerViewController,
        context: Context
    ) {}

    final class Coordinator:
        NSObject,
        UIDocumentPickerDelegate {

        let parent: FileImagePicker

        init(_ parent: FileImagePicker) {
            self.parent = parent
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {

            guard let url = urls.first else {
                return
            }

            let access = url.startAccessingSecurityScopedResource()

            defer {
                if access {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            do {

                let data = try Data(contentsOf: url)

                guard let image = UIImage(data: data) else {
                    print("UIImage decode failed")
                    return
                }

                DispatchQueue.main.async {
                    self.parent.image = image
                }

            } catch {
                print("File load error:", error.localizedDescription)
            }
        }
    }
}
