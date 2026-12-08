package cattivole.veilix.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.roundToInt

/**
 * The palette against the token table of the design-refresh spec, so the
 * Android values can't drift from iOS. Expected values are written as in
 * the spec: hex and alpha in percent.
 */
class VeilixTokensTest {

    private fun assertColor(name: String, expectedHex: String, alphaPercent: Int, actual: Color) {
        val rgb = expectedHex.removePrefix("#").toInt(16)
        val alpha = (alphaPercent / 100.0 * 255).roundToInt()
        val expected = (alpha shl 24) or rgb
        val argb = argbOf(actual)
        assertEquals(
            "$name: expected $expectedHex at $alphaPercent percent, got #" + "%08X".format(argb),
            expected,
            argb
        )
    }

    /** ARGB from the colour's channels; no Android framework needed. */
    private fun argbOf(c: Color): Int {
        fun ch(v: Float) = (v * 255).roundToInt()
        return (ch(c.alpha) shl 24) or (ch(c.red) shl 16) or (ch(c.green) shl 8) or ch(c.blue)
    }

    @Test
    fun darkPaletteMatchesSpec() {
        val c = DarkVeilixColors
        assertColor("bg", "#0B0920", 100, c.bg)
        assertColor("glowPrimary", "#7C5CFF", 42, c.glowPrimary)
        assertColor("glowSecondary", "#4FD8EB", 16, c.glowSecondary)
        assertColor("surface", "#FFFFFF", 7, c.surface)
        assertColor("surfaceStroke", "#FFFFFF", 11, c.surfaceStroke)
        assertColor("field", "#FFFFFF", 7, c.field)
        assertColor("textPrimary", "#F4F2FF", 100, c.textPrimary)
        assertColor("textSecondary", "#F4F2FF", 60, c.textSecondary)
        assertColor("accent", "#A894FF", 100, c.accent)
        assertColor("accentSecondary", "#5FE0F0", 100, c.accentSecondary)
        assertColor("gradientStart", "#7654FF", 100, c.gradientStart)
        assertColor("gradientEnd", "#147F9C", 100, c.gradientEnd)
        assertColor("onAccent", "#FFFFFF", 100, c.onAccent)
        assertColor("chip", "#9C84FF", 16, c.chip)
        assertColor("track", "#FFFFFF", 12, c.track)
        assertColor("success", "#5FE0B0", 100, c.success)
        assertColor("warning", "#FFB547", 100, c.warning)
        assertColor("danger", "#FF6B7A", 100, c.danger)
        assertColor("bar", "#0B0920", 45, c.bar)
    }

    @Test
    fun lightPaletteMatchesSpec() {
        val c = LightVeilixColors
        assertColor("bg", "#F3F1FA", 100, c.bg)
        assertColor("glowPrimary", "#7C5CFF", 20, c.glowPrimary)
        assertColor("glowSecondary", "#1EB4D2", 12, c.glowSecondary)
        assertColor("surface", "#FFFFFF", 80, c.surface)
        assertColor("surfaceStroke", "#17132B", 7, c.surfaceStroke)
        assertColor("field", "#F1EEFA", 100, c.field)
        assertColor("textPrimary", "#17132B", 100, c.textPrimary)
        assertColor("textSecondary", "#6B6585", 100, c.textSecondary)
        assertColor("accent", "#6A4DF0", 100, c.accent)
        assertColor("accentSecondary", "#0A7280", 100, c.accentSecondary)
        assertColor("gradientStart", "#6A4DF0", 100, c.gradientStart)
        assertColor("gradientEnd", "#138091", 100, c.gradientEnd)
        assertColor("onAccent", "#FFFFFF", 100, c.onAccent)
        assertColor("chip", "#6A4DF0", 10, c.chip)
        assertColor("track", "#17132B", 9, c.track)
        assertColor("success", "#0A7752", 100, c.success)
        assertColor("warning", "#945900", 100, c.warning)
        assertColor("danger", "#C8243B", 100, c.danger)
        assertColor("bar", "#F3F1FA", 70, c.bar)
        // The pixel dust is a dark-theme decoration only.
        assertNull(c.dust)
    }

    // Contrast (AC-1: text at least 4.5:1), WCAG relative luminance.

    private fun luminance(c: Color): Double {
        fun lin(v: Float): Double = if (v <= 0.04045f) v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
        return 0.2126 * lin(c.red) + 0.7152 * lin(c.green) + 0.0722 * lin(c.blue)
    }

    private fun contrast(a: Color, b: Color): Double {
        val la = luminance(a)
        val lb = luminance(b)
        return (maxOf(la, lb) + 0.05) / (minOf(la, lb) + 0.05)
    }

    @Test
    fun whiteTextOnGradientIsReadable() {
        for ((theme, c) in listOf("dark" to DarkVeilixColors, "light" to LightVeilixColors)) {
            for (step in 0..20) {
                // The gradient brush blends in sRGB, so blend channels the same way.
                val t = step / 20f
                val a = c.gradientStart
                val b = c.gradientEnd
                val mid = Color(a.red + (b.red - a.red) * t, a.green + (b.green - a.green) * t, a.blue + (b.blue - a.blue) * t)
                val ratio = contrast(c.onAccent, mid)
                assertTrue("$theme at ${step / 20f}: $ratio", ratio >= 4.5)
            }
        }
    }

    @Test
    fun stateColorsAreReadableOnCards() {
        for ((theme, c) in listOf("dark" to DarkVeilixColors, "light" to LightVeilixColors)) {
            val card = c.surface.compositeOver(c.bg)
            val field = c.field.compositeOver(card)
            val states = listOf("success" to c.success, "warning" to c.warning, "danger" to c.danger, "accentSecondary" to c.accentSecondary)
            for ((name, state) in states) {
                for ((surfaceName, surface) in listOf("bg" to c.bg, "card" to card, "field" to field)) {
                    val ratio = contrast(state.compositeOver(surface), surface)
                    assertTrue("$name on $surfaceName, $theme: $ratio", ratio >= 4.5)
                }
            }
        }
    }

    @Test
    fun spacingAndRadiiMatchSpec() {
        assertEquals(listOf(4f, 8f, 12f, 16f, 20f, 24f), listOf(Spacing.xs, Spacing.s, Spacing.m, Spacing.l, Spacing.xl, Spacing.xxl).map { it.value })
        assertEquals(16f, Spacing.screen.value)
        assertEquals(12f, Spacing.cardGap.value)
        assertEquals(14f, Spacing.cardInner.value)
        assertEquals(24f, Radius.card.value)
        assertEquals(16f, Radius.field.value)
        assertEquals(28f, Radius.sheet.value)
        assertEquals(12f, Radius.thumb.value)
        assertEquals(56f, Sizes.primaryButton.value)
        assertEquals(48f, Sizes.secondaryButton.value)
    }
}
