//
//  BrandButtonStyles.swift
//  Veilix
//
//  Button styles of the "Aurora" design:
//    • PrimaryActionStyle   — gradient capsule, the one main action of a screen.
//    • SecondaryActionStyle — tonal capsule for the second action.
//    • TertiaryActionStyle  — accent text, for minor actions inside content.
//

import SwiftUI

struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Typography.button)
            .foregroundStyle(DS.Palette.onAccent)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, DS.Spacing.l)
            .frame(maxWidth: .infinity, minHeight: DS.Size.primaryButton)
            // A shape filled with the gradient, not the gradient itself: wrapping
            // the gradient directly in an animated `.opacity` could leave the
            // button with no fill at all after it was pressed.
            .background(
                Capsule(style: .continuous)
                    .fill(DS.Palette.accentGradient)
                    .opacity(configuration.isPressed ? 0.85 : 1.0)
            )
            .shadow(
                color: DS.Palette.gradientStart.opacity(isEnabled ? (configuration.isPressed ? 0.2 : 0.35) : 0),
                radius: configuration.isPressed ? 4 : 12,
                x: 0,
                y: configuration.isPressed ? 2 : 6
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct SecondaryActionStyle: ButtonStyle {
    /// Same height as the primary button, for a tonal action in the dock.
    var prominent = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Typography.button)
            .foregroundStyle(DS.Palette.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, DS.Spacing.l)
            .frame(
                maxWidth: .infinity,
                minHeight: prominent ? DS.Size.primaryButton : DS.Size.secondaryButton
            )
            .background(
                Capsule(style: .continuous)
                    .fill(DS.Palette.chip)
                    .opacity(configuration.isPressed ? 0.6 : 1.0)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct TertiaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Typography.button)
            .foregroundStyle(DS.Palette.accent)
            .frame(minHeight: DS.Size.secondaryButton)
            .padding(.horizontal, DS.Spacing.m)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.45)
    }
}

/// A capsule chip: attachments in the message card, small filters.
struct ChipStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Typography.chip)
            .foregroundStyle(DS.Palette.accent)
            .lineLimit(1)
            .padding(.horizontal, DS.Spacing.m)
            .frame(minHeight: DS.Size.iconButton + 4)
            .background(
                Capsule(style: .continuous)
                    .fill(DS.Palette.chip)
                    .opacity(configuration.isPressed ? 0.6 : 1.0)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
    }
}
