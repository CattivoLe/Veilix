package cattivole.veilix.ui.contacts

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import cattivole.veilix.R
import cattivole.veilix.core.contacts.Contact
import cattivole.veilix.ui.StatusBanner
import cattivole.veilix.ui.components.DockAction
import cattivole.veilix.ui.components.SecondaryActionButton
import cattivole.veilix.ui.components.StatusBannerView
import cattivole.veilix.ui.components.TertiaryActionButton
import cattivole.veilix.ui.components.VeilixCard
import cattivole.veilix.ui.components.veilixCard
import cattivole.veilix.ui.contacts.ContactsModel.Access
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

/** "Contacts": the list, or why it's closed. A tap picks who the image is for. */
@Composable
fun ContactsScreen(model: ContactsModel, onInvite: () -> Unit) {
    var renaming by remember { mutableStateOf<Contact?>(null) }
    var deleting by remember { mutableStateOf<Contact?>(null) }
    val isOpen = model.access == Access.OPEN

    ContactsScaffold(
        title = stringResource(R.string.contacts),
        onBack = model::back,
        dockActions = if (isOpen) {
            listOf(DockAction(stringResource(R.string.pair_start), model::startPairing, !model.isBusy, DockAction.Style.Primary))
        } else emptyList()
    ) {
        model.screenNotice?.let { StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(it))) }

        if (!isOpen) {
            SecondaryActionButton(
                label = stringResource(R.string.contacts_unlock),
                onClick = { model.unlock() },
                enabled = !model.isBusy
            )
            return@ContactsScaffold
        }

        if (model.contacts.isEmpty()) {
            EmptyList()
            TertiaryActionButton(
                label = stringResource(R.string.invite_title),
                onClick = onInvite,
                modifier = Modifier.fillMaxWidth()
            )
        } else {
            Column(Modifier.fillMaxWidth().veilixCard()) {
                model.contacts.forEachIndexed { index, contact ->
                    if (index > 0) {
                        HorizontalDivider(thickness = Sizes.hairline, color = VeilixTheme.colors.surfaceStroke)
                    }
                    ContactRow(
                        contact = contact,
                        isSelected = contact.id == model.selected?.id,
                        onSelect = { model.select(contact) },
                        onRename = { renaming = contact },
                        onDelete = { deleting = contact }
                    )
                }
            }
        }

        ProtectionRow(onClick = model::showProtection)
        ScreenNote(stringResource(R.string.contacts_risk))
    }

    if (!isOpen) return
    renaming?.let { contact ->
        NameDialog(
            initial = contact.name,
            problem = { model.nameProblem(it, exceptId = contact.id) },
            canSave = { model.canUseName(it, exceptId = contact.id) },
            onSave = { model.rename(contact, it); renaming = null },
            onDismiss = { renaming = null }
        )
    }
    deleting?.let { contact ->
        ConfirmDialog(
            title = stringResource(R.string.contact_delete_title),
            // The name in the text: the rows look alike and there's no undo.
            text = "${contact.name}\n\n${stringResource(R.string.contact_delete_text)}",
            action = stringResource(R.string.contact_delete),
            onConfirm = { model.delete(contact); deleting = null },
            onDismiss = { deleting = null }
        )
    }
}

/** What to do, in three steps, while there's nobody in the list. */
@Composable
private fun EmptyList() {
    val colors = VeilixTheme.colors
    VeilixCard {
        Text(
            text = stringResource(R.string.contacts_empty),
            style = MaterialTheme.typography.titleSmall,
            color = colors.textPrimary,
            modifier = Modifier.semantics { heading() }
        )
        val steps = listOf(R.string.contacts_step1, R.string.contacts_step2, R.string.contacts_step3)
        steps.forEachIndexed { index, step ->
            Row(modifier = Modifier.semantics(mergeDescendants = true) {}) {
                Text(
                    text = "${index + 1}.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.accent,
                    modifier = Modifier.padding(end = Spacing.s)
                )
                Text(
                    text = stringResource(step),
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.textSecondary
                )
            }
        }
    }
}

@Composable
private fun ContactRow(
    contact: Contact,
    isSelected: Boolean,
    onSelect: () -> Unit,
    onRename: () -> Unit,
    onDelete: () -> Unit
) {
    val colors = VeilixTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onSelect)
            .semantics { selected = isSelected }
            .heightIn(min = Sizes.primaryButton)
            .padding(start = Spacing.cardInner, end = Spacing.xs),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = contact.name,
            style = MaterialTheme.typography.bodyLarge,
            color = colors.textPrimary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        if (isSelected) {
            Icon(Icons.Filled.Check, contentDescription = null, tint = colors.accent, modifier = Modifier.size(Sizes.icon))
        }
        RowButton(Icons.Filled.Edit, "${stringResource(R.string.contact_rename)}: ${contact.name}", onRename)
        RowButton(Icons.Filled.Delete, "${stringResource(R.string.contact_delete)}: ${contact.name}", onDelete)
    }
}

@Composable
private fun RowButton(icon: androidx.compose.ui.graphics.vector.ImageVector, description: String, onClick: () -> Unit) {
    IconButton(onClick = onClick, modifier = Modifier.semantics { contentDescription = description }) {
        Icon(icon, contentDescription = null, tint = VeilixTheme.colors.textSecondary)
    }
}

/** Looks the same whether or not any of it is turned on. */
@Composable
private fun ProtectionRow(onClick: () -> Unit) {
    val colors = VeilixTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .veilixCard()
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = Sizes.primaryButton)
            .padding(horizontal = Spacing.cardInner),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = stringResource(R.string.duress_title),
            style = MaterialTheme.typography.bodyLarge,
            color = colors.textPrimary,
            modifier = Modifier.weight(1f)
        )
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = colors.textSecondary)
    }
}
