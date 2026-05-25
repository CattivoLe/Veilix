//
//  ImagePickerMenu.swift
//  Veilix
//
//  Fixed-size container with brand-styled placeholder. Avoids Button entirely
//  (its press highlight in iOS 26 overdraws clipShape on the corners). The
//  ZStack ensures the rounded background is always full-width, so a portrait
//  image doesn't leave un-clipped gray "wings" on the sides.
//

import SwiftUI

struct ImagePickerMenu: View {
    let displayedImage: UIImage?
    let onPickPhoto: () -> Void
    let onTakePhoto: () -> Void
    let onPickFile: () -> Void

    @State private var showOptions = false

    var body: some View {
        Group {
            if let image = displayedImage {
                // Container adapts to the image's aspect ratio at full
                // screen width. Portrait photos get a tall card, landscape a
                // short one — the image fills the entire view without
                // letterboxing.
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
            } else {
                ZStack {
                    BrandColors.surface
                    Placeholder()
                }
                .frame(height: Constants.imageHeight)
                .frame(maxWidth: .infinity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            BrandColors.violet.opacity(0.45),
                            BrandColors.cyan.opacity(0.25)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
        .onTapGesture { showOptions = true }
        .confirmationDialog("", isPresented: $showOptions, titleVisibility: .hidden) {
            Button(L10n.Picker.fromGallery, action: onPickPhoto)
            Button(L10n.Picker.takePhoto, action: onTakePhoto)
            Button(L10n.Picker.loadFromFiles, action: onPickFile)
        }
    }
}

// MARK: - Placeholder

private struct Placeholder: View {
    var body: some View {
        ZStack {
            VStack(spacing: 14) {
                Image(systemName: "eye")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(BrandColors.accentGradient)
                    .shadow(color: BrandColors.violet.opacity(0.6), radius: 8)

                Text(L10n.Picker.chooseImage)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BrandColors.textSecondary)
            }
        }
    }
}

/// Grid of small squares transitioning violet → cyan, echoing the dissolve
/// effect on the right of the app icon.
private struct DissolveDots: View {
    var body: some View {
        Canvas { context, size in
            let cols = 6, rows = 4
            let cell: CGFloat = 6
            let gap: CGFloat = 4
            for r in 0..<rows {
                for c in 0..<cols {
                    // Drop fewer dots on the inner side, denser toward the
                    // outer edge — mimics the icon's pixel dissolve gradient.
                    let progress = Double(c) / Double(cols - 1)
                    if progress < 0.35 && (r * 7 + c) % 3 == 0 { continue }
                    let x = CGFloat(c) * (cell + gap)
                    let y = CGFloat(r) * (cell + gap)
                    let color = (c >= cols / 2 ? BrandColors.cyan : BrandColors.violet)
                        .opacity(0.45 + progress * 0.5)
                    context.fill(
                        Path(CGRect(x: x, y: y, width: cell, height: cell)),
                        with: .color(color)
                    )
                }
            }
        }
    }
}
