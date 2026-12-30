//
//  ContactsPasswordPrompt.swift
//  Veilix
//
//  Asks for the contacts password, in the app and in the share extension. The
//  field stays usable while wrong attempts are being slowed down: the wipe
//  password has to work then too.
//

import SwiftUI

struct ContactsPasswordPrompt: View {
    @ObservedObject var store: ContactStore
    /// `erased` tells that the wipe password was used. The person must not be
    /// able to tell, so whatever follows should look the same.
    let onOpened: (_ erased: Bool) -> Void

    @State private var password = ""
    @State private var isChecking = false
    @State private var isWrong = false
    @State private var waitUntil: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            CardLabel(text: String(localized: L10n.Contacts.duressContactsPassword))
            SecretField(title: L10n.Contacts.duressContactsPassword, text: $password)
                .onSubmit(submit)

            if let waitUntil {
                LockoutBanner(until: waitUntil) { self.waitUntil = nil }
            } else if isWrong {
                StatusBannerView(banner: .error(L10n.Contacts.contactsWrongPassword))
            }

            Button(L10n.Contacts.contactsUnlock, action: submit)
                .buttonStyle(PrimaryActionStyle())
                .disabled(password.isEmpty || isChecking)
        }
        .dsCard()
    }

    private func submit() {
        guard !password.isEmpty, !isChecking else { return }
        let entered = password
        isChecking = true
        isWrong = false
        Task {
            let result = await store.submit(password: entered)
            isChecking = false
            password = ""
            switch result {
            case .opened: onOpened(false)
            case .erased: onOpened(true)
            case .wrong: isWrong = true
            case .tooEarly(let until): waitUntil = until
            }
        }
    }
}

/// A hidden password field without the extras of the main one.
struct SecretField: View {
    let title: LocalizedStringResource
    @Binding var text: String

    var body: some View {
        SecureField(String(localized: title), text: $text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            // Not `.password`: nothing here should be offered to a password
            // manager that syncs it elsewhere.
            .textContentType(.oneTimeCode)
            .foregroundStyle(DS.Palette.textPrimary)
            .padding(DS.Spacing.m)
            .dsField()
    }
}
