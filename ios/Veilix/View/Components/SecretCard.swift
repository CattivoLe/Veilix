//
//  SecretCard.swift
//  Veilix
//
//  What locks or opens the picture: a password, or a contact's key.
//

import SwiftUI

enum SecretMode: Hashable {
    case password, contact
}

struct SecretCard: View {
    @Binding var mode: SecretMode
    /// Nil until a contact is chosen.
    var contactName: String?
    /// Nil where nothing is being hidden, so there is nobody to choose.
    var onChooseContact: (() -> Void)?

    @Binding var password: String
    @Binding var isPasswordVisible: Bool
    @FocusState.Binding var focus: FocusField?
    var isChoosingPassword = true
    var onGenerate: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Picker(selection: $mode) {
                Text(L10n.Field.password).tag(SecretMode.password)
                Text(L10n.Contacts.contact).tag(SecretMode.contact)
            } label: {
                Text(L10n.Field.password)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch mode {
            case .password:
                PasswordField(
                    password: $password,
                    isVisible: $isPasswordVisible,
                    focus: $focus,
                    showStrengthMeter: isChoosingPassword,
                    onGenerate: isChoosingPassword ? onGenerate : nil
                )
            case .contact:
                if let onChooseContact { contactRow(onChooseContact) }
                Text(L10n.Contacts.contactDecryptHint)
                    .font(.caption)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .dsCard()
    }

    private func contactRow(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.s) {
                Image(systemName: Icons.contact)
                    .foregroundStyle(DS.Palette.accent)
                Text(contactName.map(L10n.Contacts.contactFor) ?? L10n.Contacts.contactChoose)
                    .foregroundStyle(contactName == nil ? DS.Palette.textSecondary : DS.Palette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: Icons.forward)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DS.Palette.textSecondary)
            }
            .padding(DS.Spacing.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dsField()
    }
}
