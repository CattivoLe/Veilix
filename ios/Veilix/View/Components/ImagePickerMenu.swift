//
//  ImagePickerMenu.swift
//  Veilix
//

import SwiftUI

struct ImagePickerMenu: View {
    let displayedImage: UIImage?
    let onPickPhoto: () -> Void
    let onTakePhoto: () -> Void
    let onPickFile: () -> Void

    var body: some View {
        Menu {
            Button(L10n.Picker.fromGallery, action: onPickPhoto)
            Button(L10n.Picker.takePhoto, action: onTakePhoto)
            Button(L10n.Picker.loadFromFiles, action: onPickFile)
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
    }
}
