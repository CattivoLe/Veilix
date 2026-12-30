//
//  PrivacyCover.swift
//  Veilix
//
//  Covers the screen while the app is not active, so the app switcher snapshot
//  never shows a password or a decrypted message.
//

import SwiftUI

private struct PrivacyCoveredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The share extension can't put a window over its host, so what it opens
    /// full screen covers itself when this is set. The app uses
    /// `privacyCovered(staysVisibleWhenInactive:)` instead.
    var isPrivacyCovered: Bool {
        get { self[PrivacyCoveredKey.self] }
        set { self[PrivacyCoveredKey.self] = newValue }
    }
}

struct PrivacyCover: View {
    var body: some View {
        ZStack {
            AppBackground()
            Image(systemName: Icons.privacyCover)
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(DS.Palette.accent)
                .frame(width: 88, height: 88)
                .background(Circle().fill(DS.Palette.chip))
        }
        .accessibilityHidden(true)
    }
}
