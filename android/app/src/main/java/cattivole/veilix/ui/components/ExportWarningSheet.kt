package cattivole.veilix.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import cattivole.veilix.R
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * "Send as a file" pre-share reminder. Holds a "don't show again" checkbox
 * persisted via the parent's UserPrefs.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ExportWarningSheet(
    dontShowAgain: Boolean,
    onDontShowAgainChange: (Boolean) -> Unit,
    onCancel: () -> Unit,
    onContinue: () -> Unit
) {
    val sheetState = rememberModalBottomSheetState()
    val colors = VeilixTheme.colors

    ModalBottomSheet(
        onDismissRequest = onCancel,
        sheetState = sheetState,
        containerColor = VeilixTheme.colors.sheet
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = Spacing.xxl, end = Spacing.xxl, top = Spacing.s, bottom = Spacing.xxl),
            verticalArrangement = Arrangement.spacedBy(Spacing.l)
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.m)
            ) {
                Icon(
                    imageVector = Icons.Filled.Warning,
                    contentDescription = null,
                    tint = colors.warning,
                    modifier = Modifier.size(Sizes.icon)
                )
                Text(
                    text = stringResource(R.string.export_warning_title),
                    style = MaterialTheme.typography.titleLarge,
                    color = colors.textPrimary,
                    maxLines = 1
                )
            }

            Text(
                text = stringResource(R.string.export_warning_body),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.textSecondary
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s)
            ) {
                Checkbox(
                    checked = dontShowAgain,
                    onCheckedChange = onDontShowAgainChange,
                    colors = veilixCheckboxColors()
                )
                Text(
                    text = stringResource(R.string.export_dont_show_again),
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.textPrimary
                )
            }

            // `height(IntrinsicSize.Min)` makes the row collapse to its
            // tallest child, then `fillMaxHeight` syncs both buttons to that
            // same height — otherwise the gradient button is taller than the
            // tonal one.
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(IntrinsicSize.Min),
                horizontalArrangement = Arrangement.spacedBy(Spacing.m)
            ) {
                SecondaryActionButton(
                    label = stringResource(R.string.export_cancel),
                    onClick = onCancel,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                )
                PrimaryActionButton(
                    label = stringResource(R.string.export_continue),
                    onClick = onContinue,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                )
            }
        }
    }
}
