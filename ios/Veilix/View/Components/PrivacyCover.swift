//
//  PrivacyCover.swift
//  Veilix
//
//  Covers the screen while the app is not active, so the app switcher snapshot
//  never shows a password or a decrypted message.
//

import SwiftUI

struct PrivacyCover: View {
    var body: some View {
        ZStack {
            AppBackground()
            Image(systemName: Icons.privacyCover)
                .font(.system(size: 44))
                .foregroundStyle(BrandColors.accentGradient)
        }
        .accessibilityHidden(true)
    }
}
