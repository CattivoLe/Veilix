//
//  ImagePickerMenu.swift
//  Veilix
//
//  The carrier: an empty card that asks for an image, or the chosen image at
//  full width with a round "Replace" button and, when the image carries hidden
//  data, a lock tag. Tapping anywhere on it opens the source chooser. Avoids
//  Button for the image itself (its press highlight in iOS 26 overdraws the
//  clip shape on the corners).
//

import SwiftUI

struct ImagePickerMenu: View {
    let displayedImage: UIImage?
    var hasHiddenData = false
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
                    .clipShape(RoundedRectangle.dsCard)
                    .overlay(RoundedRectangle.dsCard.strokeBorder(DS.Palette.surfaceStroke, lineWidth: 1))
                    .overlay(alignment: .topTrailing) { replaceButton }
                    .overlay(alignment: .bottomLeading) {
                        if hasHiddenData {
                            HiddenDataTag().padding(DS.Spacing.m)
                        }
                    }
                    .accessibilityElement(children: .contain)
            } else {
                Placeholder()
                    .frame(height: DS.Size.carrierPlaceholder)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle.dsCard.fill(DS.Palette.surface))
                    .overlay(
                        RoundedRectangle.dsCard
                            .strokeBorder(DS.Palette.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    )
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
            }
        }
        .contentShape(RoundedRectangle.dsCard)
        .onTapGesture { showOptions = true }
        .confirmationDialog("", isPresented: $showOptions, titleVisibility: .hidden) {
            Button(L10n.Picker.fromGallery, action: onPickPhoto)
            Button(L10n.Picker.takePhoto, action: onTakePhoto)
            Button(L10n.Picker.loadFromFiles, action: onPickFile)
        }
    }

    private var replaceButton: some View {
        Button {
            showOptions = true
        } label: {
            Image(systemName: Icons.replaceImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.ultraThinMaterial, in: Circle())
                .environment(\.colorScheme, .dark)
        }
        .buttonStyle(.plain)
        .padding(DS.Spacing.m)
        .accessibilityLabel(Text(L10n.Picker.replaceImage))
    }
}

// MARK: - Placeholder

private struct Placeholder: View {
    var body: some View {
        VStack(spacing: DS.Spacing.m) {
            Image(systemName: Icons.carrierPlaceholder)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(DS.Palette.accent)
                .frame(width: 56, height: 56)
                .background(Circle().fill(DS.Palette.chip))

            Text(L10n.Picker.chooseImage)
                .font(DS.Typography.cardTitle)
                .foregroundStyle(DS.Palette.textPrimary)
        }
    }
}
