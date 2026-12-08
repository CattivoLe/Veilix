//
//  Constants.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import Foundation

nonisolated enum Constants {
    static let cornerRadius = 16.0
    static let imageHeight = 200.0
    static let shadowRadius = 10.0

    /// Maximum long-edge pixel size of the image before LSB embedding.
    /// LSB-embedded photos compress poorly as PNG (the randomized LSBs raise
    /// entropy and break PNG's run-length / filter heuristics), so a 12 MP
    /// camera shot can become a 30–50 MB file after encoding. Capping at
    /// 2048 keeps exports around 3–5 MB while staying visually indistinct
    /// from the original.
    static let maxEncodingPixelEdge: Int = 2048

    /// Share of the capacity past which a protected embed becomes noticeably
    /// easier to detect statistically. Capacity is 90% of all carrier bits, so
    /// this is roughly 10% of them.
    static let detectableFillRatio = 0.11
}
