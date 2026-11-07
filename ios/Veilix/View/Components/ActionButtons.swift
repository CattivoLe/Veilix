//
//  ActionButtons.swift
//  Veilix
//

import SwiftUI

struct ActionButtons: View {
    let canEncode: Bool
    let canDecode: Bool
    let decryptDisabled: Bool
    /// Shown under Decrypt when the image gives no sign of hidden data, so the
    /// recipient of a password-protected image knows the button is meant for them.
    let decodeHint: LocalizedStringResource?
    let isLoading: Bool
    /// Label for the embed action — changes to "Embed file" when an attachment
    /// is staged instead of plain text.
    let embedLabel: LocalizedStringResource
    let onEncode: () -> Void
    let onDecode: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if canEncode {
                // Intentionally NOT disabled when password is missing — tapping
                // surfaces a clear "Enter a password or turn off encryption"
                // banner, which is much friendlier than a silently dead button.
                Button(embedLabel, action: onEncode)
                    .buttonStyle(PrimaryActionStyle())
                    .disabled(isLoading)
                    .opacity(isLoading ? 0.55 : 1)
            }

            if canDecode {
                Button(L10n.Action.decrypt, action: onDecode)
                    .buttonStyle(SecondaryActionStyle())
                    .disabled(isLoading || decryptDisabled)
                    .opacity((isLoading || decryptDisabled) ? 0.55 : 1)
            }

            if let decodeHint {
                Text(decodeHint)
                    .font(.caption)
                    .foregroundStyle(BrandColors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
