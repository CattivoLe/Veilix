//
//  DesignTokens.swift
//  Veilix
//
//  The single source of colors, spacing, radii and type for the "Aurora"
//  design. The values match Android's `VeilixTokens.kt` one for one, so both
//  apps look alike while each keeps its native controls. Every color resolves
//  per appearance, so one name works in light and dark mode.
//

import SwiftUI
import UIKit

/// A color given for both appearances as 0xRRGGBB plus opacity.
nonisolated struct ColorToken: Sendable, Equatable {
    let dark: UInt32
    let darkAlpha: Double
    let light: UInt32
    let lightAlpha: Double

    init(dark: UInt32, _ darkAlpha: Double = 1, light: UInt32, _ lightAlpha: Double = 1) {
        self.dark = dark
        self.darkAlpha = darkAlpha
        self.light = light
        self.lightAlpha = lightAlpha
    }

    var uiColor: UIColor {
        let token = self
        return UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(rgb: token.dark, alpha: token.darkAlpha)
                : UIColor(rgb: token.light, alpha: token.lightAlpha)
        }
    }

    var color: Color { Color(uiColor: uiColor) }
}

nonisolated extension UIColor {
    convenience init(rgb: UInt32, alpha: Double = 1) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: CGFloat(alpha)
        )
    }
}

nonisolated enum DS {
    // MARK: - Color tokens (the table in the design-refresh spec)

    enum Tokens {
        static let background      = ColorToken(dark: 0x0B0920, light: 0xF3F1FA)
        static let surface         = ColorToken(dark: 0xFFFFFF, 0.07, light: 0xFFFFFF, 0.80)
        static let surfaceStroke   = ColorToken(dark: 0xFFFFFF, 0.11, light: 0x17132B, 0.07)
        static let field           = ColorToken(dark: 0xFFFFFF, 0.07, light: 0xF1EEFA)
        static let textPrimary     = ColorToken(dark: 0xF4F2FF, light: 0x17132B)
        static let textSecondary   = ColorToken(dark: 0xF4F2FF, 0.60, light: 0x6B6585)
        static let accent          = ColorToken(dark: 0xA894FF, light: 0x6A4DF0)
        static let accentSecondary = ColorToken(dark: 0x5FE0F0, light: 0x0A7280)
        static let gradientStart   = ColorToken(dark: 0x7654FF, light: 0x6A4DF0)
        static let gradientEnd     = ColorToken(dark: 0x147F9C, light: 0x138091)
        static let onAccent        = ColorToken(dark: 0xFFFFFF, light: 0xFFFFFF)
        static let chip            = ColorToken(dark: 0x9C84FF, 0.16, light: 0x6A4DF0, 0.10)
        static let track           = ColorToken(dark: 0xFFFFFF, 0.12, light: 0x17132B, 0.09)
        static let success         = ColorToken(dark: 0x5FE0B0, light: 0x0A7752)
        static let warning         = ColorToken(dark: 0xFFB547, light: 0x945900)
        static let danger          = ColorToken(dark: 0xFF6B7A, light: 0xC8243B)
        static let bar             = ColorToken(dark: 0x0B0920, 0.45, light: 0xF3F1FA, 0.70)
        static let glowPrimary     = ColorToken(dark: 0x7C5CFF, 0.42, light: 0x7C5CFF, 0.20)
        static let glowSecondary   = ColorToken(dark: 0x4FD8EB, 0.16, light: 0x1EB4D2, 0.12)
    }

    // MARK: - Colors

    enum Palette {
        static let background      = Tokens.background.color
        static let surface         = Tokens.surface.color
        static let surfaceStroke   = Tokens.surfaceStroke.color
        static let field           = Tokens.field.color
        static let textPrimary     = Tokens.textPrimary.color
        static let textSecondary   = Tokens.textSecondary.color
        static let accent          = Tokens.accent.color
        static let accentSecondary = Tokens.accentSecondary.color
        static let onAccent        = Tokens.onAccent.color
        static let chip            = Tokens.chip.color
        static let track           = Tokens.track.color
        static let success         = Tokens.success.color
        static let warning         = Tokens.warning.color
        static let danger          = Tokens.danger.color
        static let bar             = Tokens.bar.color
        static let glowPrimary     = Tokens.glowPrimary.color
        static let glowSecondary   = Tokens.glowSecondary.color
        static let gradientStart   = Tokens.gradientStart.color
        static let gradientEnd     = Tokens.gradientEnd.color

        /// The only gradient in the app: the main action and the fill level.
        static let accentGradient = LinearGradient(
            colors: [gradientStart, gradientEnd],
            startPoint: .leading,
            endPoint: .trailing
        )

        /// Banner and badge background: a state color at low opacity.
        static func tint(_ color: Color) -> Color { color.opacity(0.15) }
    }

    // MARK: - Layout

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24

        /// Side margin of a screen.
        static let screen: CGFloat = 16
        /// Gap between cards.
        static let cardGap: CGFloat = 12
        /// Padding inside a card.
        static let cardPadding: CGFloat = 14
    }

    enum Radius {
        static let card: CGFloat = 24
        static let field: CGFloat = 16
        static let sheet: CGFloat = 28
        static let thumbnail: CGFloat = 12
    }

    enum Size {
        static let primaryButton: CGFloat = 52
        static let secondaryButton: CGFloat = 44
        static let iconButton: CGFloat = 32
        static let carrierPlaceholder: CGFloat = 180
        static let carrierImage: CGFloat = 200
        /// Content stops growing past this width, so on iPad cards and
        /// buttons keep a comfortable reading measure instead of spanning 13 inches.
        static let contentMaxWidth: CGFloat = 640
        /// The same for the main screen in two columns.
        static let twoColumnMaxWidth: CGFloat = 1000

        /// Wide enough for two readable cards side by side, and not taller than
        /// wide: a portrait iPad has room below, so it keeps one column.
        static func fitsTwoColumns(_ size: CGSize) -> Bool {
            size.width >= 840 && size.width > size.height
        }
    }

    // MARK: - Type

    enum Typography {
        static let screenTitle = Font.system(.headline, design: .rounded).weight(.semibold)
        static let sheetTitle = Font.system(.title3, design: .rounded).weight(.semibold)
        static let cardTitle = Font.system(.subheadline, design: .rounded).weight(.semibold)
        static let label = Font.system(.caption, design: .rounded).weight(.semibold)
        static let button = Font.system(.body, design: .rounded).weight(.semibold)
        static let chip = Font.system(.subheadline, design: .rounded).weight(.semibold)
    }
}

// MARK: - Shapes

nonisolated extension RoundedRectangle {
    static var dsCard: RoundedRectangle { RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous) }
    static var dsField: RoundedRectangle { RoundedRectangle(cornerRadius: DS.Radius.field, style: .continuous) }
    static var dsThumbnail: RoundedRectangle { RoundedRectangle(cornerRadius: DS.Radius.thumbnail, style: .continuous) }
}
