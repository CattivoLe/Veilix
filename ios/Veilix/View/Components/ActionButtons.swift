//
//  ActionButtons.swift
//  Veilix
//

import SwiftUI

struct ActionButtons: View {
    let canEncode: Bool
    let canDecode: Bool
    let encryptDisabled: Bool
    let decryptDisabled: Bool
    let isLoading: Bool
    /// Label for the embed action — changes to "Embed file" when an attachment
    /// is staged instead of plain text.
    let embedLabel: LocalizedStringResource
    let onEncode: () -> Void
    let onDecode: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if canEncode {
                Button(embedLabel, action: onEncode)
                    .buttonStyle(PrimaryActionStyle())
                    .disabled(isLoading || encryptDisabled)
                    .opacity((isLoading || encryptDisabled) ? 0.55 : 1)
            }

            if canDecode {
                Button(L10n.Action.decrypt, action: onDecode)
                    .buttonStyle(SecondaryActionStyle())
                    .disabled(isLoading || decryptDisabled)
                    .opacity((isLoading || decryptDisabled) ? 0.55 : 1)
            }
        }
    }
}
