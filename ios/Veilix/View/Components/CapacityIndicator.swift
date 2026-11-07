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

    /// Capacity is 90% of all carrier bits, so this is roughly 10% of them —
    /// past it, statistical detection gets noticeably easier.
    private static let detectableRatio = 0.11

    private var ratio: Double {
        guard capacityBytes > 0 else { return 0 }
        return Double(usedBytes) / Double(capacityBytes)
    }

    private var color: Color {
        switch ratio {
        case ..<0.7: return .green
        case ..<0.9: return .orange
        default:     return .red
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
            ProgressView(value: min(max(ratio, 0), 1))
                .tint(color)
                .animation(.snappy(duration: 0.25), value: ratio)

            HStack(spacing: 8) {
                Text(usageLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer()

                if ratio > 1 {
                    Text(L10n.Capacity.exceeded)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.red)
                } else if let approxCharsRemaining, approxCharsRemaining > 0 {
                    Text(L10n.Capacity.remainingChars(approxCharsRemaining))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            if warnsAboutDetectability, ratio > Self.detectableRatio, ratio <= 1 {
                Text(L10n.Capacity.detectable)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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
