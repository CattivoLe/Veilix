//
//  ProtectionScreen.swift
//  Veilix
//
//  "Protection from coercion": the contacts password and the wipe password.
//  Whether a wipe password is set is never shown, so the screen always offers
//  both setting and removing one, and answers the same.
//

import SwiftUI

struct ProtectionScreen: View {
    @ObservedObject var store: ContactStore

    @State private var isWorking = false
    @State private var contactsPassword = NewPassword()
    @State private var wipePassword = NewPassword()

    private struct NewPassword {
        var first = ""
        var second = ""
        /// Shown in the same card: the page is longer than the screen.
        var banner: StatusBanner?
        var isEmpty: Bool { first.isEmpty || second.isEmpty }
        var problem: LocalizedStringResource? {
            if first.count < ContactStore.minPasswordLength { return L10n.Contacts.duressTooShort }
            if first != second { return L10n.Contacts.duressNotMatching }
            return nil
        }
    }

    var body: some View {
        ContactsPage {
            card(L10n.Contacts.duressContactsPassword, [L10n.Contacts.duressContactsText], $contactsPassword) {
                Button(store.hasPassword ? L10n.Contacts.duressChange : L10n.Contacts.duressOn) {
                    apply($contactsPassword) { try await store.setPassword($0) }
                }
                .buttonStyle(PrimaryActionStyle())
                .disabled(contactsPassword.isEmpty || isWorking)
                if store.hasPassword {
                    Button(L10n.Contacts.duressOff) { finish($contactsPassword) { try store.removePassword() } }
                        .buttonStyle(SecondaryActionStyle())
                        .disabled(isWorking)
                }
            }

            if store.hasPassword {
                card(
                    L10n.Contacts.duressWipeSet,
                    [L10n.Contacts.duressWipeText, L10n.Contacts.duressWipeLimits],
                    $wipePassword
                ) {
                    Button(L10n.Contacts.duressWipeSet) {
                        apply($wipePassword) { try await store.setWipePassword($0) }
                    }
                    .buttonStyle(PrimaryActionStyle())
                    .disabled(wipePassword.isEmpty || isWorking)
                    Button(L10n.Contacts.duressWipeRemove) { finish($wipePassword) { store.clearWipePassword() } }
                        .buttonStyle(SecondaryActionStyle())
                        .disabled(isWorking)
                }
            }
        }
        .navigationTitle(Text(L10n.Contacts.duressTitle))
    }

    private func card<Actions: View>(
        _ title: LocalizedStringResource,
        _ texts: [LocalizedStringResource],
        _ password: Binding<NewPassword>,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            CardLabel(text: String(localized: title))
            ForEach(texts.indices, id: \.self) { index in
                Text(texts[index])
                    .font(.subheadline)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SecretField(title: L10n.Field.password, text: password.first)
            SecretField(title: L10n.Field.repeatPassword, text: password.second)
            if let banner = password.wrappedValue.banner { StatusBannerView(banner: banner) }
            actions()
        }
        .dsCard()
    }

    private func apply(_ password: Binding<NewPassword>, _ action: @escaping (String) async throws -> Void) {
        if let problem = password.wrappedValue.problem {
            password.wrappedValue.banner = .error(problem)
            return
        }
        let entered = password.wrappedValue.first
        isWorking = true
        password.wrappedValue.banner = nil
        Task {
            do {
                try await action(entered)
                password.wrappedValue = NewPassword(banner: .success(L10n.Contacts.duressDone))
            } catch ContactStore.PasswordProblem.sameAsOther {
                password.wrappedValue.banner = .error(L10n.Contacts.duressSame)
            } catch {
                password.wrappedValue.banner = .error(L10n.Contacts.contactsFailed)
            }
            isWorking = false
        }
    }

    private func finish(_ password: Binding<NewPassword>, _ action: () throws -> Void) {
        do {
            try action()
            password.wrappedValue = NewPassword(banner: .success(L10n.Contacts.duressDone))
        } catch {
            password.wrappedValue.banner = .error(L10n.Contacts.contactsFailed)
        }
    }
}
