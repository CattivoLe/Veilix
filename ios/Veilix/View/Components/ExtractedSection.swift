//
//  ExtractedSection.swift
//  Veilix
//

import SwiftUI

struct ExtractedSection: View {
    let text: String
    let onClear: () -> Void

    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(spacing: DS.Spacing.xs) {
                CardLabel(text: String(localized: L10n.Result.label), systemImage: Icons.hiddenData)

                Spacer()

                copyButton
                clearButton
            }

            Text(text)
                .foregroundStyle(DS.Palette.textPrimary)
                .padding(DS.Spacing.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsField()
                .textSelection(.enabled)
        }
        .dsCard()
    }

    private var copyButton: some View {
        Button {
            SensitivePasteboard.copy(text)
            didCopy = true
            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                didCopy = false
            }
        } label: {
            Image(systemName: didCopy ? Icons.copied : Icons.copy)
                .foregroundStyle(didCopy ? DS.Palette.success : DS.Palette.accent)
                .frame(width: DS.Size.iconButton, height: DS.Size.iconButton)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.Action.copyResult))
    }

    private var clearButton: some View {
        Button(action: onClear) {
            Image(systemName: Icons.clear)
                .foregroundStyle(DS.Palette.textSecondary)
                .frame(width: DS.Size.iconButton, height: DS.Size.iconButton)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.Action.clearResult))
    }
}
