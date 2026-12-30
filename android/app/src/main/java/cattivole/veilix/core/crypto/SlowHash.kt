package cattivole.veilix.core.crypto

import cattivole.veilix.core.stego.StealthFormat

/**
 * Turns a password into a key slowly enough to make guessing expensive. An
 * interface so tests can count the calls: how many are made must not depend
 * on what the password turns out to be.
 */
fun interface SlowHash {
    fun derive(password: String, salt: ByteArray): ByteArray

    companion object {
        const val SALT_SIZE = 16
        const val SIZE = 32

        /** The same derivation as for images: PBKDF2 over the NFC form. */
        val PBKDF2 = SlowHash { password, salt ->
            StealthFormat.pbkdf2Sha256(StealthFormat.passwordBytes(password), salt, StealthFormat.KDF_ROUNDS)
        }
    }
}
