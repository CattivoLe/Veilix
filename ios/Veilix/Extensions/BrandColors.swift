//
//  BrandColors.swift
//  Veilix
//
//  Palette derived from the app icon (deep indigo background with violet→cyan
//  accent gradients and a pixelated dissolve aesthetic).
//

import SwiftUI

nonisolated enum BrandColors {
    // MARK: - Backgrounds

    /// Top-left stop of the main screen background gradient.
    static let bgTop = Color(red: 0.08, green: 0.04, blue: 0.20)         // #14093A
    /// Bottom-right stop of the main screen background gradient.
    static let bgBottom = Color(red: 0.03, green: 0.01, blue: 0.10)      // #08031A

    // MARK: - Surfaces

    /// Tonal surface for cards and image container.
    static let surface = Color(red: 0.12, green: 0.07, blue: 0.24)       // #1F123D
    /// Slightly brighter surface for inset panels (textfields, password row).
    static let surfaceElevated = Color(red: 0.17, green: 0.10, blue: 0.32) // #2C1A52

    // MARK: - Accents

    /// Brand primary — violet (matches the iris in the icon).
    static let violet = Color(red: 0.54, green: 0.28, blue: 0.84)        // #8A47D6
    /// Brand secondary — cyan (matches the pixelated dissolve in the icon).
    static let cyan = Color(red: 0.36, green: 0.82, blue: 0.91)          // #5DD2E8

    /// Standard violet→cyan accent gradient.
    static let accentGradient = LinearGradient(
        colors: [violet, cyan],
        startPoint: .leading,
        endPoint: .trailing
    )

    /// Vertical variant for the screen background's glow.
    static let glowGradient = RadialGradient(
        colors: [violet.opacity(0.28), .clear],
        center: UnitPoint(x: 0.75, y: 0.05),
        startRadius: 20,
        endRadius: 380
    )

    // MARK: - Text

    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.62)
    static let textDim = Color.white.opacity(0.38)
}
