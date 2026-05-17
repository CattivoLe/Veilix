//
//  PasswordStrengthMeter.swift
//  Veilix
//
//  Lightweight informational meter — does NOT block weak passwords. Estimates
//  Shannon entropy from length × log2(charset size), bucketed into four tiers.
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
            case .weak:      return .red
            case .fair:      return .orange
            case .strong:    return BrandColors.cyan
            case .excellent: return .green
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
                          : Color.white.opacity(0.12))
                    .frame(height: 4)
                    .animation(.snappy(duration: 0.2), value: strength)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var strength: Strength {
        let bits = entropyBits(of: password)
        switch bits {
        case ..<35:  return .weak
        case ..<60:  return .fair
        case ..<90:  return .strong
        default:     return .excellent
        }
    }

    /// Conservative entropy estimate: charset size × length, in bits.
    /// Doesn't penalize repeats or dictionary matches — that's zxcvbn territory.
    private func entropyBits(of pw: String) -> Double {
        guard !pw.isEmpty else { return 0 }
        var charset = 0
        if pw.contains(where: \.isLowercase) { charset += 26 }
        if pw.contains(where: \.isUppercase) { charset += 26 }
        if pw.contains(where: \.isNumber)    { charset += 10 }
        if pw.contains(where: { !$0.isLetter && !$0.isNumber }) { charset += 32 }
        guard charset > 1 else { return 0 }
        return Double(pw.count) * log2(Double(charset))
    }
}
