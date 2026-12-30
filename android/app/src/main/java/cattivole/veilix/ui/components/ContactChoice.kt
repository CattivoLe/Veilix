package cattivole.veilix.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import cattivole.veilix.R
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/** "Password | Contact": what closes the image. */
@Composable
fun SecretSwitch(usesContact: Boolean, onChange: (Boolean) -> Unit, modifier: Modifier = Modifier) {
    val colors = VeilixTheme.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(VeilixShapes.capsule)
            .background(colors.track)
            .selectableGroup()
    ) {
        for (isContact in listOf(false, true)) {
            val isSelected = usesContact == isContact
            Box(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = Sizes.touch)
                    .padding(Spacing.xs)
                    .clip(VeilixShapes.capsule)
                    .background(if (isSelected) colors.raised else Color.Transparent)
                    .selectable(selected = isSelected, role = Role.RadioButton) { onChange(isContact) },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(if (isContact) R.string.contact else R.string.field_password),
                    style = MaterialTheme.typography.labelLarge,
                    color = if (isSelected) colors.accent else colors.textSecondary,
                    textAlign = TextAlign.Center,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = Spacing.s, vertical = Spacing.s)
                )
            }
        }
    }
}

/** "For: Masha" leading to the contacts, and why reading needs no choice. */
@Composable
fun ContactChoice(name: String?, onChoose: () -> Unit) {
    val colors = VeilixTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(VeilixShapes.field)
            .background(colors.field)
            .clickable(role = Role.Button, onClick = onChoose)
            .heightIn(min = Sizes.primaryButton)
            .padding(horizontal = Spacing.cardInner),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = if (name != null) stringResource(R.string.contact_for, name) else stringResource(R.string.contact_choose),
            style = MaterialTheme.typography.bodyLarge,
            color = if (name != null) colors.textPrimary else colors.textSecondary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = colors.textSecondary)
    }
    Text(
        text = stringResource(R.string.contact_decrypt_hint),
        style = MaterialTheme.typography.bodySmall,
        color = colors.textSecondary,
        modifier = Modifier.padding(horizontal = Spacing.xs)
    )
}
