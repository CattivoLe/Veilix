//
//  CleanPhotoCard.swift
//  Veilix
//
//  Entry to "Clean a photo" on the main screen. A row of its own rather than a
//  main action: it doesn't take part in hiding or reading messages.
//

import SwiftUI

struct CleanPhotoCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: Icons.cleanPhoto)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DS.Palette.accent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle.dsThumbnail.fill(DS.Palette.chip))

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.Clean.title)
                        .font(DS.Typography.cardTitle)
                        .foregroundStyle(DS.Palette.textPrimary)
                    Text(L10n.Clean.cardSubtitle)
                        .font(.caption)
                        .foregroundStyle(DS.Palette.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: DS.Spacing.s)

                Image(systemName: Icons.forward)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DS.Palette.textSecondary)
                    .accessibilityHidden(true)
            }
            .dsCard()
            .contentShape(RoundedRectangle.dsCard)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    CleanPhotoCard { }
        .padding()
        .background(AppBackground())
}
