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
                .padding(14)
                .padding(.trailing, message.isEmpty ? 14 : 36)
                .background(BrandColors.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(BrandColors.textPrimary)

            if !message.isEmpty {
                Button {
                    message = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(BrandColors.textSecondary)
                        .padding(10)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.Action.clearMessage))
            }
        }
    }
}
