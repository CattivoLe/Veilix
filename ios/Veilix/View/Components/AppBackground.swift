//
//  AppBackground.swift
//  Veilix
//
//  The "Aurora" backdrop: a flat base color with two soft glows, violet at
//  the top right and cyan at the bottom left. The dark theme keeps a sparse
//  pixel dust that echoes the icon's dissolve; the light theme drops it.
//

import SwiftUI

struct AppBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            DS.Palette.background

            RadialGradient(
                colors: [DS.Palette.glowPrimary, .clear],
                center: UnitPoint(x: 0.85, y: -0.05),
                startRadius: 0,
                endRadius: 420
            )

            RadialGradient(
                colors: [DS.Palette.glowSecondary, .clear],
                center: UnitPoint(x: 0.0, y: 1.0),
                startRadius: 0,
                endRadius: 380
            )

            if colorScheme == .dark {
                PixelDust()
                    .blendMode(.screen)
                    .opacity(0.10)
            }
        }
        .ignoresSafeArea()
    }
}

/// Sparse colored pixel grid in the bottom-left — echoes the icon's dissolving
/// pixels. Drawn deterministically (seeded) so it doesn't twitch on re-layout.
private struct PixelDust: View {
    var body: some View {
        Canvas { context, size in
            var rng = SplitMix64(seed: 0xC0FFEE)
            let pixelSize: CGFloat = 4
            let count = 70
            for _ in 0..<count {
                // Cluster the dust toward bottom-left quadrant so it doesn't
                // sit behind text content.
                let x = CGFloat(Double(rng.next() % 1000) / 1000.0) * size.width * 0.55
                let y = size.height * 0.45
                    + CGFloat(Double(rng.next() % 1000) / 1000.0) * size.height * 0.55
                let pickCyan = (rng.next() & 1) == 0
                let alpha = 0.15 + Double(rng.next() % 1000) / 1000.0 * 0.55
                let color = (pickCyan ? DS.Palette.gradientEnd : DS.Palette.gradientStart)
                    .opacity(alpha)
                let rect = CGRect(x: x, y: y, width: pixelSize, height: pixelSize)
                context.fill(Path(rect), with: .color(color))
            }
        }
    }
}
