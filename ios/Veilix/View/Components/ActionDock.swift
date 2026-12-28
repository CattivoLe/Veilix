//
//  ActionDock.swift
//  Veilix
//
//  The bar pinned to the bottom of the main screen with the main action of the
//  current state: embed, decrypt, or export after an embed. The parent hides
//  it when there's nothing to do.
//

import SwiftUI

struct ActionDock: View {
    enum Mode {
        /// Something to embed, and maybe something to decrypt.
        case compose(embedLabel: LocalizedStringResource, canEncode: Bool, canDecode: Bool, hiddenDataKnown: Bool)
        /// An image was just made: export it.
        case export
    }

    let mode: Mode
    let decryptDisabled: Bool
    let isLoading: Bool
    let onEncode: () -> Void
    let onDecode: () -> Void
    let onExport: () -> Void
    let onShareZip: () -> Void

    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            switch mode {
            case .export:
                Button(L10n.Action.exportImage, action: onExport)
                    .buttonStyle(PrimaryActionStyle())
                Button(L10n.Action.shareZip, action: onShareZip)
                    .buttonStyle(SecondaryActionStyle())

            case let .compose(embedLabel, canEncode, canDecode, hiddenDataKnown):
                if canEncode {
                    // Intentionally NOT disabled when password is missing — tapping
                    // surfaces a clear "Enter a password or turn off encryption"
                    // banner, which is much friendlier than a silently dead button.
                    Button(embedLabel, action: onEncode)
                        .buttonStyle(PrimaryActionStyle())
                }
                if canDecode {
                    let decrypt = Button(L10n.Action.decrypt, action: onDecode)
                        .disabled(decryptDisabled)
                    if hiddenDataKnown && !canEncode {
                        decrypt.buttonStyle(PrimaryActionStyle())
                    } else {
                        decrypt.buttonStyle(SecondaryActionStyle(prominent: !canEncode))
                    }
                }
            }
        }
        .disabled(isLoading)
        .padding(.horizontal, DS.Spacing.screen)
        .padding(.top, DS.Spacing.m)
        .padding(.bottom, DS.Spacing.s)
    }
}

