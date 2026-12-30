package cattivole.veilix.ui.contacts

import androidx.annotation.StringRes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import cattivole.veilix.R
import cattivole.veilix.core.stego.StealthFormat
import cattivole.veilix.data.ContactStore
import cattivole.veilix.data.DuressGuard
import kotlinx.coroutines.withContext
import kotlin.coroutines.CoroutineContext

/**
 * "Protection from coercion": the contacts password and the wipe password.
 * The screen must look the same whether or not a wipe password is set, so
 * there is nothing here to ask that, and "Done" means only that.
 */
class ProtectionModel(
    private val contacts: ContactsModel,
    private val store: ContactStore,
    private val guard: DuressGuard,
    private val worker: CoroutineContext
) {
    enum class Form { CONTACTS_PASSWORD, WIPE_PASSWORD }

    var hasContactsPassword by mutableStateOf(false)
        private set
    /** The password being entered, or null. */
    var form by mutableStateOf<Form?>(null)
        private set
    @get:StringRes
    var formProblem by mutableStateOf<Int?>(null)
        private set
    var isDone by mutableStateOf(false)
        private set

    fun refresh() {
        hasContactsPassword = store.hasPassword
        isDone = false
    }

    fun openForm(which: Form) {
        // A wipe password without the other one would be a prompt with no cover.
        if (which == Form.WIPE_PASSWORD && !store.hasPassword) return
        formProblem = null
        isDone = false
        form = which
    }

    fun closeForm() {
        form = null
        formProblem = null
    }

    fun submit(password: String, repeated: String) {
        val which = form ?: return
        val first = String(StealthFormat.passwordBytes(password), Charsets.UTF_8)
        formProblem = when {
            first.codePointCount(0, first.length) < MIN_LENGTH -> R.string.duress_too_short
            !StealthFormat.passwordBytes(repeated).contentEquals(StealthFormat.passwordBytes(password)) ->
                R.string.duress_not_matching
            else -> null
        }
        if (formProblem != null) return
        contacts.change {
            val isSameAsOther = withContext(worker) {
                when (which) {
                    Form.CONTACTS_PASSWORD -> guard.matches(password)
                    Form.WIPE_PASSWORD -> store.isPassword(password)
                }
            }
            if (form != which) return@change      // locked meanwhile
            if (isSameAsOther) {
                formProblem = R.string.duress_same
                return@change
            }
            val isSaved = when (which) {
                Form.CONTACTS_PASSWORD -> contacts.write(contacts.contacts) { store.setPassword(password, it) }
                Form.WIPE_PASSWORD -> withContext(worker) { guard.setWipePassword(password); true }
            }
            finish(isSaved)
        }
    }

    /** Also drops the wipe password, which may exist only next to this one. */
    fun turnOff() = contacts.change {
        val isSaved = contacts.write(contacts.contacts) { record ->
            store.setPassword(null, record)
            guard.clearWipePassword()
        }
        finish(isSaved)
    }

    fun removeWipePassword() = contacts.change {
        withContext(worker) { guard.clearWipePassword() }
        finish(isSaved = true)
    }

    internal fun onLocked() {
        closeForm()
        hasContactsPassword = false
        isDone = false
    }

    private fun finish(isSaved: Boolean) {
        closeForm()
        if (contacts.access != ContactsModel.Access.OPEN) return
        hasContactsPassword = store.hasPassword
        isDone = isSaved
    }

    private companion object {
        const val MIN_LENGTH = 8
    }
}
