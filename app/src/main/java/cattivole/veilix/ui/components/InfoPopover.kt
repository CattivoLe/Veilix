package cattivole.veilix.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import cattivole.veilix.R
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * One entry in the popover's option list — algorithm display name +
 * description + optional cross-platform compatibility warning.
 */
data class InfoOption(
    val name: String,
    val description: String,
    val warning: String? = null
)

/**
 * Modal info dialog summarising a settings section. Mirrors the iOS
 * `InfoPopover` — title + summary + list of options with optional warnings.
 */
@Composable
fun InfoPopover(
    title: String,
    summary: String,
    options: List<InfoOption>,
    onDismiss: () -> Unit
) {
    val colors = VeilixTheme.colors
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = colors.sheet,
        title = {
            Text(
                text = title,
                style = MaterialTheme.typography.titleLarge,
                color = colors.textPrimary
            )
        },
        text = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = Sizes.previewMax + Sizes.primaryButton * 2)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(Spacing.m)
            ) {
                Text(
                    text = summary,
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.textSecondary
                )
                HorizontalDivider(thickness = Sizes.hairline, color = colors.surfaceStroke)
                options.forEach { option ->
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
                        Text(
                            text = option.name,
                            style = MaterialTheme.typography.titleSmall,
                                        color = colors.textPrimary
                        )
                        Text(
                            text = option.description,
                            style = MaterialTheme.typography.bodySmall,
                            color = colors.textSecondary
                        )
                        option.warning?.let { warning ->
                            Row(
                                verticalAlignment = Alignment.Top,
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s),
                                modifier = Modifier.padding(top = Spacing.xxs)
                            ) {
                                Icon(
                                    imageVector = Icons.Filled.Warning,
                                    contentDescription = null,
                                    tint = colors.warning,
                                    modifier = Modifier.size(Sizes.iconSmall)
                                )
                                Text(
                                    text = warning,
                                    style = MaterialTheme.typography.labelSmall,
                                    color = colors.textPrimary
                                )
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text(
                    text = stringResource(R.string.info_close),
                    color = colors.accent,
                    style = MaterialTheme.typography.labelLarge
                )
            }
        }
    )
}
