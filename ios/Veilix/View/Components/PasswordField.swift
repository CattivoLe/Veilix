//
//  PasswordField.swift
//  Veilix
//
//  Secure password field with reveal toggle and copy-to-clipboard button.
//

import SwiftUI

struct PasswordField: View {
    @Binding var password: String
    @FocusState.Binding var focus: FocusField?

    @State private var isVisible = false
    @State private var didCopy = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if isVisible {
                    TextField(L10n.Field.password, text: $password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField(L10n.Field.password, text: $password)
                }
            }
            .focused($focus, equals: .password)
            .textContentType(.password)

            revealButton
            copyButton
        }
        .padding(10)
        .background(Color.gray.opacity(0.15))
        .cornerRadius(8)
    }

    private var revealButton: some View {
        Button {
            isVisible.toggle()
        } label: {
            Image(systemName: isVisible ? Icons.passwordHide : Icons.passwordReveal)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel(Text(isVisible ? L10n.Action.hidePassword : L10n.Action.showPassword))
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = password
            didCopy = true
            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                didCopy = false
            }
        } label: {
            Image(systemName: didCopy ? Icons.copied : Icons.copy)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .foregroundStyle(didCopy ? .green : .secondary)
        .disabled(password.isEmpty)
        .accessibilityLabel(Text(L10n.Action.copyPassword))
    }
}
