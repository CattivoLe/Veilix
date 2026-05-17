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
    /// Hide the strength meter when the user is typing an *existing* password
    /// (decryption flow) — judging a known password's entropy is irrelevant
    /// and confusing.
    var showStrengthMeter: Bool = true

    @State private var isVisible = false
    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                // Placeholder is wrapped in `String(localized:)` to dodge an
                // iOS 26-only TextField init that takes LocalizedStringResource
                // directly. The verbatim String overload has been around since
                // iOS 13 and yields the same localized text.
                let placeholder = String(localized: L10n.Field.password)
                Group {
                    if isVisible {
                        TextField(placeholder, text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField(placeholder, text: $password)
                    }
                }
                .focused($focus, equals: .password)
                .textContentType(.password)

                revealButton
                copyButton
            }
            .padding(10)
            .background(BrandColors.surfaceElevated)
            .cornerRadius(10)

            if showStrengthMeter && !password.isEmpty {
                PasswordStrengthMeter(password: password)
                    .padding(.horizontal, 4)
            }
        }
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
            // Auto-expire from clipboard after 60s so the password doesn't
            // linger in the system pasteboard across apps.
            UIPasteboard.general.setItems(
                [[UIPasteboard.typeAutomatic: password]],
                options: [.expirationDate: Date().addingTimeInterval(60)]
            )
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
