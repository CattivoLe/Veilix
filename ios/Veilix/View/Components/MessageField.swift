//
//  MessageField.swift
//  Veilix
//

import SwiftUI

struct MessageField: View {
    @Binding var message: String
    @FocusState.Binding var focus: FocusField?

    var body: some View {
        TextField(L10n.Field.hiddenText, text: $message, axis: .vertical)
            .focused($focus, equals: .message)
            .multilineTextAlignment(.leading)
            .padding()
            .background(Color.gray.opacity(0.2))
            .cornerRadius(8)
    }
}
