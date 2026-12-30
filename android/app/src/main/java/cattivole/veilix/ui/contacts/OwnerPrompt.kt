package cattivole.veilix.ui.contacts

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import cattivole.veilix.R
import kotlinx.coroutines.CompletableDeferred

/**
 * The system's "confirm it's you" screen: face, finger or the phone's code.
 * It is another activity, so the UI launches [pendingIntent] and reports back
 * through [onResult].
 */
class OwnerPrompt(private val context: Context) {
    var pendingIntent by mutableStateOf<Intent?>(null)
        private set
    private var answer: CompletableDeferred<Boolean>? = null

    /** `false` if cancelled or if the phone has no screen lock. */
    suspend fun confirm(): Boolean {
        // The modern replacement, BiometricPrompt, needs a permission. This one
        // offers biometrics too, and is what the system itself still uses.
        @Suppress("DEPRECATION")
        val intent = context.getSystemService(KeyguardManager::class.java)
            ?.createConfirmDeviceCredentialIntent(context.getString(R.string.contacts_auth_reason), null)
            ?: return false
        answer?.complete(false)
        val own = CompletableDeferred<Boolean>()
        answer = own
        pendingIntent = intent
        return own.await()
    }

    fun onLaunched() {
        pendingIntent = null
    }

    fun onResult(isConfirmed: Boolean) {
        answer?.complete(isConfirmed)
        answer = null
    }
}
