//
//  ExtractedFileSection.swift
//  Veilix
//
//  Result UI for files decoded out of an image. Mirrors `ExtractedSection`
//  (text) — same header layout, Save + Clear buttons, but shows a file
//  preview card with name + size instead of selectable text.
//

import SwiftUI

struct ExtractedFileSection: View {
    let name: String
    let size: Int
    let onSave: () -> Void
    let onClear: () -> Void

    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(L10n.Result.label)
                    .font(.headline)
                    .foregroundStyle(BrandColors.textPrimary)

                Spacer()

                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(BrandColors.textSecondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.Action.clearResult))
            }

            HStack(spacing: 12) {
                Image(systemName: "doc.fill")
                    .font(.title)
                    .foregroundStyle(BrandColors.cyan)
                    .frame(width: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BrandColors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(Self.formatter.string(fromByteCount: Int64(size)))
                        .font(.caption)
                        .foregroundStyle(BrandColors.textSecondary)
                }

                Spacer()
            }
            .padding(14)
            .background(BrandColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))

            Button(L10n.Action.saveFile, action: onSave)
                .buttonStyle(ExportActionStyle())
        }
    }
}
