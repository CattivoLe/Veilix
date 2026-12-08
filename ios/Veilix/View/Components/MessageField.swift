//
//  MessageField.swift
//  Veilix
//

import SwiftUI

struct MessageField: View {
    @Binding var message: String
    @FocusState.Binding var focus: FocusField?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            TextField(String(localized: L10n.Field.hiddenText), text: $message, axis: .vertical)
                .focused($focus, equals: .message)
                // Keeps secret text out of the keyboard's learned vocabulary.
                .autocorrectionDisabled()
                .multilineTextAlignment(.leading)
                .lineLimit(2...8)
                .padding(DS.Spacing.cardPadding)
                .padding(.trailing, message.isEmpty ? 0 : 22)
                .foregroundStyle(DS.Palette.textPrimary)
                .dsField()

            if !message.isEmpty {
                Button {
                    message = ""
                } label: {
                    Image(systemName: Icons.clear)
                        .foregroundStyle(DS.Palette.textSecondary)
                        .padding(10)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.Action.clearMessage))
            }
        }
    }
}
