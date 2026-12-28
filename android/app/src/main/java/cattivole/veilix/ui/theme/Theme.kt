package cattivole.veilix.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.compositeOver

/**
 * Light or dark by the system setting. The palette is the brand one in
 * both: no dynamic colour, it would replace the brand palette.
 */
@Composable
fun VeilixTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit
) {
    val colors = if (darkTheme) DarkVeilixColors else LightVeilixColors
    CompositionLocalProvider(LocalVeilixColors provides colors) {
        MaterialTheme(
            colorScheme = colors.toColorScheme(darkTheme),
            typography = Typography,
            shapes = VeilixMaterialShapes,
            content = content
        )
    }
}

/** Material colour roles mapped onto the tokens, for the stock components. */
internal fun VeilixColors.toColorScheme(dark: Boolean): ColorScheme {
    val raised = surface.compositeOver(bg)
    val fieldOpaque = field.compositeOver(bg)
    return if (dark) {
        darkColorScheme(
            primary = accent,
            onPrimary = bg,
            primaryContainer = chip.compositeOver(bg),
            onPrimaryContainer = textPrimary,
            secondary = accentSecondary,
            onSecondary = bg,
            secondaryContainer = chip.compositeOver(bg),
            onSecondaryContainer = textPrimary,
            tertiary = accentSecondary,
            onTertiary = bg,
            background = bg,
            onBackground = textPrimary,
            surface = bg,
            onSurface = textPrimary,
            surfaceVariant = fieldOpaque,
            onSurfaceVariant = textSecondary,
            surfaceTint = accent,
            inverseSurface = textPrimary,
            inverseOnSurface = bg,
            inversePrimary = gradientStart,
            error = danger,
            onError = bg,
            outline = textSecondary,
            outlineVariant = surfaceStroke.compositeOver(bg),
            scrim = scrim,
            surfaceBright = raised,
            surfaceDim = bg,
            surfaceContainerLowest = bg,
            surfaceContainerLow = raised,
            surfaceContainer = raised,
            surfaceContainerHigh = raised,
            surfaceContainerHighest = fieldOpaque
        )
    } else {
        lightColorScheme(
            primary = accent,
            onPrimary = onAccent,
            primaryContainer = chip.compositeOver(bg),
            onPrimaryContainer = textPrimary,
            secondary = accentSecondary,
            onSecondary = onAccent,
            secondaryContainer = chip.compositeOver(bg),
            onSecondaryContainer = textPrimary,
            tertiary = accentSecondary,
            onTertiary = onAccent,
            background = bg,
            onBackground = textPrimary,
            surface = bg,
            onSurface = textPrimary,
            surfaceVariant = field,
            onSurfaceVariant = textSecondary,
            surfaceTint = accent,
            inverseSurface = textPrimary,
            inverseOnSurface = bg,
            inversePrimary = gradientEnd,
            error = danger,
            onError = onAccent,
            outline = textSecondary,
            outlineVariant = surfaceStroke.compositeOver(bg),
            scrim = scrim,
            surfaceBright = raised,
            surfaceDim = bg,
            surfaceContainerLowest = raised,
            surfaceContainerLow = raised,
            surfaceContainer = raised,
            surfaceContainerHigh = raised,
            surfaceContainerHighest = field
        )
    }
}

private val VeilixMaterialShapes = Shapes(
    extraSmall = VeilixShapes.thumb,
    small = VeilixShapes.thumb,
    medium = VeilixShapes.field,
    large = VeilixShapes.card,
    extraLarge = RoundedCornerShape(Radius.sheet)
)
