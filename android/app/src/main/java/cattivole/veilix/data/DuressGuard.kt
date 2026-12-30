package cattivole.veilix.data

import cattivole.veilix.core.crypto.CryptoService
import cattivole.veilix.core.crypto.SlowHash
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import java.security.MessageDigest

/**
 * The wipe password: typed instead of a real one, it erases the contacts and
 * everything open, and the app answers as to an ordinary mistake.
 *
 * Nothing may tell whether such a password is set. Its verifier therefore
 * always exists (random bytes until a password is set and again after every
 * wipe), and [matches] always does the same work. Don't log, show or count
 * anything here.
 */
class DuressGuard(
    private val files: PrivateFiles,
    private val storage: Storage,
    private val hash: SlowHash = SlowHash.PBKDF2
) {
    /** What a wipe destroys on disk. */
    interface Storage {
        /** Without it the contacts file is noise, so it goes first. */
        fun deleteKey()
        fun deleteFiles()
    }

    /** Call at launch, before anything reads the contacts. */
    fun prepare() {
        if (files.exists(MARKER)) {
            // The app was closed in the middle of a wipe.
            finish(eraseStorage())
        } else if (files.read(VERIFIER)?.size != VERIFIER_SIZE) {
            clearWipePassword()
        }
    }

    /** Always one [SlowHash] call and a comparison that takes constant time. */
    fun matches(password: String): Boolean {
        val verifier = files.read(VERIFIER)?.takeIf { it.size == VERIFIER_SIZE }
            ?: CryptoService.randomBytes(VERIFIER_SIZE)
        val derived = hash.derive(password, verifier.copyOf(SlowHash.SALT_SIZE))
        return MessageDigest.isEqual(derived, verifier.copyOfRange(SlowHash.SALT_SIZE, VERIFIER_SIZE))
    }

    /**
     * The work of checking a password against the contacts, for the answers
     * given without such a check. Otherwise they would come sooner.
     */
    fun imitateCheck(password: String) {
        hash.derive(password, CryptoService.randomBytes(SlowHash.SALT_SIZE))
    }

    fun setWipePassword(password: String) {
        val salt = CryptoService.randomBytes(SlowHash.SALT_SIZE)
        files.write(VERIFIER, salt + hash.derive(password, salt))
    }

    fun clearWipePassword() = files.write(VERIFIER, CryptoService.randomBytes(VERIFIER_SIZE))

    /**
     * Erases for good. Once started it runs to the end even if the screen
     * that asked is gone; if the app is killed, [prepare] finishes the job.
     */
    suspend fun wipe(clearMemory: suspend () -> Unit) = withContext(NonCancellable) {
        attempt { files.write(MARKER, byteArrayOf(1)) }
        val isErased = eraseStorage()
        attempt { clearMemory() }
        finish(isErased)
    }

    private fun eraseStorage(): Boolean {
        val isKeyGone = attempt { storage.deleteKey() }
        val areFilesGone = attempt { storage.deleteFiles() }
        return isKeyGone && areFilesGone
    }

    /** The marker stays if something couldn't be erased, for another try at the next launch. */
    private fun finish(isErased: Boolean) {
        val isReset = attempt { clearWipePassword() }
        if (isErased && isReset) attempt { files.delete(MARKER) }
    }

    /** One failed step must not save the rest from being erased. */
    private inline fun attempt(step: () -> Unit): Boolean = try {
        step()
        true
    } catch (_: Exception) {
        false
    }

    companion object {
        const val VERIFIER = "guard"
        const val MARKER = "pending"
        const val VERIFIER_SIZE = SlowHash.SALT_SIZE + SlowHash.SIZE
    }
}
