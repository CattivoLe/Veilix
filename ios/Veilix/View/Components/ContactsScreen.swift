//
//  ContactsScreen.swift
//  Veilix
//
//  The list of contacts and everything about them. Shows nothing until the
//  system, and the contacts password if there is one, let the person in.
//

import SwiftUI

struct ContactsScreen: View {
    private enum Route: Hashable { case pairing, protection }

    @ObservedObject var store: ContactStore
    let onChoose: (Contact) -> Void
    /// The contacts password was accepted, or the wipe password was used and
    /// whatever is open elsewhere must go too.
    let onOpened: (_ erased: Bool) -> Void
    let onClose: () -> Void

    @State private var path: [Route] = []
    @State private var banner: StatusBanner?
    @State private var confirmsErase = false
    @State private var renamed: Contact?
    @State private var newName = ""
    @State private var deleted: Contact?

    var body: some View {
        NavigationStack(path: $path) {
            ContactsPage {
                if let banner { StatusBannerView(banner: banner) }
                content
            }
            .navigationTitle(Text(L10n.Contacts.title))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onClose) { Label(L10n.Share.close, systemImage: Icons.close) }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .pairing: PairingScreen(store: store) { path = [] }
                case .protection: ProtectionScreen(store: store)
                }
            }
        }
        .tint(DS.Palette.accent)
        .task { await store.unlock() }
        // Leaving the app closes the contacts; an exchange must not outlive them.
        .onChangeCompat(of: store.book == nil) { isClosed in
            if isClosed { path = [] }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .locked:
            note(L10n.Contacts.contactsLocked)
            Button(L10n.Contacts.contactsUnlock) { Task { await store.unlock() } }
                .buttonStyle(PrimaryActionStyle())
        case .unavailable:
            note(L10n.Contacts.contactsNeedLock)
            Button(L10n.Contacts.contactsUnlock) { Task { await store.unlock() } }
                .buttonStyle(SecondaryActionStyle())
        case .newerVersion:
            note(L10n.Contacts.contactsNewer)
        case .needsPassword:
            passwordPrompt
        case .open(let book):
            list(book)
        }
    }

    private func note(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .foregroundStyle(DS.Palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .dsCard()
    }

    // MARK: - Contacts password

    @ViewBuilder
    private var passwordPrompt: some View {
        ContactsPasswordPrompt(store: store, onOpened: onOpened)

        Button(L10n.Contacts.contactsErase) { confirmsErase = true }
            .buttonStyle(TertiaryActionStyle())
            .alert(Text(L10n.Contacts.contactsErase), isPresented: $confirmsErase) {
                Button(L10n.Export.cancel, role: .cancel) { }
                Button(L10n.Contacts.contactDelete, role: .destructive) { store.erase() }
            } message: {
                Text(L10n.Contacts.contactsEraseText)
            }
    }

    // MARK: - List

    @ViewBuilder
    private func list(_ book: ContactBook) -> some View {
        if book.contacts.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                Text(L10n.Contacts.contactsEmpty)
                    .font(DS.Typography.cardTitle)
                    .foregroundStyle(DS.Palette.textPrimary)
                step(1, L10n.Contacts.contactsStep1)
                step(2, L10n.Contacts.contactsStep2)
                step(3, L10n.Contacts.contactsStep3)
            }
            .dsCard()
        } else {
            VStack(spacing: DS.Spacing.s) {
                ForEach(book.contacts) { row($0) }
            }
            .dsCard()
        }

        Button(L10n.Contacts.pairStart) {
            banner = nil
            if book.contacts.count < ContactBook.maxContacts {
                path = [.pairing]
            } else {
                banner = .error(L10n.Contacts.contactLimit)
            }
        }
        .buttonStyle(PrimaryActionStyle())

        if book.contacts.isEmpty { InviteButton(title: L10n.Invite.title) }

        Text(L10n.Contacts.contactsRisk)
            .font(.caption)
            .foregroundStyle(DS.Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.Spacing.xs)

        Button(L10n.Contacts.duressTitle) { path = [.protection] }
            .buttonStyle(TertiaryActionStyle())
    }

    private func step(_ number: Int, _ text: LocalizedStringResource) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
            Text(verbatim: "\(number).")
                .foregroundStyle(DS.Palette.accent)
            Text(text)
                .foregroundStyle(DS.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
    }

    private func row(_ contact: Contact) -> some View {
        HStack(spacing: 0) {
            Button { onChoose(contact) } label: {
                HStack(spacing: DS.Spacing.s) {
                    Image(systemName: Icons.contact)
                        .foregroundStyle(DS.Palette.accent)
                    Text(verbatim: contact.name)
                        .foregroundStyle(DS.Palette.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(DS.Spacing.m)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button(L10n.Contacts.contactRename) {
                    newName = contact.name
                    renamed = contact
                }
                Button(L10n.Contacts.contactDelete, role: .destructive) { deleted = contact }
            } label: {
                Image(systemName: Icons.more)
                    .frame(width: DS.Size.secondaryButton, height: DS.Size.secondaryButton)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: contact.name))
        }
        .dsField()
        .alert(Text(L10n.Contacts.contactRename), isPresented: isShown($renamed, contact)) {
            TextField(String(localized: L10n.Contacts.contactName), text: $newName)
            Button(L10n.Export.cancel, role: .cancel) { }
            Button(L10n.Contacts.save) { change { try $0.rename(contact.id, to: newName) } }
        }
        .alert(Text(L10n.Contacts.contactDeleteTitle), isPresented: isShown($deleted, contact)) {
            Button(L10n.Export.cancel, role: .cancel) { }
            Button(L10n.Contacts.contactDelete, role: .destructive) { change { $0.remove(contact.id) } }
        } message: {
            Text(L10n.Contacts.contactDeleteText)
        }
    }

    private func isShown(_ item: Binding<Contact?>, _ contact: Contact) -> Binding<Bool> {
        Binding(get: { item.wrappedValue?.id == contact.id }, set: { if !$0 { item.wrappedValue = nil } })
    }

    private func change(_ change: (inout ContactBook) throws -> Void) {
        do {
            try store.update(change)
            banner = nil
        } catch {
            banner = .error(ContactBook.message(for: error))
        }
    }
}

/// The scrolling page all contact screens share.
struct ContactsPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.cardGap) { content }
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.vertical, DS.Spacing.m)
                .frame(maxWidth: DS.Size.contentMaxWidth + 2 * DS.Spacing.screen)
                .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(AppBackground())
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension ContactBook {
    static func message(for error: Error) -> LocalizedStringResource {
        switch error {
        case Failure.nameTaken: return L10n.Contacts.contactNameTaken
        case Failure.full: return L10n.Contacts.contactLimit
        default: return L10n.Contacts.contactsFailed
        }
    }
}
