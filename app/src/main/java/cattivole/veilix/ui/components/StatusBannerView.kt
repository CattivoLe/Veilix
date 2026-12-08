package cattivole.veilix.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import cattivole.veilix.ui.StatusBanner
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * Single-row banner that surfaces info/success/error feedback: the state
 * colour at 15 % behind `textPrimary` text, the icon in the state colour,
 * so errors don't read like polite hints.
 */
@Composable
fun StatusBannerView(banner: StatusBanner, modifier: Modifier = Modifier) {
    val colors = VeilixTheme.colors
    val tint: Color = when (banner.kind) {
        StatusBanner.Kind.Info -> colors.accent
        StatusBanner.Kind.Success -> colors.success
        StatusBanner.Kind.Error -> colors.danger
    }
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(VeilixShapes.field)
            .background(colors.tint(tint))
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }
            .padding(horizontal = Spacing.cardInner, vertical = Spacing.m),
        horizontalArrangement = Arrangement.spacedBy(Spacing.m),
        verticalAlignment = Alignment.Top
    ) {
        Icon(
            imageVector = when (banner.kind) {
                StatusBanner.Kind.Info    -> Icons.Filled.Info
                StatusBanner.Kind.Success -> Icons.Filled.CheckCircle
                StatusBanner.Kind.Error   -> Icons.Filled.Warning
            },
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(Sizes.icon - Spacing.xs)
        )
        Text(
            text = banner.text,
            color = colors.textPrimary,
            style = MaterialTheme.typography.bodyMedium
        )
    }
}
