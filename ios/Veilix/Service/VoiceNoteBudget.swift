//
//  VoiceNoteBudget.swift
//  Veilix
//
//  How long a voice note can be in a given carrier. Counted the way the
//  capacity indicator counts: the file envelope, no compression (AAC doesn't
//  shrink) and the AEAD tag with a password. Android uses the same numbers.
//

import Foundation

nonisolated enum VoiceNoteBudget {
    /// Name the note travels under; the recording date or device stays out of it.
    static let fileName = "voice.m4a"

    /// AAC-LC, mono, 22.05 kHz, 32 kbit/s.
    static let sampleRate = 22_050
    static let bitRate = 32_000

    /// Bytes per second of a packed recording: about 3 920 of sound plus the
    /// per-frame sample table, with a little headroom.
    static let bytesPerSecond = 4_100
    /// Container headers of a packed recording, with headroom.
    static let reserve = 4_096
    /// Upper limit on any note, and the limit while no carrier is chosen.
    static let maxDuration = 900
    /// Shorter recordings are taps on the wrong button.
    static let minDuration: TimeInterval = 1

    /// Envelope (kind, name length, name) and, with a password, the AEAD tag.
    static func overhead(requiresPassword: Bool) -> Int {
        1 + 1 + fileName.utf8.count + (requiresPassword ? 16 : 0)
    }

    static func usedBytes(dataCount: Int, requiresPassword: Bool) -> Int {
        dataCount + overhead(requiresPassword: requiresPassword)
    }

    /// Longest note in whole seconds; 0 when nothing fits. `capacityBytes` of
    /// 0 means no carrier is chosen yet.
    static func maxSeconds(capacityBytes: Int, requiresPassword: Bool) -> Int {
        guard capacityBytes > 0 else { return maxDuration }
        let free = capacityBytes - overhead(requiresPassword: requiresPassword) - reserve
        return min(maxDuration, max(0, free / bytesPerSecond))
    }

    /// Length past which a protected note becomes easier to detect; nil
    /// without a password or a carrier.
    static func quietSeconds(capacityBytes: Int, requiresPassword: Bool) -> Int? {
        guard requiresPassword, capacityBytes > 0 else { return nil }
        let quietBytes = Int(Double(capacityBytes) * Constants.detectableFillRatio)
            - overhead(requiresPassword: true) - reserve
        let seconds = max(0, quietBytes / bytesPerSecond)
        return min(seconds, maxSeconds(capacityBytes: capacityBytes, requiresPassword: true))
    }

    /// `M:SS`, e.g. `0:05`, `4:17`, `15:00`.
    static func formatted(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let rest = total % 60
        return "\(total / 60):\(rest < 10 ? "0" : "")\(rest)"
    }
}
