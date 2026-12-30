package cattivole.veilix.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Casino
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import cattivole.veilix.R
import cattivole.veilix.ui.SensitiveClipboard
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/** Narrower than the default 48 dp, so three buttons leave room for the text. */
private val TrailingButton = 40.dp

@Composable
fun PasswordField(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    /** Hide the strength meter when decrypting (it grades a known password). */
    showStrengthMeter: Boolean = true,
    visible: Boolean = false,
    onVisibleChange: (Boolean) -> Unit = {},
    /** Shows the generator button. Null where the password already exists. */
    onGenerate: (() -> Unit)? = null
) {
    var copied by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val colors = VeilixTheme.colors

    LaunchedEffect(copied) {
        if (copied) { delay(1_200); copied = false }
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(Spacing.s)
    ) {
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            modifier = Modifier.fillMaxWidth(),
            placeholder = { Text(stringResource(R.string.field_password)) },
            shape = VeilixShapes.field,
            // A generated password is long; shown in a smaller size it fits beside
            // the three buttons instead of scrolling out of sight.
            textStyle = if (visible) MaterialTheme.typography.bodyMedium else MaterialTheme.typography.bodyLarge,
            singleLine = true,
            // Marks the field as a password for the keyboard: no suggestions
            // strip showing what's typed, and nothing learned from it.
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
            visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
            trailingIcon = {
                Row {
                    if (onGenerate != null) {
                        IconButton(onClick = onGenerate, modifier = Modifier.size(TrailingButton)) {
                            Icon(
                                imageVector = Icons.Filled.Casino,
                                contentDescription = stringResource(R.string.action_generate_password),
                                tint = colors.accent
                            )
                        }
                    }
                    IconButton(onClick = { onVisibleChange(!visible) }, modifier = Modifier.size(TrailingButton)) {
                        Icon(
                            imageVector = if (visible) Icons.Filled.VisibilityOff else Icons.Filled.Visibility,
                            contentDescription = stringResource(
                                if (visible) R.string.action_hide_password else R.string.action_show_password
                            ),
                            tint = colors.textSecondary
                        )
                    }
                    IconButton(
                        onClick = {
                            SensitiveClipboard.copy(context, value)
                            copied = true
                        },
                        enabled = value.isNotEmpty(),
                        modifier = Modifier.size(TrailingButton)
                    ) {
                        Icon(
                            imageVector = if (copied) Icons.Filled.Check else Icons.Filled.ContentCopy,
                            contentDescription = stringResource(R.string.action_copy_password),
                            tint = if (copied) colors.success else colors.textSecondary
                        )
                    }
                }
            },
            colors = veilixFieldColors()
        )

        if (showStrengthMeter && value.isNotEmpty()) {
            PasswordStrengthMeter(
                password = value,
                modifier = Modifier.padding(horizontal = Spacing.xs)
            )
        }
    }
}

/**
 * "Password" card: the field with generator, eye and copy, and the strength
 * meter. In extract mode only the field (no generator, no meter). The switch
 * at the top turns it into the choice of a contact.
 */
@Composable
fun PasswordCard(
    usesContact: Boolean,
    /** Null where only a password can work, so there's nothing to choose. */
    onUsesContactChange: ((Boolean) -> Unit)?,
    contactName: String?,
    onChooseContact: () -> Unit,
    value: String,
    onValueChange: (String) -> Unit,
    forExtraction: Boolean,
    visible: Boolean,
    onVisibleChange: (Boolean) -> Unit,
    onGenerate: () -> Unit,
    modifier: Modifier = Modifier
) {
    VeilixCard(modifier = modifier, spacing = Spacing.s) {
        if (onUsesContactChange != null) {
            SecretSwitch(usesContact, onUsesContactChange)
        } else {
            CardCaption(stringResource(R.string.field_password))
        }
        if (usesContact) {
            ContactChoice(contactName, onChooseContact)
            return@VeilixCard
        }
        PasswordField(
            value = value,
            onValueChange = onValueChange,
            // Decryption grades a known-existing password — the meter is
            // irrelevant and misleading, and there's nothing to generate.
            showStrengthMeter = !forExtraction,
            visible = visible,
            onVisibleChange = onVisibleChange,
            onGenerate = if (forExtraction) null else onGenerate
        )
    }
}
