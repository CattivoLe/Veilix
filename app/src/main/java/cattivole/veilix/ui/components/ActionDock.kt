package cattivole.veilix.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

/** One button of the dock. */
data class DockAction(
    val label: String,
    val onClick: () -> Unit,
    val enabled: Boolean,
    val style: Style
) {
    enum class Style { Primary, Tonal }
}

/**
 * Bottom panel with the main action of the current state, pinned over the
 * navigation bar and lifted above the keyboard. Draws nothing when there's
 * no action, so the Scaffold leaves no gap.
 */
@Composable
fun ActionDock(actions: List<DockAction>, modifier: Modifier = Modifier) {
    if (actions.isEmpty()) return
    val colors = VeilixTheme.colors
    Column(
        modifier = modifier
            .fillMaxWidth()
            .background(colors.bar)
    ) {
        HorizontalDivider(thickness = Sizes.hairline, color = colors.surfaceStroke)
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.navigationBars.union(WindowInsets.ime))
                .padding(horizontal = Spacing.screen, vertical = Spacing.m),
            verticalArrangement = Arrangement.spacedBy(Spacing.s)
        ) {
            actions.forEach { action ->
                when (action.style) {
                    DockAction.Style.Primary -> PrimaryActionButton(
                        label = action.label,
                        onClick = action.onClick,
                        enabled = action.enabled
                    )
                    DockAction.Style.Tonal -> SecondaryActionButton(
                        label = action.label,
                        onClick = action.onClick,
                        enabled = action.enabled,
                        // Alone in the dock it is the main action, as tall as one.
                        minHeight = if (actions.size == 1) Sizes.primaryButton else Sizes.secondaryButton
                    )
                }
            }
        }
    }
}
