//
//  BrandButtonStyles.swift
//  Veilix
//
//  Three button styles aligned with the icon's palette:
//    • PrimaryActionStyle   — violet→cyan gradient fill (Embed text).
//    • SecondaryActionStyle — translucent tonal fill with cyan stroke (Decrypt).
//    • ExportActionStyle    — ghost / outlined with cyan text (Export image).
//

import SwiftUI

struct PrimaryActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            // A shape filled with the gradient, not the gradient itself: wrapping
            // the gradient directly in an animated `.opacity` could leave the
            // button with no fill at all after it was pressed.
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(BrandColors.accentGradient)
                    .opacity(configuration.isPressed ? 0.85 : 1.0)
            )
            .shadow(
                color: BrandColors.violet.opacity(configuration.isPressed ? 0.25 : 0.45),
                radius: configuration.isPressed ? 4 : 12,
                x: 0,
                y: configuration.isPressed ? 2 : 6
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct SecondaryActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(BrandColors.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(BrandColors.surfaceElevated)
                    .opacity(configuration.isPressed ? 0.75 : 1.0)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(BrandColors.cyan.opacity(0.55), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct ExportActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .foregroundStyle(BrandColors.cyan)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(BrandColors.cyan.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(BrandColors.cyan.opacity(0.55), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
