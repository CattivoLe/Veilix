package cattivole.veilix.ui.components

import android.provider.Settings
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CheckboxColors
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.SliderColors
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextFieldColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

// ─── Surfaces ──────────────────────────────────────────────────────────

/** Frosted-glass card: translucent `surface`, hairline `surfaceStroke`. */
@Composable
fun Modifier.veilixCard(): Modifier {
    val colors = VeilixTheme.colors
    return this
        .clip(VeilixShapes.card)
        .background(colors.surface)
        .border(Sizes.hairline, colors.surfaceStroke, VeilixShapes.card)
}

/** Card with the standard inner padding and spacing. */
@Composable
fun VeilixCard(
    modifier: Modifier = Modifier,
    spacing: Dp = Spacing.m,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .veilixCard()
            .padding(Spacing.cardInner),
        verticalArrangement = Arrangement.spacedBy(spacing),
        content = content
    )
}

/** Small caption at the top of a card ("Message", "Password"). */
@Composable
fun CardCaption(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = VeilixTheme.colors.textSecondary,
        maxLines = 1,
        modifier = modifier
    )
}

// ─── Buttons ───────────────────────────────────────────────────────────

/**
 * Main action: gradient capsule with white text. The gradient lives only
 * here and on the fill bar.
 */
@Composable
fun PrimaryActionButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true
) {
    val colors = VeilixTheme.colors
    Box(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = Sizes.primaryButton)
            .clip(VeilixShapes.capsule)
            .background(colors.accentGradient)
            // Not `alpha()`: that adds a layer only below 1, and the chain
            // changing shape on enable left the gradient undrawn.
            .graphicsLayer { alpha = if (enabled) 1f else 0.45f }
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.l, vertical = Spacing.s),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = label,
            color = colors.onAccent,
            style = MaterialTheme.typography.titleMedium,
            textAlign = TextAlign.Center
        )
    }
}

/** Secondary action: tonal capsule. */
@Composable
fun SecondaryActionButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    minHeight: Dp = Sizes.secondaryButton
) {
    val colors = VeilixTheme.colors
    FilledTonalButton(
        onClick = onClick,
        enabled = enabled,
        shape = VeilixShapes.capsule,
        colors = ButtonDefaults.filledTonalButtonColors(
            containerColor = colors.chip,
            contentColor = colors.accent,
            disabledContainerColor = colors.track,
            disabledContentColor = colors.textSecondary
        ),
        contentPadding = PaddingValues(horizontal = Spacing.l, vertical = Spacing.s),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = minHeight)
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.titleMedium,
            textAlign = TextAlign.Center
        )
    }
}

/** Tertiary action: plain text in the accent colour. */
@Composable
fun TertiaryActionButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    color: Color = VeilixTheme.colors.accent
) {
    TextButton(
        onClick = onClick,
        enabled = enabled,
        shape = VeilixShapes.capsule,
        colors = ButtonDefaults.textButtonColors(
            contentColor = color,
            disabledContentColor = VeilixTheme.colors.textSecondary
        ),
        modifier = modifier.heightIn(min = Sizes.touch)
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelLarge,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

// ─── Inputs ────────────────────────────────────────────────────────────

/** Text field: `field` fill, no outline until focused. */
@Composable
fun veilixFieldColors(): TextFieldColors {
    val colors = VeilixTheme.colors
    return OutlinedTextFieldDefaults.colors(
        focusedContainerColor = colors.field,
        unfocusedContainerColor = colors.field,
        disabledContainerColor = colors.field,
        focusedBorderColor = colors.accent,
        unfocusedBorderColor = Color.Transparent,
        cursorColor = colors.accent,
        focusedTextColor = colors.textPrimary,
        unfocusedTextColor = colors.textPrimary,
        focusedPlaceholderColor = colors.textSecondary,
        unfocusedPlaceholderColor = colors.textSecondary,
        focusedTrailingIconColor = colors.textSecondary,
        unfocusedTrailingIconColor = colors.textSecondary
    )
}

@Composable
fun veilixSliderColors(): SliderColors {
    val colors = VeilixTheme.colors
    return SliderDefaults.colors(
        thumbColor = colors.accent,
        activeTrackColor = colors.accent,
        inactiveTrackColor = colors.track,
        activeTickColor = colors.onAccent.copy(alpha = 0f),
        inactiveTickColor = colors.track
    )
}

@Composable
fun veilixCheckboxColors(): CheckboxColors {
    val colors = VeilixTheme.colors
    return CheckboxDefaults.colors(
        checkedColor = colors.accent,
        uncheckedColor = colors.textSecondary,
        checkmarkColor = colors.bg
    )
}

// ─── Motion ────────────────────────────────────────────────────────────

/**
 * False when the system turned animations off (developer options or the
 * accessibility "Remove animations", both set the animator scale to 0).
 */
@Composable
fun animationsEnabled(): Boolean {
    val context = LocalContext.current
    return remember(context) {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) != 0f
    }
}

/** [spec] normally, an instant change with animations off. */
@Composable
fun <T> motion(spec: AnimationSpec<T> = spring()): AnimationSpec<T> =
    if (animationsEnabled()) spec else snap()

/** Expand-and-fade for sections that open, or none with animations off. */
@Composable
fun expandEnter(): EnterTransition =
    if (animationsEnabled()) expandVertically() + fadeIn() else EnterTransition.None

@Composable
fun shrinkExit(): ExitTransition =
    if (animationsEnabled()) shrinkVertically() + fadeOut() else ExitTransition.None
