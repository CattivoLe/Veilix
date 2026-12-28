package cattivole.veilix.ui.theme

import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.unit.dp

/**
 * Design tokens of the «Aurora» style: the only place colours, spacing,
 * radii and sizes are written down. The values match the iOS `DS` tokens
 * one for one (see the design-refresh spec), and `VeilixTokensTest` checks
 * the palette against the spec's table.
 */
@Immutable
data class VeilixColors(
    /** Screen background, under the glow. */
    val bg: Color,
    /** Radial glow in the top-right corner. */
    val glowPrimary: Color,
    /** Radial glow in the bottom-left corner. */
    val glowSecondary: Color,
    /** Card fill: frosted glass imitated by a translucent fill. */
    val surface: Color,
    /** Hairline around cards. */
    val surfaceStroke: Color,
    /** Text field fill. */
    val field: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    /** Icons, links, chips. */
    val accent: Color,
    val accentSecondary: Color,
    /** Start and end of the gradient on the main action and the fill bar. */
    val gradientStart: Color,
    val gradientEnd: Color,
    /** Text and icons on the gradient. */
    val onAccent: Color,
    /** Chip fill. */
    val chip: Color,
    /** Empty track of bars and sliders. */
    val track: Color,
    val success: Color,
    val warning: Color,
    val danger: Color,
    /** Top app bar and bottom action dock. */
    val bar: Color,
    /** Dims the screen under the loading card. */
    val scrim: Color,
    /** Faint decorative "pixel dust" of the background; null where it is left out. */
    val dust: Color?
) {
    /** Main action and fill bar. */
    val accentGradient: Brush get() = Brush.horizontalGradient(listOf(gradientStart, gradientEnd))

    /** Opaque fill for sheets, dialogs and menus that float over the screen. */
    val sheet: Color get() = bg

    /** A card lifted over [bg], made opaque, for menus. */
    val raised: Color get() = surface.compositeOver(bg)

    /** Banner and badge fill: state colour at 15 %. */
    fun tint(state: Color): Color = state.copy(alpha = 0.15f)
}

private val White = Color(0xFFFFFFFF)
private val Ink = Color(0xFF17132B)

val DarkVeilixColors = VeilixColors(
    bg = Color(0xFF0B0920),
    glowPrimary = Color(0xFF7C5CFF).copy(alpha = 0.42f),
    glowSecondary = Color(0xFF4FD8EB).copy(alpha = 0.16f),
    surface = White.copy(alpha = 0.07f),
    surfaceStroke = White.copy(alpha = 0.11f),
    field = White.copy(alpha = 0.07f),
    textPrimary = Color(0xFFF4F2FF),
    textSecondary = Color(0xFFF4F2FF).copy(alpha = 0.60f),
    accent = Color(0xFFA894FF),
    accentSecondary = Color(0xFF5FE0F0),
    gradientStart = Color(0xFF7654FF),
    gradientEnd = Color(0xFF147F9C),
    onAccent = White,
    chip = Color(0xFF9C84FF).copy(alpha = 0.16f),
    track = White.copy(alpha = 0.12f),
    success = Color(0xFF5FE0B0),
    warning = Color(0xFFFFB547),
    danger = Color(0xFFFF6B7A),
    bar = Color(0xFF0B0920).copy(alpha = 0.45f),
    scrim = Color(0xFF000000).copy(alpha = 0.50f),
    dust = Color(0xFF9C84FF)
)

val LightVeilixColors = VeilixColors(
    bg = Color(0xFFF3F1FA),
    glowPrimary = Color(0xFF7C5CFF).copy(alpha = 0.20f),
    glowSecondary = Color(0xFF1EB4D2).copy(alpha = 0.12f),
    surface = White.copy(alpha = 0.80f),
    surfaceStroke = Ink.copy(alpha = 0.07f),
    field = Color(0xFFF1EEFA),
    textPrimary = Ink,
    textSecondary = Color(0xFF6B6585),
    accent = Color(0xFF6A4DF0),
    accentSecondary = Color(0xFF0A7280),
    gradientStart = Color(0xFF6A4DF0),
    gradientEnd = Color(0xFF138091),
    onAccent = White,
    chip = Color(0xFF6A4DF0).copy(alpha = 0.10f),
    track = Ink.copy(alpha = 0.09f),
    success = Color(0xFF0A7752),
    warning = Color(0xFF945900),
    danger = Color(0xFFC8243B),
    bar = Color(0xFFF3F1FA).copy(alpha = 0.70f),
    scrim = Ink.copy(alpha = 0.35f),
    dust = null
)

/** Full-screen picture viewer: always black, whatever the theme. */
object ViewerColors {
    val backdrop = Color(0xFF000000)
    val control = Color(0xFF000000).copy(alpha = 0.5f)
    val onControl = White
}

/** Spacing scale: 4, 8, 12, 16, 20, 24, plus the named layout gaps. */
object Spacing {
    val xxs = 2.dp
    val xs = 4.dp
    val s = 8.dp
    val m = 12.dp
    val l = 16.dp
    val xl = 20.dp
    val xxl = 24.dp

    /** Screen edges. */
    val screen = 16.dp
    /** Between cards. */
    val cardGap = 12.dp
    /** Inside a card. */
    val cardInner = 14.dp
}

object Radius {
    val card = 24.dp
    val field = 16.dp
    val sheet = 28.dp
    val thumb = 12.dp
}

/** Shapes built from [Radius]; buttons and chips are capsules. */
object VeilixShapes {
    val card = RoundedCornerShape(Radius.card)
    val field = RoundedCornerShape(Radius.field)
    val sheet = RoundedCornerShape(topStart = Radius.sheet, topEnd = Radius.sheet)
    val thumb = RoundedCornerShape(Radius.thumb)
    val capsule = CircleShape
}

object Sizes {
    /** Main action button. */
    val primaryButton = 56.dp
    /** Secondary (tonal, outlined) button. */
    val secondaryButton = 48.dp
    /** Chip height. */
    val chip = 36.dp
    /** Minimum touch target. */
    val touch = 48.dp
    /** Round "Replace" button over the carrier. */
    val overlayButton = 40.dp
    val iconSmall = 18.dp
    val icon = 24.dp
    val iconLarge = 40.dp
    /** Thumbnail in an attachment row. */
    val thumbnail = 44.dp
    /** Photo in a cleaning report. */
    val reportThumbnail = 72.dp
    /** Height of the empty carrier card. */
    val carrierPlaceholder = 200.dp
    /** Tallest preview of an extracted picture. */
    val previewMax = 360.dp
    /** Preview in the photo compression sheet. */
    val sheetPreview = 220.dp
    /** Fill and strength bars. */
    val bar = 6.dp
    val barThick = 10.dp
    val hairline = 1.dp
    val marker = 2.dp
    val dustPixel = 4.dp
}

val LocalVeilixColors = staticCompositionLocalOf { DarkVeilixColors }

/** Token accessor: `VeilixTheme.colors.accent`. */
object VeilixTheme {
    val colors: VeilixColors
        @Composable
        @ReadOnlyComposable
        get() = LocalVeilixColors.current
}
