//
//  LoadingOverlay.swift
//  Veilix
//

import SwiftUI

struct LoadingOverlay: View {
    let isVisible: Bool
    let title: LocalizedStringResource

    var body: some View {
        if isVisible {
            ZStack {
                Color.black.opacity(0.25).ignoresSafeArea()
                VStack(spacing: DS.Spacing.m) {
                    ProgressView()
                        .tint(DS.Palette.accent)
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DS.Palette.textPrimary)
                }
                .padding(DS.Spacing.xl)
                .background(.regularMaterial, in: RoundedRectangle.dsCard)
                .overlay(RoundedRectangle.dsCard.strokeBorder(DS.Palette.surfaceStroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
            }
        }
    }
}

#Preview {
    LoadingOverlay(isVisible: true, title: .init("Loading"))
}
