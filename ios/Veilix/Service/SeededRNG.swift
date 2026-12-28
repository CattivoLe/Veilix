//
//  SeededRNG.swift
//  Veilix
//
//  Detrministic PRNG used for pseudo-random LSB distribution.
//  The state is derived from password+salt, so the same seed
//  produces the same permutation on encode and decode.
//

import Foundation

nonisolated struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0xDEADBEEFCAFEBABE : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func nextInt(below upper: Int) -> Int {
        Int(next() % UInt64(upper))
    }
}

/// Tracks which carrier positions are taken, one bit per position. A
/// `Set<Int>` of the same positions needs over 500 MB for a full 12 MP image.
/// The membership answers are identical, so the embedding order — and with it
/// the image format — stays the same.
nonisolated struct PositionSet {
    private var words: [UInt64]

    init(count: Int) {
        words = [UInt64](repeating: 0, count: count / 64 + 1)
    }

    /// Returns `true` if the position was free and is now taken.
    @inline(__always)
    mutating func insert(_ position: Int) -> Bool {
        let mask = UInt64(1) << UInt64(position & 63)
        guard words[position >> 6] & mask == 0 else { return false }
        words[position >> 6] |= mask
        return true
    }
}
