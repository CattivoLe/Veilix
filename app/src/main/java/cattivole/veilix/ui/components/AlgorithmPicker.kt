package cattivole.veilix.ui.components

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * Compact "value ▾" picker for the encryption / compression / image-size
 * rows: the current value in the accent colour, opening a menu of options.
 * Each option is rendered via the supplied [label] lambda — callers turn
 * `EncryptionAlgorithm.AES_GCM` into `"AES-256-GCM"` via `stringResource`.
 * [title] is what TalkBack reads before the value.
 */
@Composable
fun <T : Any> AlgorithmPicker(
    title: String,
    items: List<T>,
    selected: T,
    onSelected: (T) -> Unit,
    label: @Composable (T) -> String,
    modifier: Modifier = Modifier
) {
    var expanded by remember { mutableStateOf(false) }
    val colors = VeilixTheme.colors
    val selectedLabel = label(selected)

    Box(modifier = modifier) {
        Row(
            modifier = Modifier
                .heightIn(min = Sizes.touch)
                .clip(VeilixShapes.capsule)
                .clickable(role = Role.DropdownList) { expanded = true }
                .semantics(mergeDescendants = true) { contentDescription = "$title: $selectedLabel" }
                .padding(start = Spacing.s),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = selectedLabel,
                style = MaterialTheme.typography.labelLarge,
                color = colors.accent,
                maxLines = 1,
                softWrap = false,
                overflow = TextOverflow.Ellipsis
            )
            Icon(
                imageVector = Icons.Filled.ArrowDropDown,
                contentDescription = null,
                tint = colors.accent,
                modifier = Modifier.size(Sizes.icon)
            )
        }

        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            containerColor = colors.raised
        ) {
            items.forEach { item ->
                val isSelected = item == selected
                DropdownMenuItem(
                    text = {
                        Text(
                            text = label(item),
                            style = MaterialTheme.typography.bodyLarge,
                            color = colors.textPrimary
                        )
                    },
                    trailingIcon = if (isSelected) {
                        { Icon(Icons.Filled.Check, contentDescription = null, tint = colors.accent) }
                    } else null,
                    onClick = {
                        onSelected(item)
                        expanded = false
                    }
                )
            }
        }
    }
}
