package cattivole.veilix.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import cattivole.veilix.R
import cattivole.veilix.ui.SensitiveClipboard
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import kotlinx.coroutines.delay

/** "Hidden message" card with extracted text, copy and clear. */
@Composable
fun ExtractedTextSection(
    text: String,
    onClear: () -> Unit,
    modifier: Modifier = Modifier,
    /** Whose message it is, if a contact's key opened it. */
    origin: String? = null
) {
    var copied by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val colors = VeilixTheme.colors
    LaunchedEffect(copied) { if (copied) { delay(1_200); copied = false } }

    VeilixCard(modifier = modifier, spacing = Spacing.s) {
        ResultHeader(onClear = onClear) {
            IconButton(onClick = {
                SensitiveClipboard.copy(context, text)
                copied = true
            }) {
                Icon(
                    imageVector = if (copied) Icons.Filled.Check else Icons.Filled.ContentCopy,
                    contentDescription = stringResource(R.string.action_copy_result),
                    tint = if (copied) colors.success else colors.accent
                )
            }
        }

        origin?.let { CardCaption(it) }

        SelectionContainer {
            Text(
                text = text,
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(VeilixShapes.field)
                    .background(colors.field)
                    .padding(Spacing.cardInner),
                color = colors.textPrimary,
                style = MaterialTheme.typography.bodyLarge
            )
        }
    }
}

/** Title "Hidden message", optional extra actions, and the clear button. */
@Composable
internal fun ResultHeader(onClear: () -> Unit, actions: @Composable () -> Unit = {}) {
    val colors = VeilixTheme.colors
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(
            text = stringResource(R.string.result_title),
            style = MaterialTheme.typography.titleSmall,
            color = colors.textPrimary,
            maxLines = 1,
            modifier = Modifier
                .weight(1f)
                .semantics { heading() }
        )
        actions()
        IconButton(onClick = onClear) {
            Icon(
                imageVector = Icons.Filled.Clear,
                contentDescription = stringResource(R.string.action_clear_result),
                tint = colors.textSecondary
            )
        }
    }
}
