//
//  MultiPhotoPicker.swift
//  Veilix
//
//  Gallery picker for one or several photos. Hands over item providers, so the
//  original files are copied one by one instead of all being held in memory.
//

import PhotosUI
import SwiftUI

struct MultiPhotoPicker: UIViewControllerRepresentable {
    let limit: Int
    let onPick: ([NSItemProvider]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.selectionLimit = limit
        config.filter = .images
        config.selection = .ordered
        // The stored file, not a transcoded copy: its metadata is the point.
        config.preferredAssetRepresentationMode = .current

        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: ([NSItemProvider]) -> Void

        init(onPick: @escaping ([NSItemProvider]) -> Void) {
            self.onPick = onPick
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            onPick(results.map(\.itemProvider))
        }
    }
}
