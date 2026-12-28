//
//  Surface.swift
//  Veilix
//
//  Surfaces of the "Aurora" design: cards, inset fields and the bars pinned
//  to the top and bottom of a screen. Bars use Liquid Glass on iOS 26 and a
//  translucent material below it.
//

import SwiftUI

extension View {
    /// A content card: translucent surface with a hairline stroke.
    func dsCard(padding: CGFloat = DS.Spacing.cardPadding) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle.dsCard.fill(DS.Palette.surface))
            .overlay(RoundedRectangle.dsCard.strokeBorder(DS.Palette.surfaceStroke, lineWidth: 1))
    }

    /// An inset field inside a card: text input, password, file row.
    func dsField() -> some View {
        self.background(RoundedRectangle.dsField.fill(DS.Palette.field))
    }

    /// The background of a bar pinned to a screen edge.
    @ViewBuilder
    func dsBar(edge: VerticalEdge) -> some View {
        if #available(iOS 26, *) {
            self
                .glassEffect(.regular, in: Rectangle())
        } else {
            self
                .background(DS.Palette.bar)
                .background(.ultraThinMaterial)
                .overlay(alignment: edge == .top ? .bottom : .top) {
                    DS.Palette.surfaceStroke.frame(height: 1)
                }
        }
    }

    /// The background of a sheet: the app backdrop, so sheets match the screen.
    func dsSheetBackground() -> some View {
        self.presentationBackground { AppBackground() }
    }

    /// Pins a header to the top of the screen, over the scrolling content.
    @ViewBuilder
    func dsTopBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26, *) {
            self
                .safeAreaBar(edge: .top, spacing: 0) { bar() }
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self.safeAreaInset(edge: .top, spacing: 0) {
                bar().dsBar(edge: .top)
            }
        }
    }

    /// Pins an action dock to the bottom of the screen, over the scrolling content.
    @ViewBuilder
    func dsBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26, *) {
            self
                .safeAreaBar(edge: .bottom, spacing: 0) { bar() }
                .scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            self.safeAreaInset(edge: .bottom, spacing: 0) {
                bar().dsBar(edge: .bottom)
            }
        }
    }
}

/// A small caps-free section label inside a card ("Message", "Password").
struct CardLabel: View {
    let text: String
    var systemImage: String?

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(DS.Typography.label)
        .foregroundStyle(DS.Palette.textSecondary)
        .accessibilityAddTraits(.isHeader)
    }
}
