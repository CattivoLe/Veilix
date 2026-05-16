//
//  SettingsCard.swift
//  Veilix
//
//  Encryption & compression algorithm pickers, password field (when needed),
//  and cross-platform compatibility warnings.
//

import SwiftUI

struct SettingsCard: View {
    @Binding var encryption: EncryptionAlgorithm
    @Binding var compression: CompressionAlgorithm
    @Binding var password: String
    @FocusState.Binding var focus: FocusField?

    /// Probed payload metadata — used to show password field when the user
    /// hasn't yet enabled encryption locally but the image already needs it.
    let probe: SteganographyService.ProbeResult?

    @State private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if isExpanded {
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

                if requiresPassword {
                    PasswordField(password: $password, focus: $focus)
                }

                compatibilityWarnings
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.08))
        .cornerRadius(Constants.cornerRadius)
    }

    private var requiresPassword: Bool {
        encryption.requiresPassword || probe?.requiresPassword == true
    }

    private var header: some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                Text(L10n.Settings.title).font(.headline)
                Spacer(minLength: 8)
                if !isExpanded {
                    Text(collapsedSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var collapsedSummary: String {
        let enc = String(localized: encryption.displayName)
        let comp = String(localized: compression.displayName)
        return "\(enc) · \(comp)"
    }

    @ViewBuilder
    private var compatibilityWarnings: some View {
        let warnings: [LocalizedStringResource] = [
            encryption.crossPlatformNote,
            compression.crossPlatformNote
        ].compactMap { $0 }
        if !warnings.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, note in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: Icons.warning)
                            .imageScale(.small)
                        Text(note)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.caption2)
                    .foregroundStyle(.orange)
                }
            }
        }
    }
}
