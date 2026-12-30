//
//  InviteScreen.swift
//  Veilix
//
//  For the person who doesn't have Veilix yet: a code to scan side by side, or
//  a link to send. Never goes out with a picture, which it would give away.
//

import SwiftUI

enum Invitation {
    /// The page picks the store for the phone that opens it, so links already
    /// sent keep working when the stores change.
    static let link = "https://veilixlab.com/get"
    static let address = "veilixlab.com/get"

    static var message: String { String(localized: L10n.Invite.message(link)) }
}

/// Opens the invitation over whatever is on the screen and leaves that alone.
struct InviteButton: View {
    let title: LocalizedStringResource
    @State private var isShown = false

    var body: some View {
        Button(title) { isShown = true }
            .buttonStyle(TertiaryActionStyle())
            .sheet(isPresented: $isShown) {
                InviteScreen { isShown = false }
                    .presentationDragIndicator(.visible)
                    .dsSheetBackground()
            }
    }
}

struct InviteScreen: View {
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ContactsPage {
                QRCodeView(text: Invitation.link)
                Text(verbatim: Invitation.address)
                    .font(DS.Typography.cardTitle)
                    .foregroundStyle(DS.Palette.textPrimary)
                    .textSelection(.enabled)
                Text(L10n.Invite.scan)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                ShareLink(item: Invitation.message) { Text(L10n.Invite.send) }
                    .buttonStyle(PrimaryActionStyle())

                Text(L10n.Invite.note)
                    .font(.caption)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DS.Spacing.xs)
            }
            .navigationTitle(Text(L10n.Invite.title))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onClose) { Label(L10n.Share.close, systemImage: Icons.close) }
                }
            }
        }
        .tint(DS.Palette.accent)
    }
}
