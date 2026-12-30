package cattivole.veilix.core.stego

/**
 * What an image is closed with. Only the way to the master key differs: the
 * layout and everything derived from the master are the same (docs/FORMAT.md),
 * so an image doesn't tell which of the two it was.
 */
sealed interface StegoSecret {
    /** Typed by people, so it goes through a slow key derivation. */
    data class Password(val text: String) : StegoSecret

    /** 32 random bytes from a key exchange; nothing to guess, no slow step. */
    class ContactKey(val key: ByteArray) : StegoSecret {
        init {
            require(key.size == SIZE) { "contact key must be $SIZE bytes" }
        }

        companion object {
            const val SIZE = 32
        }
    }
}

/** The two keys shared with one contact, as this phone sees them. */
class ContactKeys(val send: ByteArray, val receive: ByteArray) {
    /** For work that may outlive the list: locking wipes the originals. */
    fun copy() = ContactKeys(send.copyOf(), receive.copyOf())

    fun wipe() {
        send.fill(0)
        receive.fill(0)
    }
}

/** Who made an image that a contact's key opened. */
enum class ContactDirection { FROM_CONTACT, TO_CONTACT }
