//
//  CapacityIndicator.swift
//  Veilix
//
//  Shows how much of the image's LSB capacity the current (compressed +
//  encrypted) message would consume. Capacity counts BODY bytes — i.e. what
//  goes through the random-position LSB embedder, after compression and
//  encryption overhead.
//

import SwiftUI

struct CapacityIndicator: View {
    /// Estimated compressed + encrypted body size for the current message.
    let usedBytes: Int

    /// Maximum body bytes the selected image can carry (90% of LSB capacity
    /// minus the 43-byte header — matches the encoder's check).
    let capacityBytes: Int

    /// Conservative estimate of how many more text characters fit, based on
    /// the current message's average byte-per-character ratio. `nil` when
    /// there's no message yet (avg unknown).
    let approxCharsRemaining: Int?

    /// Whether the embed is meant to stay undetected. Without a password the
    /// image carries a readable marker, so fill level doesn't matter.
    var warnsAboutDetectability = false


    private var ratio: Double {
        guard capacityBytes > 0 else { return 0 }
        return Double(usedBytes) / Double(capacityBytes)
    }

    /// Below 70% the bar uses the accent gradient, then turns warning and danger.
    private var stateColor: Color? {
        switch ratio {
        case ..<0.7: return nil
        case ..<0.9: return DS.Palette.warning
        default:     return DS.Palette.danger
        }
    }

    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            bar
                .animation(.snappy(duration: 0.25), value: ratio)

            // On narrow screens in long languages the two parts don't fit
            // one line; the remainder then moves below instead of truncating.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.s) {
                    usageText
                    Spacer(minLength: 0)
                    remainderText
                }
                VStack(alignment: .leading, spacing: 2) {
                    usageText
                    remainderText
                }
            }

            if warnsAboutDetectability, ratio > Constants.detectableFillRatio, ratio <= 1 {
                Text(L10n.Capacity.detectable)
                    .font(.caption2)
                    .foregroundStyle(DS.Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var usageText: some View {
        Text(usageLabel)
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(DS.Palette.textSecondary)
            .lineLimit(1)
    }

    @ViewBuilder
    private var remainderText: some View {
        if ratio > 1 {
            Text(L10n.Capacity.exceeded)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(DS.Palette.danger)
                .lineLimit(1)
        } else if let approxCharsRemaining, approxCharsRemaining > 0 {
            Text(L10n.Capacity.remainingChars(approxCharsRemaining))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(DS.Palette.textSecondary)
                .lineLimit(1)
        }
    }

    private var bar: some View {
        GeometryReader { proxy in
            let fill = proxy.size.width * min(max(ratio, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(DS.Palette.track)
                Group {
                    if let stateColor {
                        Capsule().fill(stateColor)
                    } else {
                        Capsule().fill(DS.Palette.accentGradient)
                    }
                }
                .frame(width: fill)
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityValue(Text(ratio, format: .percent.precision(.fractionLength(0))))
    }

    private var usageLabel: String {
        let used = Self.byteFormatter.string(fromByteCount: Int64(usedBytes))
        let total = Self.byteFormatter.string(fromByteCount: Int64(capacityBytes))
        return String(localized: L10n.Capacity.usage(used: used, total: total))
    }
}

#Preview {
    CapacityIndicator(
        usedBytes: 1042,
        capacityBytes: 2048,
        approxCharsRemaining: 256
    )
}
