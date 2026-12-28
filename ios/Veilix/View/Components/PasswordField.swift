//
//  PasswordField.swift
//  Veilix
//
//  Secure password field with reveal toggle, copy-to-clipboard button and, where
//  a new password is being chosen, a generator.
//

import SwiftUI

struct PasswordField: View {
    @Binding var password: String
    @Binding var isVisible: Bool
    @FocusState.Binding var focus: FocusField?
    /// Hide the strength meter when the user is typing an *existing* password
    /// (decryption flow) — judging a known password's entropy is irrelevant
    /// and confusing.
    var showStrengthMeter: Bool = true
    /// Shows the generator button. Nil where the password already exists.
    var onGenerate: (() -> Void)? = nil

    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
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

                if let onGenerate {
                    generateButton(onGenerate)
                }
                revealButton
                copyButton
            }
            .padding(.horizontal, DS.Spacing.m)
            .padding(.vertical, DS.Spacing.m)
            .foregroundStyle(DS.Palette.textPrimary)
            .dsField()

            if showStrengthMeter && !password.isEmpty {
                PasswordStrengthMeter(password: password)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func generateButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: Icons.generatePassword)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .foregroundStyle(DS.Palette.accent)
        .accessibilityLabel(Text(L10n.Action.generatePassword))
    }

    private var revealButton: some View {
        Button {
            isVisible.toggle()
        } label: {
            Image(systemName: isVisible ? Icons.passwordHide : Icons.passwordReveal)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .foregroundStyle(DS.Palette.textSecondary)
        .accessibilityLabel(Text(isVisible ? L10n.Action.hidePassword : L10n.Action.showPassword))
    }

    private var copyButton: some View {
        Button {
            SensitivePasteboard.copy(password)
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
        .foregroundStyle(didCopy ? DS.Palette.success : DS.Palette.textSecondary)
        .disabled(password.isEmpty)
        .accessibilityLabel(Text(L10n.Action.copyPassword))
    }
}

/// The "Password" card: the field with its strength meter. When decrypting,
/// it has neither the generator nor the meter.
struct PasswordCard: View {
    @Binding var password: String
    @Binding var isVisible: Bool
    @FocusState.Binding var focus: FocusField?
    var isChoosingPassword = true
    var onGenerate: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            CardLabel(text: String(localized: L10n.Field.password))
            PasswordField(
                password: $password,
                isVisible: $isVisible,
                focus: $focus,
                showStrengthMeter: isChoosingPassword,
                onGenerate: isChoosingPassword ? onGenerate : nil
            )
        }
        .dsCard()
    }
}
