package cattivole.veilix.ui.contacts

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import cattivole.veilix.R
import cattivole.veilix.ui.StatusBanner
import cattivole.veilix.ui.components.LockoutBanner
import cattivole.veilix.ui.components.StatusBannerView
import cattivole.veilix.ui.components.TertiaryActionButton
import cattivole.veilix.ui.components.veilixFieldColors
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * Asks for the contacts password, wherever the contacts are being opened
 * from. The field works during the wait after mistakes too, and typing
 * anything then gets the same answer.
 */
@Composable
fun ContactsPasswordDialog(model: ContactsModel) {
    var password by remember { mutableStateOf("") }
    var isErasing by remember { mutableStateOf(false) }
    val submit = {
        model.submitPassword(password)
        password = ""
    }

    if (isErasing) {
        ConfirmDialog(
            title = stringResource(R.string.contacts_erase),
            text = stringResource(R.string.contacts_erase_text),
            action = stringResource(R.string.contact_delete),
            onConfirm = { isErasing = false; model.eraseContacts() },
            onDismiss = { isErasing = false }
        )
        return
    }

    FormDialog(
        title = stringResource(R.string.duress_contacts_password),
        action = stringResource(R.string.export_continue),
        isActionEnabled = password.isNotEmpty() && !model.isBusy,
        onAction = submit,
        onDismiss = model::cancelPassword
    ) {
        PasswordEntry(
            value = password,
            onValueChange = { password = it },
            label = stringResource(R.string.duress_contacts_password),
            onDone = { if (password.isNotEmpty()) submit() }
        )
        if (model.passwordLockedUntilMs > 0) {
            LockoutBanner(untilMs = model.passwordLockedUntilMs, onExpire = model::onPasswordLockoutExpired)
        }
        if (model.isBusy) {
            Text(
                text = stringResource(R.string.status_processing),
                style = MaterialTheme.typography.bodyMedium,
                color = VeilixTheme.colors.textSecondary
            )
        } else {
            model.notice?.let { StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(it))) }
        }
        TertiaryActionButton(
            label = stringResource(R.string.contacts_erase),
            onClick = { isErasing = true },
            enabled = !model.isBusy
        )
    }
}

/** A new password, typed twice. */
@Composable
internal fun NewPasswordDialog(
    title: String,
    warning: String?,
    @StringRes problem: Int?,
    isBusy: Boolean,
    onSubmit: (String, String) -> Unit,
    onDismiss: () -> Unit
) {
    var password by remember { mutableStateOf("") }
    var repeated by remember { mutableStateOf("") }
    val canSubmit = password.isNotEmpty() && repeated.isNotEmpty() && !isBusy

    FormDialog(
        title = title,
        action = stringResource(R.string.save),
        isActionEnabled = canSubmit,
        onAction = { onSubmit(password, repeated) },
        onDismiss = onDismiss
    ) {
        warning?.let {
            Text(text = it, style = MaterialTheme.typography.bodyMedium, color = VeilixTheme.colors.textSecondary)
        }
        PasswordEntry(password, { password = it }, stringResource(R.string.field_password), imeAction = ImeAction.Next)
        PasswordEntry(
            value = repeated,
            onValueChange = { repeated = it },
            label = stringResource(R.string.field_repeat_password),
            onDone = { if (canSubmit) onSubmit(password, repeated) }
        )
        problem?.let { StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(it))) }
    }
}

@Composable
internal fun NameDialog(
    initial: String,
    problem: (String) -> Int?,
    canSave: (String) -> Boolean,
    onSave: (String) -> Unit,
    onDismiss: () -> Unit
) {
    var name by remember { mutableStateOf(initial) }
    FormDialog(
        title = stringResource(R.string.contact_rename),
        action = stringResource(R.string.save),
        isActionEnabled = canSave(name),
        onAction = { onSave(name) },
        onDismiss = onDismiss
    ) {
        NameEntry(name, { name = it }, onDone = { if (canSave(name)) onSave(name) })
        problem(name)?.let { StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(it))) }
    }
}

/** For what can't be undone. */
@Composable
internal fun ConfirmDialog(
    title: String,
    text: String,
    action: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit
) {
    FormDialog(title, action, isActionEnabled = true, onConfirm, onDismiss, isDestructive = true) {
        Text(text = text, style = MaterialTheme.typography.bodyMedium, color = VeilixTheme.colors.textSecondary)
    }
}

@Composable
internal fun NameEntry(value: String, onValueChange: (String) -> Unit, onDone: () -> Unit) {
    val label = stringResource(R.string.contact_name)
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        placeholder = { Text(label) },
        // No suggestions: the keyboard shouldn't learn who the contacts are.
        keyboardOptions = KeyboardOptions(
            capitalization = KeyboardCapitalization.Words,
            autoCorrectEnabled = false,
            imeAction = ImeAction.Done
        ),
        keyboardActions = KeyboardActions(onDone = { onDone() }),
        shape = VeilixShapes.field,
        colors = veilixFieldColors(),
        modifier = Modifier.fillMaxWidth().semantics { contentDescription = label }
    )
}

@Composable
private fun PasswordEntry(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    imeAction: ImeAction = ImeAction.Done,
    onDone: () -> Unit = {}
) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        placeholder = { Text(label) },
        keyboardOptions = KeyboardOptions(
            keyboardType = KeyboardType.Password,
            autoCorrectEnabled = false,
            imeAction = imeAction
        ),
        keyboardActions = KeyboardActions(onDone = { onDone() }),
        visualTransformation = PasswordVisualTransformation(),
        shape = VeilixShapes.field,
        colors = veilixFieldColors(),
        modifier = Modifier.fillMaxWidth().semantics { contentDescription = label }
    )
}

@Composable
private fun FormDialog(
    title: String,
    action: String,
    isActionEnabled: Boolean,
    onAction: () -> Unit,
    onDismiss: () -> Unit,
    isDestructive: Boolean = false,
    content: @Composable () -> Unit
) {
    val colors = VeilixTheme.colors
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = colors.sheet,
        title = { Text(text = title, style = MaterialTheme.typography.titleLarge, color = colors.textPrimary) },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(Spacing.m)
            ) { content() }
        },
        confirmButton = {
            TertiaryActionButton(
                label = action,
                onClick = onAction,
                enabled = isActionEnabled,
                color = if (isDestructive) colors.danger else colors.accent
            )
        },
        dismissButton = {
            TertiaryActionButton(
                label = stringResource(R.string.export_cancel),
                onClick = onDismiss,
                color = colors.textSecondary
            )
        }
    )
}
