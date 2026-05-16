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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(L10n.Result.label)
                    .font(.headline)
                    .foregroundStyle(BrandColors.textPrimary)

                Spacer()

                copyButton
                clearButton
            }

            Text(text)
                .foregroundStyle(BrandColors.textPrimary)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
                .textSelection(.enabled)
        }
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = text
            didCopy = true
            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                didCopy = false
            }
        } label: {
            Image(systemName: didCopy ? Icons.copied : Icons.copy)
                .foregroundStyle(didCopy ? .green : BrandColors.cyan)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.Action.copyResult))
    }

    private var clearButton: some View {
        Button(action: onClear) {
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(BrandColors.textSecondary)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.Action.clearResult))
    }
}
