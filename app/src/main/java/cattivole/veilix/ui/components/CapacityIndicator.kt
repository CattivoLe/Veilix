package cattivole.veilix.ui.components

import android.text.format.Formatter
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import cattivole.veilix.R
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixColors
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * Live bar showing how much of the image's LSB capacity the current payload
 * (after compression + AEAD tag overhead) would consume: the accent
 * gradient up to 70 %, `warning` up to 90 %, then `danger`.
 */
@Composable
fun CapacityIndicator(
    usedBytes: Int,
    capacityBytes: Int,
    approxCharsRemaining: Int?,
    modifier: Modifier = Modifier,
    /**
     * Whether the embed is meant to stay undetected. Without a password the
     * image carries a readable marker, so fill level doesn't matter.
     */
    warnsAboutDetectability: Boolean = false
) {
    val context = LocalContext.current
    val colors = VeilixTheme.colors
    val ratio = if (capacityBytes > 0) usedBytes.toFloat() / capacityBytes else 0f

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(Spacing.xs)
    ) {
        FillBar(fraction = ratio, brush = fillBrush(ratio, colors))

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            val used = Formatter.formatShortFileSize(context, usedBytes.toLong())
            val total = Formatter.formatShortFileSize(context, capacityBytes.toLong())
            Text(
                text = stringResource(R.string.capacity_used, used, total),
                style = MaterialTheme.typography.labelSmall,
                color = colors.textSecondary
            )

            when {
                ratio > 1f -> Text(
                    text = stringResource(R.string.capacity_exceeded),
                    style = MaterialTheme.typography.labelSmall,
                    color = colors.danger,
                    fontWeight = FontWeight.SemiBold
                )
                approxCharsRemaining != null && approxCharsRemaining > 0 -> Text(
                    text = stringResource(R.string.capacity_remaining_chars, approxCharsRemaining),
                    style = MaterialTheme.typography.labelSmall,
                    color = colors.textSecondary,
                    overflow = TextOverflow.Ellipsis,
                    maxLines = 1
                )
            }
        }

        // Capacity is 90% of all carrier bits, so this is roughly 10% of
        // them — past it, statistical detection gets noticeably easier.
        if (warnsAboutDetectability && ratio > 0.11f && ratio <= 1f) {
            Text(
                text = stringResource(R.string.capacity_detectable),
                style = MaterialTheme.typography.labelSmall,
                color = colors.warning
            )
        }
    }
}

/** The fill colour ramp shared by every fill bar: gradient, warning, danger. */
fun fillBrush(ratio: Float, colors: VeilixColors): Brush = when {
    ratio > 0.9f -> SolidColor(colors.danger)
    ratio > 0.7f -> SolidColor(colors.warning)
    else -> colors.accentGradient
}

/** Thin capsule bar on the `track` colour. */
@Composable
fun FillBar(fraction: Float, brush: Brush, modifier: Modifier = Modifier, height: Dp = Sizes.bar) {
    val animated by animateFloatAsState(fraction.coerceIn(0f, 1f), animationSpec = motion(), label = "fill")
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(height)
            .clip(VeilixShapes.capsule)
            .background(VeilixTheme.colors.track)
    ) {
        if (animated > 0f) {
            Box(
                Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(animated)
                    .clip(VeilixShapes.capsule)
                    .background(brush)
            )
        }
    }
}
