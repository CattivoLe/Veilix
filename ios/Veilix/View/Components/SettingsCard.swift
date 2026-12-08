//
//  SettingsCard.swift
//  Veilix
//
//  The "Settings" row: a one-line summary of the algorithms that expands into
//  the three pickers and the cross-platform compatibility warnings. Collapsed
//  by default; the expansion state is owned by the parent and lives only for
//  the session.
//

import SwiftUI

struct SettingsCard: View {
    @Binding var encryption: EncryptionAlgorithm
    @Binding var compression: CompressionAlgorithm
    @Binding var imageSize: ImageSizePolicy
    @Binding var isExpanded: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            header

            if isExpanded {
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    AlgorithmRow(
                        title: L10n.Settings.encryption,
                        summary: L10n.Popover.encryptionSummary,
                        selection: $encryption
                    )

                    AlgorithmRow(
                        title: L10n.Settings.compression,
                        summary: L10n.Popover.compressionSummary,
                        selection: $compression
                    )

                    AlgorithmRow(
                        title: L10n.Settings.imageSize,
                        label: L10n.Settings.imageSizeShort,
                        summary: L10n.Settings.imageSizeSummary,
                        selection: $imageSize
                    )
                }

                compatibilityWarnings
            }
        }
        .dsCard()
    }

    private var header: some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: DS.Spacing.s) {
                // The summary sits under the title, so long algorithm names
                // in any language fit without truncation.
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.Settings.title)
                        .font(DS.Typography.cardTitle)
                        .foregroundStyle(DS.Palette.textPrimary)
                    if !isExpanded {
                        Text(collapsedSummary)
                            .font(.caption)
                            .foregroundStyle(DS.Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: DS.Spacing.s)
                Image(systemName: Icons.disclosure)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DS.Palette.textSecondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .frame(minHeight: DS.Size.iconButton)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.Settings.title))
        .accessibilityValue(Text(verbatim: "\(collapsedSummary), \(String(localized: isExpanded ? L10n.A11y.expanded : L10n.A11y.collapsed))"))
        .accessibilityHint(Text(isExpanded ? L10n.A11y.collapseSettings : L10n.A11y.expandSettings))
        .accessibilityAddTraits(.isButton)
    }

    private var collapsedSummary: String {
        let enc = String(localized: encryption.displayName)
        let comp = String(localized: compression.displayName)
        let size = imageSize.maxEdge.map(String.init) ?? String(localized: imageSize.displayName)
        return "\(enc) · \(comp) · \(size)"
    }

    @ViewBuilder
    private var compatibilityWarnings: some View {
        let warnings: [LocalizedStringResource] = [
            encryption.crossPlatformNote,
            compression.crossPlatformNote
        ].compactMap { $0 }
        if !warnings.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, note in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: Icons.warning)
                            .imageScale(.small)
                        Text(note)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.caption2)
                    .foregroundStyle(DS.Palette.warning)
                }
            }
        }
    }
}
