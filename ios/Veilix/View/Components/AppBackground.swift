//
//  AppBackground.swift
//  Veilix
//
//  Layered backdrop echoing the app icon: deep indigo diagonal gradient with a
//  soft violet glow in the upper-right (mirrors the eye's iris) and a sparse
//  pixel-dust accent (mirrors the dissolve effect). Intentionally subtle —
//  content must remain the focus.
//

import SwiftUI

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [BrandColors.bgTop, BrandColors.bgBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            BrandColors.glowGradient
                .blendMode(.screen)

            PixelDust()
                .blendMode(.screen)
                .opacity(0.10)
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
                let color = (pickCyan ? BrandColors.cyan : BrandColors.violet)
                    .opacity(alpha)
                let rect = CGRect(x: x, y: y, width: pixelSize, height: pixelSize)
                context.fill(Path(rect), with: .color(color))
            }
        }
    }
}
