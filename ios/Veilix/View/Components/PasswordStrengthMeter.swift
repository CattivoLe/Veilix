//
//  PasswordStrengthMeter.swift
//  Veilix
//
//  Lightweight informational meter — does NOT block weak passwords. Shows
//  `PasswordStrength`'s estimate, bucketed into four tiers.
//

import SwiftUI

struct PasswordStrengthMeter: View {
    let password: String

    enum Strength {
        case weak, fair, strong, excellent

        var label: LocalizedStringResource {
            switch self {
            case .weak:      return L10n.PasswordStrength.weak
            case .fair:      return L10n.PasswordStrength.fair
            case .strong:    return L10n.PasswordStrength.strong
            case .excellent: return L10n.PasswordStrength.excellent
            }
        }

        var color: Color {
            switch self {
            case .weak:      return DS.Palette.danger
            case .fair:      return DS.Palette.warning
            case .strong:    return DS.Palette.accentSecondary
            case .excellent: return DS.Palette.success
            }
        }

        /// Number of segments to highlight out of 4.
        var filledSegments: Int {
            switch self {
            case .weak:      return 1
            case .fair:      return 2
            case .strong:    return 3
            case .excellent: return 4
            }
        }
    }

    var body: some View {
        if !password.isEmpty {
            HStack(spacing: 6) {
                segments
                Text(strength.label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(strength.color)
                    .frame(minWidth: 70, alignment: .leading)
                    .animation(.snappy(duration: 0.2), value: strength)
            }
        }
    }

    private var segments: some View {
        HStack(spacing: 3) {
            ForEach(0..<4, id: \.self) { idx in
                Capsule()
                    .fill(idx < strength.filledSegments
                          ? strength.color
                          : DS.Palette.track)
                    .frame(height: 4)
                    .animation(.snappy(duration: 0.2), value: strength)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var strength: Strength {
        switch PasswordStrength.estimatedBits(password) {
        case ..<35:  return .weak
        case ..<60:  return .fair
        case ..<90:  return .strong
        default:     return .excellent
        }
    }
}
