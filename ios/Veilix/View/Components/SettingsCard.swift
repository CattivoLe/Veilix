//
//  SettingsCard.swift
//  Veilix
//
//  Encryption & compression algorithm pickers, password field (when needed),
//  and cross-platform compatibility warnings. Expansion state is owned by the
//  parent so it can auto-collapse after a successful encode.
//

import SwiftUI

struct SettingsCard: View {
    @Binding var encryption: EncryptionAlgorithm
    @Binding var compression: CompressionAlgorithm
    @Binding var imageSize: ImageSizePolicy
    @Binding var password: String
    @Binding var isPasswordVisible: Bool
    @FocusState.Binding var focus: FocusField?
    @Binding var isExpanded: Bool
    let onGeneratePassword: () -> Void

    /// Probed payload metadata — used to show password field when the user
    /// hasn't yet enabled encryption locally but the image already needs it.
    let probe: SteganographyService.ProbeResult?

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

                AlgorithmRow(
                    title: L10n.Settings.imageSize,
                    summary: L10n.Settings.imageSizeSummary,
                    selection: $imageSize
                )

                if requiresPassword {
                    // When the probe says the image already needs a password,
                    // we're in decrypt mode — the strength of someone else's
                    // password is meaningless to the typist, and there's no
                    // new one to generate.
                    let isChoosingPassword = probe?.requiresPassword != true
                    PasswordField(
                        password: $password,
                        isVisible: $isPasswordVisible,
                        focus: $focus,
                        showStrengthMeter: isChoosingPassword,
                        onGenerate: isChoosingPassword ? onGeneratePassword : nil
                    )
                }

                compatibilityWarnings
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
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
                Text(L10n.Settings.title)
                    .font(.headline)
                    .foregroundStyle(BrandColors.textPrimary)
                Spacer(minLength: 8)
                if !isExpanded {
                    Text(collapsedSummary)
                        .font(.caption)
                        .foregroundStyle(BrandColors.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Image(systemName: Icons.disclosure)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.textSecondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(isExpanded ? L10n.A11y.expanded : L10n.A11y.collapsed))
        .accessibilityHint(Text(isExpanded ? L10n.A11y.collapseSettings : L10n.A11y.expandSettings))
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
