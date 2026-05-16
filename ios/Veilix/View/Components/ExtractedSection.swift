//
//  ExtractedSection.swift
//  Veilix
//

import SwiftUI

struct ExtractedSection: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.Result.label).font(.headline)
            Text(text)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(Constants.cornerRadius)
                .textSelection(.enabled)
        }
    }
}

#Preview {
    ExtractedSection(text: "Text to extract")
}
