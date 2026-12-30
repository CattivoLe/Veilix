//
//  ImagePreviewScreen.swift
//  Veilix
//
//  Full-screen view of an image extracted from a carrier.
//

import SwiftUI

struct ImagePreviewScreen: View {
    let image: UIImage
    let onClose: () -> Void

    @Environment(\.isPrivacyCovered) private var isPrivacyCovered

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(Text(L10n.Photo.open))

            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .white.opacity(0.25))
                    .padding()
            }
            .accessibilityLabel(Text(L10n.Share.close))

            if isPrivacyCovered {
                PrivacyCover()
            }
        }
        .preferredColorScheme(.dark)
    }
}
