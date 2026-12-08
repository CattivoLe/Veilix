//
//  AttachmentRow.swift
//  Veilix
//
//  Compact card shown when the user picks a file to embed instead of typing
//  a message. Displays filename + size and offers a "remove" affordance.
//  A compressed photo shows its thumbnail and reopens the compression sheet
//  when tapped; a voice note shows its length and reopens its recording sheet.
//

import SwiftUI

struct AttachmentRow: View {
    let name: String
    let size: Int
    var thumbnail: UIImage? = nil
    /// Length of a voice note, shown before the size.
    var duration: TimeInterval? = nil
    var systemImage: String = "doc.fill"
    var tapHint: LocalizedStringResource = L10n.Photo.editCompression
    var onTap: (() -> Void)? = nil
    let onRemove: () -> Void

    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            if let onTap {
                Button(action: onTap) { details }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text(tapHint))
            } else {
                details
            }

            Spacer(minLength: DS.Spacing.s)

            Button(action: onRemove) {
                Image(systemName: Icons.clear)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .imageScale(.large)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.Action.detachFile))
        }
        .padding(DS.Spacing.m)
        .dsField()
    }

    private var details: some View {
        HStack(spacing: DS.Spacing.m) {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle.dsThumbnail)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DS.Palette.accent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle.dsThumbnail.fill(DS.Palette.chip))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DS.Palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                sizeText
                    .font(.caption2)
                    .foregroundStyle(DS.Palette.textSecondary)
            }

            if onTap != nil {
                Image(systemName: duration == nil ? Icons.editCompression : Icons.play)
                    .font(.callout)
                    .foregroundStyle(DS.Palette.accent)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    private var sizeText: Text {
        let size = Self.formatter.string(fromByteCount: Int64(size))
        guard let duration else { return Text(verbatim: size) }
        return Text(L10n.Voice.durationAndSize(VoiceNoteBudget.formatted(duration.rounded()), size))
    }
}
