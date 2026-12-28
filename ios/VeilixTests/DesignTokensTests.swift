//
//  DesignTokensTests.swift
//  VeilixTests
//
//  The palette must match the table in the design-refresh spec and Android's
//  `VeilixTokens.kt`, so the two apps don't drift apart.
//

import UIKit
import XCTest
@testable import Veilix

final class DesignTokensTests: XCTestCase {

    private let dark = UITraitCollection(userInterfaceStyle: .dark)
    private let light = UITraitCollection(userInterfaceStyle: .light)

    /// "#RRGGBB" or "#RRGGBBAA" (alpha rounded to a byte) of a token in one appearance.
    private func hex(_ token: ColorToken, _ traits: UITraitCollection) -> String {
        let color = token.uiColor.resolvedColor(with: traits)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        XCTAssertTrue(color.getRed(&r, green: &g, blue: &b, alpha: &a))
        let bytes = [r, g, b].map { Int(($0 * 255).rounded()) }
        let alpha = Int((a * 255).rounded())
        let rgb = String(format: "#%02X%02X%02X", bytes[0], bytes[1], bytes[2])
        return alpha == 255 ? rgb : rgb + String(format: "%02X", alpha)
    }

    /// Hex with opacity given in percent, as written in the spec.
    private func spec(_ rgb: String, _ percent: Double = 100) -> String {
        let alpha = Int((percent / 100 * 255).rounded())
        return alpha == 255 ? rgb : rgb + String(format: "%02X", alpha)
    }

    func testPaletteMatchesSpec() {
        typealias T = DS.Tokens
        let table: [(String, ColorToken, String, String)] = [
            ("background",      T.background,      spec("#0B0920"),      spec("#F3F1FA")),
            ("surface",         T.surface,         spec("#FFFFFF", 7),   spec("#FFFFFF", 80)),
            ("surfaceStroke",   T.surfaceStroke,   spec("#FFFFFF", 11),  spec("#17132B", 7)),
            ("field",           T.field,           spec("#FFFFFF", 7),   spec("#F1EEFA")),
            ("textPrimary",     T.textPrimary,     spec("#F4F2FF"),      spec("#17132B")),
            ("textSecondary",   T.textSecondary,   spec("#F4F2FF", 60),  spec("#6B6585")),
            ("accent",          T.accent,          spec("#A894FF"),      spec("#6A4DF0")),
            ("accentSecondary", T.accentSecondary, spec("#5FE0F0"),      spec("#0A7280")),
            ("gradientStart",   T.gradientStart,   spec("#7654FF"),      spec("#6A4DF0")),
            ("gradientEnd",     T.gradientEnd,     spec("#147F9C"),      spec("#138091")),
            ("onAccent",        T.onAccent,        spec("#FFFFFF"),      spec("#FFFFFF")),
            ("chip",            T.chip,            spec("#9C84FF", 16),  spec("#6A4DF0", 10)),
            ("track",           T.track,           spec("#FFFFFF", 12),  spec("#17132B", 9)),
            ("success",         T.success,         spec("#5FE0B0"),      spec("#0A7752")),
            ("warning",         T.warning,         spec("#FFB547"),      spec("#945900")),
            ("danger",          T.danger,          spec("#FF6B7A"),      spec("#C8243B")),
            ("bar",             T.bar,             spec("#0B0920", 45),  spec("#F3F1FA", 70)),
            ("glowPrimary",     T.glowPrimary,     spec("#7C5CFF", 42),  spec("#7C5CFF", 20)),
            ("glowSecondary",   T.glowSecondary,   spec("#4FD8EB", 16),  spec("#1EB4D2", 12)),
        ]
        for (name, token, expectedDark, expectedLight) in table {
            XCTAssertEqual(hex(token, dark), expectedDark, "\(name), dark")
            XCTAssertEqual(hex(token, light), expectedLight, "\(name), light")
        }
    }

    // MARK: - Contrast (AC-1: text at least 4.5:1)

    private typealias RGB = (r: Double, g: Double, b: Double)

    private func rgb(_ token: ColorToken, _ traits: UITraitCollection) -> (RGB, Double) {
        let color = token.uiColor.resolvedColor(with: traits)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return ((Double(r), Double(g), Double(b)), Double(a))
    }

    private func over(_ top: (RGB, Double), _ base: RGB) -> RGB {
        let (c, a) = top
        return (c.r * a + base.r * (1 - a), c.g * a + base.g * (1 - a), c.b * a + base.b * (1 - a))
    }

    private func luminance(_ c: RGB) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    private func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    func testWhiteTextOnGradientIsReadable() {
        for traits in [dark, light] {
            let (start, _) = rgb(DS.Tokens.gradientStart, traits)
            let (end, _) = rgb(DS.Tokens.gradientEnd, traits)
            let (text, _) = rgb(DS.Tokens.onAccent, traits)
            for step in 0...20 {
                let t = Double(step) / 20
                let mid: RGB = (start.r + (end.r - start.r) * t,
                                start.g + (end.g - start.g) * t,
                                start.b + (end.b - start.b) * t)
                XCTAssertGreaterThanOrEqual(contrast(text, mid), 4.5, "\(traits.userInterfaceStyle) at \(t)")
            }
        }
    }

    func testStateColorsAreReadableOnCards() {
        typealias T = DS.Tokens
        for traits in [dark, light] {
            let (background, _) = rgb(T.background, traits)
            let card = over(rgb(T.surface, traits), background)
            let field = over(rgb(T.field, traits), card)
            for (name, token) in [("success", T.success), ("warning", T.warning),
                                  ("danger", T.danger), ("accentSecondary", T.accentSecondary)] {
                for (surfaceName, surface) in [("background", background), ("card", card), ("field", field)] {
                    let text = over(rgb(token, traits), surface)
                    XCTAssertGreaterThanOrEqual(contrast(text, surface), 4.5,
                                                "\(name) on \(surfaceName), \(traits.userInterfaceStyle)")
                }
            }
        }
    }

    func testLayoutTokens() {
        XCTAssertEqual(DS.Spacing.screen, 16)
        XCTAssertEqual(DS.Spacing.cardGap, 12)
        XCTAssertEqual(DS.Spacing.cardPadding, 14)
        XCTAssertEqual(DS.Radius.card, 24)
        XCTAssertEqual(DS.Radius.field, 16)
        XCTAssertEqual(DS.Radius.sheet, 28)
        XCTAssertEqual(DS.Radius.thumbnail, 12)
        XCTAssertEqual(DS.Size.primaryButton, 52)
        XCTAssertEqual(DS.Size.secondaryButton, 44)
    }
}
