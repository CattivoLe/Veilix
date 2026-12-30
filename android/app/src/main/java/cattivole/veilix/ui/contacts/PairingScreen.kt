package cattivole.veilix.ui.contacts

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import cattivole.veilix.R
import cattivole.veilix.core.crypto.ContactPairing
import cattivole.veilix.core.crypto.PairingSession.Phase
import cattivole.veilix.core.qr.QrMatrix
import cattivole.veilix.ui.StatusBanner
import cattivole.veilix.ui.components.DockAction
import cattivole.veilix.ui.components.LoadingOverlay
import cattivole.veilix.ui.components.StatusBannerView
import cattivole.veilix.ui.components.TertiaryActionButton
import cattivole.veilix.ui.components.VeilixCard
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import cattivole.veilix.ui.theme.ViewerColors

/** Wide enough to scan across a table, small enough to leave room for the code. */
private val QrWidth = 280.dp

/** "Exchange keys": own QR code, the scanner, the numbers to compare, the name. */
@Composable
fun PairingScreen(model: ContactsModel, onInvite: () -> Unit) {
    val pairing = model.pairing
    val context = LocalContext.current
    var name by remember { mutableStateOf("") }

    val cameraPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) pairing.openScanner() else pairing.onCameraUnavailable()
    }
    val scan = {
        val isGranted = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        if (isGranted) pairing.openScanner() else cameraPermission.launch(Manifest.permission.CAMERA)
    }

    if (pairing.isScanning) {
        Scanner(onFound = pairing::onScanned, onUnavailable = pairing::onCameraUnavailable, onClose = pairing::closeScanner)
        return
    }

    val isEnabled = !pairing.isWorking && !model.isBusy
    val dockActions = when {
        pairing.phase == Phase.DISCARDED -> listOf(
            DockAction(stringResource(R.string.pair_restart), model::startPairing, isEnabled, DockAction.Style.Primary)
        )
        pairing.isConfirmed -> listOf(
            DockAction(
                stringResource(R.string.save),
                { model.savePaired(name) },
                isEnabled && model.canUseName(name),
                DockAction.Style.Primary
            )
        )
        pairing.code != null -> listOf(
            DockAction(stringResource(R.string.pair_match), pairing::codesMatch, isEnabled, DockAction.Style.Primary),
            DockAction(stringResource(R.string.pair_mismatch), pairing::codesDiffer, isEnabled, DockAction.Style.Tonal)
        )
        else -> listOf(DockAction(stringResource(R.string.pair_scan), scan, isEnabled, DockAction.Style.Primary))
    }

    Box(Modifier.fillMaxSize()) {
        ContactsScaffold(
            title = stringResource(R.string.pair_start),
            onBack = model::back,
            dockActions = dockActions
        ) {
            (pairing.problem ?: model.notice)?.let {
                StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(it)))
            }

            if (pairing.isConfirmed) {
                VeilixCard {
                    NameEntry(name, { name = it }, onDone = { if (model.canUseName(name)) model.savePaired(name) })
                    model.nameProblem(name)?.let {
                        StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(it)))
                    }
                }
                return@ContactsScaffold
            }

            pairing.qr?.let { qr ->
                OwnCode(
                    qr = qr,
                    hint = stringResource(
                        if (pairing.phase == Phase.ANSWERED) R.string.pair_response_hint else R.string.pair_offer_hint
                    )
                )
            }
            pairing.code?.let { CompareCard(it) }

            // Before the first scan: the other phone may not have Veilix yet.
            if (pairing.phase == Phase.OFFERING) {
                TertiaryActionButton(
                    label = stringResource(R.string.invite_title),
                    onClick = onInvite,
                    enabled = isEnabled,
                    modifier = Modifier.fillMaxWidth()
                )
            }

            // Finds out that both phones answered at once, or takes a newer offer.
            if (pairing.phase == Phase.ANSWERED) {
                TertiaryActionButton(
                    label = stringResource(R.string.pair_scan),
                    onClick = scan,
                    enabled = isEnabled,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        }
        if (pairing.isWorking || model.isBusy) LoadingOverlay(title = stringResource(R.string.status_processing))
    }
}

@Composable
private fun OwnCode(qr: QrMatrix, hint: String) {
    VeilixCard {
        QrCodeView(
            matrix = qr,
            description = hint,
            modifier = Modifier
                .align(Alignment.CenterHorizontally)
                .widthIn(max = QrWidth)
                .fillMaxWidth()
        )
        Text(
            text = hint,
            style = MaterialTheme.typography.bodyMedium,
            color = VeilixTheme.colors.textPrimary,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth()
        )
    }
}

@Composable
private fun CompareCard(code: String) {
    val colors = VeilixTheme.colors
    VeilixCard(spacing = Spacing.s) {
        Text(
            text = stringResource(R.string.pair_compare),
            style = MaterialTheme.typography.titleSmall,
            color = colors.textPrimary,
            modifier = Modifier.semantics { heading() }
        )
        Text(
            text = ContactPairing.grouped(code),
            style = MaterialTheme.typography.headlineMedium.copy(fontFamily = FontFamily.Monospace),
            color = colors.textPrimary,
            textAlign = TextAlign.Center,
            maxLines = 1,
            modifier = Modifier
                .fillMaxWidth()
                // Read digit by digit, not as three numbers.
                .semantics { contentDescription = code.toList().joinToString(" ") }
        )
        Text(
            text = stringResource(R.string.pair_compare_hint),
            style = MaterialTheme.typography.bodyMedium,
            color = colors.textSecondary
        )
    }
}

@Composable
private fun Scanner(onFound: (String) -> Unit, onUnavailable: () -> Unit, onClose: () -> Unit) {
    BackHandler(onBack = onClose)
    Box(Modifier.fillMaxSize().background(ViewerColors.backdrop)) {
        QrScanner(onFound = onFound, onUnavailable = onUnavailable, modifier = Modifier.fillMaxSize())
        IconButton(
            onClick = onClose,
            modifier = Modifier
                .align(Alignment.TopEnd)
                .statusBarsPadding()
                .padding(Spacing.s)
                .background(ViewerColors.control, VeilixShapes.capsule)
        ) {
            Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.info_close), tint = ViewerColors.onControl)
        }
        Text(
            text = stringResource(R.string.pair_camera_hint),
            style = MaterialTheme.typography.bodyLarge,
            color = ViewerColors.onControl,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(Spacing.xxl)
                .background(ViewerColors.control, VeilixShapes.field)
                .padding(horizontal = Spacing.l, vertical = Spacing.m)
        )
    }
}
