//
//  AttachmentRow.swift
//  Veilix
//
//  Compact card shown when the user picks a file to embed instead of typing
//  a message. Displays filename + size and offers a "remove" affordance.
//  A compressed photo shows its thumbnail and reopens the compression sheet
//  when tapped.
//

import SwiftUI

struct AttachmentRow: View {
    let name: String
    let size: Int
    var thumbnail: UIImage? = nil
    var onTap: (() -> Void)? = nil
    let onRemove: () -> Void

    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        HStack(spacing: 12) {
            if let onTap {
                Button(action: onTap) { details }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text(L10n.Photo.editCompression))
            } else {
                details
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

    private var details: some View {
        HStack(spacing: 12) {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "doc.fill")
                    .font(.title3)
                    .foregroundStyle(BrandColors.cyan)
                    .frame(width: 28)
            }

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

            if onTap != nil {
                Image(systemName: Icons.editCompression)
                    .font(.callout)
                    .foregroundStyle(BrandColors.cyan)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }
}
