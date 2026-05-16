//
//  ActionButtons.swift
//  Veilix
//

import SwiftUI

struct ActionButtons: View {
    let canEncode: Bool
    let canDecode: Bool
    let decryptDisabled: Bool
    let isLoading: Bool
    let onEncode: () -> Void
    let onDecode: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if canEncode {
                Button(L10n.Action.embedText, action: onEncode)
                    .buttonStyle(PrimaryActionStyle())
                    .disabled(isLoading)
                    .opacity(isLoading ? 0.6 : 1)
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
