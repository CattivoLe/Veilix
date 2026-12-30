package cattivole.veilix.ui.contacts

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import cattivole.veilix.R
import cattivole.veilix.ui.StatusBanner
import cattivole.veilix.ui.components.LoadingOverlay
import cattivole.veilix.ui.components.SecondaryActionButton
import cattivole.veilix.ui.components.StatusBannerView
import cattivole.veilix.ui.components.TertiaryActionButton
import cattivole.veilix.ui.components.VeilixCard
import cattivole.veilix.ui.contacts.ProtectionModel.Form
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * "Protection from coercion". The wipe password's buttons are always the same
 * two, so the screen doesn't tell whether one is set.
 */
@Composable
fun ProtectionScreen(model: ContactsModel) {
    val protection = model.protection
    val isEnabled = !model.isBusy

    Box(Modifier.fillMaxSize()) {
        ContactsScaffold(title = stringResource(R.string.duress_title), onBack = model::back) {
            model.notice?.let { StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(it))) }
            if (protection.isDone) {
                StatusBannerView(StatusBanner(StatusBanner.Kind.Success, stringResource(R.string.duress_done)))
            }

            VeilixCard {
                Heading(stringResource(R.string.duress_contacts_password))
                Body(stringResource(R.string.duress_contacts_text))
                if (protection.hasContactsPassword) {
                    SecondaryActionButton(
                        label = stringResource(R.string.duress_change),
                        onClick = { protection.openForm(Form.CONTACTS_PASSWORD) },
                        enabled = isEnabled
                    )
                    TertiaryActionButton(
                        label = stringResource(R.string.duress_off),
                        onClick = protection::turnOff,
                        enabled = isEnabled
                    )
                } else {
                    SecondaryActionButton(
                        label = stringResource(R.string.duress_on),
                        onClick = { protection.openForm(Form.CONTACTS_PASSWORD) },
                        enabled = isEnabled
                    )
                }
            }

            if (protection.hasContactsPassword) {
                VeilixCard {
                    Heading(stringResource(R.string.duress_wipe_set))
                    Body(stringResource(R.string.duress_wipe_text))
                    Body(stringResource(R.string.duress_wipe_limits))
                    SecondaryActionButton(
                        label = stringResource(R.string.duress_wipe_set),
                        onClick = { protection.openForm(Form.WIPE_PASSWORD) },
                        enabled = isEnabled
                    )
                    TertiaryActionButton(
                        label = stringResource(R.string.duress_wipe_remove),
                        onClick = protection::removeWipePassword,
                        enabled = isEnabled
                    )
                }
            }
        }
        if (model.isBusy) LoadingOverlay(title = stringResource(R.string.status_processing))
    }

    protection.form?.let { form ->
        NewPasswordDialog(
            title = stringResource(
                if (form == Form.WIPE_PASSWORD) R.string.duress_wipe_set else R.string.duress_contacts_password
            ),
            warning = if (form == Form.WIPE_PASSWORD) stringResource(R.string.duress_wipe_limits) else null,
            problem = protection.formProblem,
            isBusy = model.isBusy,
            onSubmit = protection::submit,
            onDismiss = protection::closeForm
        )
    }
}

@Composable
private fun Heading(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.titleSmall,
        color = VeilixTheme.colors.textPrimary,
        modifier = Modifier.semantics { heading() }
    )
}

@Composable
private fun Body(text: String) {
    Text(text = text, style = MaterialTheme.typography.bodyMedium, color = VeilixTheme.colors.textSecondary)
}
