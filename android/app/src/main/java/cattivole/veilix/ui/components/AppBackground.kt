package cattivole.veilix.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * Veilix backdrop, all from the tokens:
 *  1. flat `bg`;
 *  2. the aurora: a violet radial glow top-right and a cyan one bottom-left;
 *  3. in the dark theme only, a faint "pixel dust" in the bottom-left (the
 *     dissolve of the icon).
 *
 * Mirrors the iOS `AppBackground` SwiftUI view.
 */
@Composable
fun AppBackground(modifier: Modifier = Modifier) {
    val colors = VeilixTheme.colors
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(colors.bg)
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawRect(
                brush = Brush.radialGradient(
                    colorStops = arrayOf(0f to colors.glowPrimary, 1f to Color.Transparent),
                    center = Offset(size.width * 0.95f, size.height * 0.02f),
                    radius = size.maxDimension * 0.55f
                )
            )
            drawRect(
                brush = Brush.radialGradient(
                    colorStops = arrayOf(0f to colors.glowSecondary, 1f to Color.Transparent),
                    center = Offset(size.width * 0.02f, size.height * 0.95f),
                    radius = size.maxDimension * 0.5f
                )
            )
        }

        colors.dust?.let { dust ->
            Canvas(Modifier.fillMaxSize()) {
                val rng = MiniRng(seed = 0xC0FFEEDEAD)
                val pixelSize = Sizes.dustPixel.toPx()
                repeat(50) {
                    val x = rng.nextFloat() * size.width * 0.5f
                    val y = size.height * 0.55f + rng.nextFloat() * size.height * 0.45f
                    val alpha = 0.03f + rng.nextFloat() * 0.06f     // barely there
                    drawRect(
                        color = dust.copy(alpha = alpha),
                        topLeft = Offset(x, y),
                        size = Size(pixelSize, pixelSize)
                    )
                }
            }
        }
    }
}

/** Tiny LCG just for deterministic decorative noise — not crypto. */
private class MiniRng(seed: Long) {
    private var state: Long = seed
    fun nextInt(upper: Int): Int {
        state = state * 6364136223846793005L + 1442695040888963407L
        val u = (state ushr 33).toInt() and Int.MAX_VALUE
        return u % upper
    }
    fun nextFloat(): Float = nextInt(1_000_000) / 1_000_000f
}
