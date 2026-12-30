package cattivole.veilix.ui.invite

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import cattivole.veilix.R
import cattivole.veilix.core.qr.QrCodes
import cattivole.veilix.ui.components.PrimaryActionButton
import cattivole.veilix.ui.contacts.QrCodeView
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

private val QrWidth = 220.dp

/** "Invite to Veilix": a code to scan on the spot, or a link to send. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InviteSheet(onDismiss: () -> Unit) {
    val colors = VeilixTheme.colors
    val context = LocalContext.current
    val qr = remember { QrCodes.encode(Invite.LINK) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = colors.sheet
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = Spacing.xxl, end = Spacing.xxl, top = Spacing.xs, bottom = Spacing.xxl),
            verticalArrangement = Arrangement.spacedBy(Spacing.l)
        ) {
            Text(
                text = stringResource(R.string.invite_title),
                style = MaterialTheme.typography.titleLarge,
                color = colors.textPrimary,
                modifier = Modifier.semantics { heading() }
            )
            Text(
                text = stringResource(R.string.invite_scan),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.textSecondary
            )
            QrCodeView(
                matrix = qr,
                description = Invite.address,
                modifier = Modifier
                    .align(Alignment.CenterHorizontally)
                    .widthIn(max = QrWidth)
                    .fillMaxWidth()
            )
            Text(
                text = Invite.address,
                style = MaterialTheme.typography.titleMedium,
                color = colors.textPrimary,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth()
            )
            PrimaryActionButton(
                label = stringResource(R.string.invite_send),
                onClick = { sendLink(context) }
            )
            Text(
                text = stringResource(R.string.invite_note),
                style = MaterialTheme.typography.bodySmall,
                color = colors.textSecondary
            )
        }
    }
}

/** Text alone: next to a picture the link would say that something is in it. */
private fun sendLink(context: Context) {
    val send = Intent(Intent.ACTION_SEND)
        .setType("text/plain")
        .putExtra(Intent.EXTRA_TEXT, Invite.message(context.getString(R.string.invite_message)))
    context.startActivity(Intent.createChooser(send, null))
}
