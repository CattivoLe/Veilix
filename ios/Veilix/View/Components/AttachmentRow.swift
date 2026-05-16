//
//  AttachmentRow.swift
//  Veilix
//
//  Compact card shown when the user picks a file to embed instead of typing
//  a message. Displays filename + size and offers a "remove" affordance.
//

import SwiftUI

struct AttachmentRow: View {
    let name: String
    let size: Int
    let onRemove: () -> Void

    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.fill")
                .font(.title3)
                .foregroundStyle(BrandColors.cyan)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BrandColors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(Self.formatter.string(fromByteCount: Int64(size)))
                    .font(.caption2)
                    .foregroundStyle(BrandColors.textSecondary)
            }

            Spacer(minLength: 8)

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(BrandColors.textSecondary)
                    .imageScale(.large)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.Action.detachFile))
        }
        .padding(12)
        .background(BrandColors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
