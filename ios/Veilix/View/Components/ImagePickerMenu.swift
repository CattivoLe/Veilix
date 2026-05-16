//
//  ImagePickerMenu.swift
//  Veilix
//
//  Uses Button + confirmationDialog (native iOS "choose source" pattern)
//  instead of Menu — Menu in iOS 26 wraps its label in a Liquid Glass
//  container that overdraws clipShape, breaking the rounded image corners.
//

import SwiftUI

struct ImagePickerMenu: View {
    let displayedImage: UIImage?
    let onPickPhoto: () -> Void
    let onTakePhoto: () -> Void
    let onPickFile: () -> Void

    @State private var showOptions = false

    var body: some View {
        Button {
            showOptions = true
        } label: {
            if let image = displayedImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(height: Constants.imageHeight)
                    .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
            } else {
                RoundedRectangle(cornerRadius: Constants.cornerRadius)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: Constants.imageHeight)
                    .overlay(Text(L10n.Picker.chooseImage))
            }
        }
        .buttonStyle(.plain)
        .confirmationDialog("", isPresented: $showOptions, titleVisibility: .hidden) {
            Button(L10n.Picker.fromGallery, action: onPickPhoto)
            Button(L10n.Picker.takePhoto, action: onTakePhoto)
            Button(L10n.Picker.loadFromFiles, action: onPickFile)
        }
    }
}
