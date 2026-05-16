//
//  LoadingOverlay.swift
//  Veilix
//

import SwiftUI

struct LoadingOverlay: View {
    let isVisible: Bool
    let title: LocalizedStringResource

    var body: some View {
        if isVisible {
            ZStack {
                Color.black.opacity(0.25).ignoresSafeArea()
                VStack(spacing: 12) {
                    ProgressView()
                    Text(title).font(.subheadline)
                }
                .padding(20)
                .background(Color(.systemBackground))
                .cornerRadius(Constants.cornerRadius)
                .shadow(radius: Constants.shadowRadius)
            }
        }
    }
}

#Preview {
    LoadingOverlay(isVisible: true, title: .init("Loading"))
}
