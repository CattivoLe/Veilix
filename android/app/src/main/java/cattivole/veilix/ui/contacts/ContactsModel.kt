package cattivole.veilix.ui.contacts

import androidx.annotation.StringRes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import cattivole.veilix.R
import cattivole.veilix.core.contacts.Contact
import cattivole.veilix.core.contacts.ContactName
import cattivole.veilix.core.contacts.ContactRecord
import cattivole.veilix.core.crypto.CryptoService
import cattivole.veilix.core.crypto.PairingSession
import cattivole.veilix.core.stego.ContactDirection
import cattivole.veilix.core.stego.ContactKeys
import cattivole.veilix.core.stego.SteganographyService
import cattivole.veilix.data.ContactStore
import cattivole.veilix.data.ContactsAttempts
import cattivole.veilix.data.DuressGuard
import cattivole.veilix.data.OwnerKey
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.UUID
import kotlin.coroutines.CoroutineContext

/**
 * Contacts as the screens see them: opening and locking the list, the contact
 * an image is for, and the changes to the list. Exchanging keys is in
 * [PairingModel], protection from coercion in [ProtectionModel].
 *
 * Everything here is called on the main thread; [worker] does the slow parts.
 */
class ContactsModel(
    private val scope: CoroutineScope,
    private val store: ContactStore,
    private val ownerKey: OwnerKey,
    private val guard: DuressGuard,
    private val attempts: ContactsAttempts,
    newSession: () -> PairingSession,
    /** Clears whatever is open or typed on the main screen. */
    private val clearOpenSecrets: suspend () -> Unit,
    private val main: CoroutineContext = Dispatchers.Main.immediate,
    private val worker: CoroutineContext = Dispatchers.Default
) {
    enum class Access { CLOSED, NEEDS_SCREEN_LOCK, NEEDS_PASSWORD, OPEN }
    enum class Screen { LIST, PAIRING, PROTECTION }

    var access by mutableStateOf(Access.CLOSED)
        private set
    var screen by mutableStateOf<Screen?>(null)
        private set
    /** Empty unless [access] is OPEN. */
    var contacts by mutableStateOf<List<Contact>>(emptyList())
        private set
    /** Who the next image is for. */
    var selected by mutableStateOf<Contact?>(null)
        private set
    /** Last thing that went wrong, or null. */
    @get:StringRes
    var notice by mutableStateOf<Int?>(null)
        internal set
    var isBusy by mutableStateOf(false)
        private set
    var passwordLockedUntilMs by mutableStateOf(attempts.lockedUntilMs)
        private set

    /** [notice] for the screens: the password prompt shows its own while it's up. */
    val screenNotice: Int? get() = notice.takeIf { access != Access.NEEDS_PASSWORD }

    val pairing = PairingModel(scope, newSession, main, worker)
    val protection = ProtectionModel(this, store, guard, worker)

    /** Grows with every locking, so late results of slow work can be told apart. */
    private var epoch = 0
    private var whenOpen: () -> Unit = {}
    private var isConfirming = false
    private var isInBackground = false

    // ─── Opening ──────────────────────────────────────────────────────────

    /** "For: choose a contact": the list, once the owner has confirmed. */
    fun showList() {
        screen = Screen.LIST
        unlock()
    }

    /** Runs [onOpen] with the contacts open, asking for whatever it takes. */
    fun unlock(onOpen: () -> Unit = {}) {
        if (isBusy || isConfirming) return
        notice = null
        if (access == Access.OPEN) return onOpen()
        whenOpen = onOpen
        if (access == Access.NEEDS_PASSWORD) return
        if (!ownerKey.isAvailable) {
            access = Access.NEEDS_SCREEN_LOCK
            notice = R.string.contacts_need_lock
            return
        }
        access = Access.CLOSED
        scope.launch {
            try {
                if (store.exists) openStored() else if (confirming { ownerKey.confirm() }) opened(emptyList()) else refuse()
            } catch (e: CancellationException) {
                throw e
            } catch (_: ContactRecord.NewerVersion) {
                refuse(R.string.contacts_newer)
            } catch (_: Exception) {
                refuse()
            }
        }
    }

    private suspend fun openStored() {
        val wrapped = store.wrappedKey()
        val started = epoch
        when (val result = confirming { ownerKey.unwrap(wrapped) }) {
            OwnerKey.Unwrapped.Denied -> refuse()
            OwnerKey.Unwrapped.Lost -> {
                guard.wipe { withContext(main) { forget() } }
                refuse(R.string.contacts_lost)
            }
            is OwnerKey.Unwrapped.Secret -> {
                if (epoch != started) return result.bytes.fill(0)
                val list = store.open(result.bytes)
                if (list != null) return opened(list)
                passwordLockedUntilMs = attempts.lockedUntilMs
                access = Access.NEEDS_PASSWORD
            }
        }
    }

    private enum class Check { OPENED, WRONG, WIPED }

    /**
     * The contacts password. The wipe password is looked for first and also
     * while the prompt is locked after mistakes. Every outcome costs two slow
     * hashes, so the time it takes says nothing.
     */
    fun submitPassword(password: String) {
        if (access != Access.NEEDS_PASSWORD || isBusy || password.isEmpty()) return
        notice = null
        val started = epoch
        val next = whenOpen
        busy(onFailure = { refuse(if (it is ContactRecord.NewerVersion) R.string.contacts_newer else R.string.contacts_locked) }) {
            var list = emptyList<Contact>()
            val check = withContext(worker) {
                when {
                    guard.matches(password) -> {
                        // Side by side, so the wipe doesn't add to the time.
                        val wipe = startWipe(clearOpenSecrets)
                        guard.imitateCheck(password)
                        wipe.join()
                        Check.WIPED
                    }
                    attempts.isLocked -> {
                        guard.imitateCheck(password)
                        Check.WRONG
                    }
                    else -> store.openWithPassword(password)?.let { list = it; Check.OPENED }
                        ?: Check.WRONG.also { attempts.onFailure() }
                }
            }
            when {
                check == Check.WIPED -> if (!isInBackground) opened(emptyList(), next)
                // Locked while this was being worked out.
                epoch != started -> store.lock()
                check == Check.OPENED -> {
                    attempts.clear()
                    opened(list, next)
                }
                else -> notice = R.string.contacts_wrong_password
            }
            passwordLockedUntilMs = attempts.lockedUntilMs
        }
    }

    fun onPasswordLockoutExpired() {
        passwordLockedUntilMs = 0L
    }

    fun cancelPassword() {
        if (access != Access.NEEDS_PASSWORD || isBusy) return
        forget()
        notice = R.string.contacts_locked
    }

    /** "Forgot it? Erase contacts": the way out when the password is lost. */
    fun eraseContacts() {
        if (access != Access.NEEDS_PASSWORD || isBusy) return
        val next = whenOpen
        busy {
            withContext(worker) { guard.wipe { withContext(main) { forget() } } }
            passwordLockedUntilMs = attempts.lockedUntilMs
            if (!isInBackground) opened(emptyList(), next)
        }
    }

    private fun opened(list: List<Contact>, next: () -> Unit = whenOpen) {
        contacts = list
        access = Access.OPEN
        notice = null
        whenOpen = {}
        next()
    }

    private fun refuse(@StringRes reason: Int = R.string.contacts_locked) {
        forget()
        notice = reason
    }

    // ─── Locking ──────────────────────────────────────────────────────────

    fun onBackground() {
        isInBackground = true
        // The confirmation screen is what covered the app: wait for its answer.
        if (!isConfirming) close()
    }

    fun onForeground() {
        isInBackground = false
    }

    /** Drops the keys, the names and a running exchange, and leaves the screens. */
    fun close() {
        forget()
        screen = null
        notice = null
    }

    private fun forget() {
        epoch++
        pairing.discard()
        protection.onLocked()
        store.lock()
        contacts.forEach { it.keys.wipe() }
        contacts = emptyList()
        selected = null
        access = Access.CLOSED
        whenOpen = {}
        if (screen != null) screen = Screen.LIST
    }

    private suspend fun <T> confirming(ask: suspend () -> T): T {
        isConfirming = true
        try {
            return ask()
        } finally {
            isConfirming = false
            // Answered, but the app didn't come back with the answer.
            if (isInBackground) scope.launch {
                delay(RETURN_GRACE_MS)
                if (isInBackground && !isConfirming) close()
            }
        }
    }

    // ─── Screens ──────────────────────────────────────────────────────────

    fun back() {
        notice = null
        when (screen) {
            Screen.PAIRING -> {
                pairing.discard()
                screen = Screen.LIST
            }
            Screen.PROTECTION -> screen = Screen.LIST
            else -> screen = null
        }
    }

    fun showProtection() {
        if (access != Access.OPEN) return
        notice = null
        protection.refresh()
        screen = Screen.PROTECTION
    }

    /** The main screen has something newer to say. */
    fun clearNotice() {
        notice = null
    }

    fun startPairing() {
        if (access != Access.OPEN || isBusy) return
        if (contacts.size >= ContactRecord.MAX_CONTACTS) {
            notice = R.string.contact_limit
            return
        }
        notice = null
        pairing.start()
        screen = Screen.PAIRING
    }

    // ─── The list ─────────────────────────────────────────────────────────

    fun select(contact: Contact) {
        if (access != Access.OPEN) return
        selected = contact
        notice = null
        screen = null
    }

    /** What's wrong with a name, or null. [exceptId] is the contact being renamed. */
    @StringRes
    fun nameProblem(raw: String, exceptId: String? = null): Int? {
        val name = ContactName.normalized(raw) ?: return null
        return if (ContactName.isTaken(name, contacts, exceptId)) R.string.contact_name_taken else null
    }

    fun canUseName(raw: String, exceptId: String? = null): Boolean =
        ContactName.normalized(raw) != null && nameProblem(raw, exceptId) == null

    /** Saves the contact whose codes matched. */
    fun savePaired(rawName: String) {
        if (access != Access.OPEN || !canUseName(rawName) || contacts.size >= ContactRecord.MAX_CONTACTS) return
        // A copy: the exchange may be dropped, and its keys wiped, meanwhile.
        val keys = pairing.confirmedKeys() ?: return
        val contact = Contact(UUID.randomUUID().toString(), ContactName.normalized(rawName)!!, keys)
        change {
            if (persist(contacts + contact)) {
                pairing.discard()
                screen = Screen.LIST
            } else {
                keys.wipe()
            }
        }
    }

    fun rename(contact: Contact, rawName: String) {
        if (access != Access.OPEN || !canUseName(rawName, exceptId = contact.id)) return
        val renamed = contact.renamed(ContactName.normalized(rawName)!!)
        change {
            if (persist(contacts.map { if (it.id == contact.id) renamed else it }) && selected?.id == contact.id) {
                selected = renamed
            }
        }
    }

    fun delete(contact: Contact) {
        if (access != Access.OPEN) return
        change {
            if (persist(contacts.filter { it.id != contact.id })) {
                if (selected?.id == contact.id) selected = null
                contact.keys.wipe()
            }
        }
    }

    private suspend fun persist(updated: List<Contact>): Boolean {
        val isSaved = write(updated) { store.save(it) }
        if (isSaved) contacts = updated
        return isSaved
    }

    /**
     * Writes the store, making its key first if there isn't one yet, which
     * asks the owner to confirm once more. False if nothing was changed.
     */
    internal suspend fun write(updated: List<Contact>, save: (ByteArray) -> Unit): Boolean {
        val started = epoch
        // Encoded here rather than on the worker: locking wipes the keys, and
        // must not catch them half written.
        val record = ContactRecord.encode(updated)
        val isSaved = try {
            if (!store.canSave) {
                val dataKey = CryptoService.randomBytes(CryptoService.KEY_SIZE)
                val wrapped = confirming { ownerKey.wrap(dataKey) }
                if (epoch != started) return false
                if (wrapped != null) store.start(dataKey, wrapped)
            }
            store.canSave && withContext(worker) { save(record); true }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            false
        } finally {
            record.fill(0)
        }
        if (epoch != started) return false
        if (!isSaved) notice = R.string.contacts_failed
        return isSaved
    }

    internal fun change(work: suspend () -> Unit) {
        if (isBusy) return
        notice = null
        busy(onFailure = { notice = R.string.contacts_failed }, work = work)
    }

    private fun busy(onFailure: (Exception) -> Unit = {}, work: suspend () -> Unit) {
        isBusy = true
        scope.launch {
            try {
                work()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                onFailure(e)
            } finally {
                isBusy = false
            }
        }
    }

    // ─── Images ───────────────────────────────────────────────────────────

    /** What a contact's key opened, and whose it was. */
    class Reading(
        val decoded: SteganographyService.Decoded,
        val name: String?,
        val direction: ContactDirection?
    )

    /**
     * Tries every contact on an image. Failures are not counted: a contact's
     * key can't be guessed, and noting the image would leave a trace of it.
     */
    suspend fun read(image: () -> ReadableImage): Reading {
        val names = contacts.map { it.name }
        // Copies, because locking wipes the originals while this still runs.
        val keys = contacts.map { it.keys.copy() }
        try {
            return withContext(worker) {
                val source = image()
                val result = SteganographyService.decodeForContacts(source.pixels, source.width, source.height, keys)
                Reading(result.decoded, result.contactIndex?.let(names::get), result.direction)
            }
        } finally {
            keys.forEach(ContactKeys::wipe)
        }
    }

    class ReadableImage(val pixels: ByteArray, val width: Int, val height: Int)

    /**
     * For passwords typed on the main screen, before anything is done with
     * them. If this is the wipe password, returns the wipe, already running:
     * the caller goes on as after a mistake and waits for it before answering.
     * Side by side the two take as long as a mistake alone.
     */
    suspend fun wipeIfAsked(password: String, clearOpen: suspend () -> Unit): Job? {
        if (!withContext(worker) { guard.matches(password) }) return null
        return startWipe(clearOpen)
    }

    /** Not tied to the screen that asked: a wipe once started must finish. */
    private fun startWipe(clearOpen: suspend () -> Unit): Job = scope.launch(worker + NonCancellable) {
        guard.wipe {
            withContext(main) { forget() }
            clearOpen()
        }
    }

    private companion object {
        /** Time for the app to return from the confirmation screen. */
        const val RETURN_GRACE_MS = 3_000L
    }
}
