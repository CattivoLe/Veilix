package cattivole.veilix.data

/**
 * Wraps the key of the contacts file so that only the phone's owner can
 * unwrap it, after a fingerprint, a face or the screen lock code.
 */
interface OwnerKey {
    /** False without a screen lock: there is no owner to recognise. */
    val isAvailable: Boolean

    /** Asks the owner to confirm without touching any key. */
    suspend fun confirm(): Boolean

    /** Makes a new key, replacing the previous one. Null if not confirmed. */
    suspend fun wrap(secret: ByteArray): ByteArray?

    suspend fun unwrap(wrapped: ByteArray): Unwrapped

    fun delete()

    sealed interface Unwrapped {
        class Secret(val bytes: ByteArray) : Unwrapped
        /** Cancelled, or not recognised. */
        data object Denied : Unwrapped
        /** The system destroyed the key, as it does when the screen lock is turned off. */
        data object Lost : Unwrapped
    }
}
