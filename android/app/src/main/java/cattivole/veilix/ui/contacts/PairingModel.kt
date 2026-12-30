package cattivole.veilix.ui.contacts

import androidx.annotation.StringRes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import cattivole.veilix.R
import cattivole.veilix.core.crypto.ContactPairing
import cattivole.veilix.core.crypto.PairingSession
import cattivole.veilix.core.crypto.PairingSession.Phase
import cattivole.veilix.core.crypto.PairingSession.Problem
import cattivole.veilix.core.qr.QrCodes
import cattivole.veilix.core.qr.QrMatrix
import cattivole.veilix.core.stego.ContactKeys
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.coroutines.CoroutineContext

/** The key exchange screen. Nothing of it outlives the screen. */
class PairingModel(
    private val scope: CoroutineScope,
    private val newSession: () -> PairingSession,
    private val main: CoroutineContext,
    private val worker: CoroutineContext
) {
    var phase by mutableStateOf(Phase.DISCARDED)
        private set
    var qr by mutableStateOf<QrMatrix?>(null)
        private set
    /** Twelve digits, once there are keys to compare. */
    var code by mutableStateOf<String?>(null)
        private set
    /** The codes were found equal: what's left is a name. */
    var isConfirmed by mutableStateOf(false)
        private set
    var isScanning by mutableStateOf(false)
        private set
    var isWorking by mutableStateOf(false)
        private set
    @get:StringRes
    var problem by mutableStateOf<Int?>(null)
        private set

    private var session: PairingSession? = null
    private var expiry: Job? = null

    fun start() {
        discard()
        session = newSession()
        publish()
    }

    fun openScanner() {
        if (isWorking || isConfirmed) return
        problem = null
        isScanning = true
    }

    fun closeScanner() {
        isScanning = false
    }

    fun onCameraUnavailable() {
        isScanning = false
        problem = R.string.error_camera_denied
    }

    /** Text of whatever QR code the camera found. */
    fun onScanned(text: String) {
        val current = session ?: return
        if (!isScanning || isWorking) return
        isScanning = false
        isWorking = true
        scope.launch(main) {
            val (failure, digits) = withContext(worker) {
                val failure = current.accept(text)
                failure to current.transcript?.takeIf { failure == null }?.let(ContactPairing::code)
            }
            // Dropped while the code was being worked out.
            if (session !== current) return@launch
            isWorking = false
            problem = failure?.let(::textFor)
            // A failed scan keeps the exchange and its code, unless it restarted it.
            if (digits != null || current.keys == null) code = digits
            publish()
        }
    }

    fun codesMatch() {
        if (code != null) isConfirmed = true
    }

    /** Someone may be in the middle: these keys must never be used. */
    fun codesDiffer() {
        discard()
        problem = R.string.pair_discarded
    }

    /** A copy of the keys, only after the codes were confirmed. */
    fun confirmedKeys(): ContactKeys? = if (isConfirmed) session?.keys?.copy() else null

    fun discard() {
        expiry?.cancel()
        expiry = null
        session?.discard()
        session = null
        phase = Phase.DISCARDED
        qr = null
        code = null
        isConfirmed = false
        isScanning = false
        isWorking = false
        problem = null
    }

    /** Swaps an offer that ran out for a new one. */
    fun refresh() {
        if (session?.refreshIfExpired() == true) publish()
    }

    private fun publish() {
        val current = session ?: return
        phase = current.phase
        qr = current.qrText?.let(QrCodes::encode)
        expiry?.cancel()
        val left = current.millisUntilExpiry() ?: return
        expiry = scope.launch(main) {
            delay(left)
            expiry = null
            refresh()
        }
    }

    @StringRes
    private fun textFor(problem: Problem): Int = when (problem) {
        Problem.FOREIGN -> R.string.pair_error_foreign
        Problem.NEWER -> R.string.pair_error_newer
        Problem.OWN -> R.string.pair_error_own
        Problem.OTHER_OFFER -> R.string.pair_error_other
        Problem.BOTH_ANSWERED -> R.string.pair_error_both
    }
}
