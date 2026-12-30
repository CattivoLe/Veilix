package cattivole.veilix.core.stego

import cattivole.veilix.core.crypto.CryptoService
import java.security.SecureRandom
import java.text.Normalizer
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Format v4, used for everything protected by a password or a contact's key.
 * Nothing in the image announces that a payload is there: no magic bytes, no
 * readable header, and without the secret the embedded bits can't be told
 * apart from noise by reading them. Full specification: docs/FORMAT.md in the iOS repo.
 *
 * ```
 * salt (16 B)        fixed public pseudo-random positions
 * sealed meta (23 B) secret-derived positions, AES-256-GCM
 * body               secret-derived positions, chosen AEAD
 * ```
 *
 * Bits are written with LSB matching (±1) rather than LSB replacement, which
 * leaves the pair-of-values histogram artefact classic detectors look for.
 *
 * MUST stay byte-compatible with iOS `StealthFormat.swift`.
 */
object StealthFormat {
    const val VERSION: Byte = 4
    const val SALT_SIZE = 16
    const val META_SIZE = 7
    const val TAG_SIZE = 16
    const val SEALED_META_SIZE = META_SIZE + TAG_SIZE
    const val KDF_ROUNDS = 600_000

    /** Public: the salt has to be readable before any key exists. "VEILIXV4". */
    private val SALT_POSITION_SEED: Long = 0x5645_494C_4958_5634L
    private const val SALT_BIT_COUNT = SALT_SIZE * 8
    /** Each key derived from the random salt seals exactly one message. */
    private val FIXED_NONCE = ByteArray(CryptoService.NONCE_SIZE)

    /** Same 90% slack as the marked format, keeps rejection sampling fast. */
    private fun fits(bodySize: Int, rgbCount: Int): Boolean {
        val usable = rgbCount.toLong() - SALT_BIT_COUNT
        return usable > 0 && (SEALED_META_SIZE.toLong() + bodySize) * 8 <= usable * 9 / 10
    }

    // ─── Embed ────────────────────────────────────────────────────────────

    fun embed(
        plaintext: ByteArray,
        encryption: EncryptionAlgorithm,
        compression: CompressionAlgorithm,
        secret: StegoSecret,
        pixels: ByteArray,
        rgbCount: Int
    ) {
        require(encryption.requiresPassword)
        // Checked first: no reason to spend the key derivation on a payload
        // that doesn't fit.
        if (!fits(plaintext.size + TAG_SIZE, rgbCount)) throw StegoError.MessageTooLarge

        val salt = CryptoService.randomBytes(SALT_SIZE)
        val keys = deriveKeys(secret, salt)

        val bodySize = plaintext.size + TAG_SIZE
        val meta = byteArrayOf(
            VERSION, encryption.rawValue, compression.rawValue,
            (bodySize ushr 24).toByte(), (bodySize ushr 16).toByte(),
            (bodySize ushr 8).toByte(), bodySize.toByte()
        )

        val sealedMeta = CryptoService.encrypt(
            meta, EncryptionAlgorithm.AES_GCM, keys.meta, FIXED_NONCE, aad = salt
        )
        val body = CryptoService.encrypt(
            plaintext, encryption, keys.body, FIXED_NONCE, aad = salt + meta
        )

        val taken = PositionSet(rgbCount)
        val writer = MatchingWriter()

        val saltPositions = SplitMix64(SALT_POSITION_SEED)
        forEachBit(salt) { bit ->
            val offset = nextFreeOffset(taken, rgbCount) { saltPositions.next() }
            writer.write(bit, offset, pixels)
        }

        val positions = KeystreamRng(keys.positions)
        forEachBit(sealedMeta + body) { bit ->
            val offset = nextFreeOffset(taken, rgbCount) { positions.next() }
            writer.write(bit, offset, pixels)
        }
    }

    // ─── Extract ──────────────────────────────────────────────────────────

    class Extracted(
        val encryption: EncryptionAlgorithm,
        val compression: CompressionAlgorithm,
        val plaintext: ByteArray
    )

    /**
     * A wrong password and an image with nothing in it look exactly the same
     * here — both end in [StegoError.WrongPasswordOrCorrupted]. That's the point.
     */
    fun extract(pixels: ByteArray, rgbCount: Int, password: String): Extracted {
        val reader = Reader(pixels, rgbCount)
        val keys = deriveKeys(StegoSecret.Password(password), reader.salt)
        val opened = reader.openMeta(keys) ?: throw StegoError.WrongPasswordOrCorrupted
        return reader.readBody(opened)
    }

    class ContactMatch(
        val contactIndex: Int,
        val direction: ContactDirection,
        val extracted: Extracted
    )

    /**
     * Tries every contact: the image doesn't say whose it is. The salt is read
     * once, and for each key only the sealed meta, so a wrong contact costs
     * next to nothing. The body is read once a tag has verified.
     *
     * No match and nothing in the image end in the same error, as above.
     */
    fun extractForContacts(pixels: ByteArray, rgbCount: Int, contacts: List<ContactKeys>): ContactMatch {
        val reader = Reader(pixels, rgbCount)
        contacts.forEachIndexed { index, contact ->
            for (direction in ContactDirection.entries) {
                val key = when (direction) {
                    ContactDirection.FROM_CONTACT -> contact.receive
                    ContactDirection.TO_CONTACT -> contact.send
                }
                val keys = deriveKeys(StegoSecret.ContactKey(key), reader.salt)
                val opened = reader.openMeta(keys) ?: continue
                return ContactMatch(index, direction, reader.readBody(opened))
            }
        }
        throw StegoError.WrongPasswordOrCorrupted
    }

    private class OpenedMeta(val meta: ByteArray, val keys: Keys, val positions: KeystreamRng)

    /** Reads one image, with the salt and the positions it takes found once. */
    private class Reader(private val pixels: ByteArray, private val rgbCount: Int) {
        private val taken: PositionSet
        val salt: ByteArray

        init {
            if (!fits(0, rgbCount)) throw StegoError.WrongPasswordOrCorrupted
            taken = PositionSet(rgbCount)
            val saltPositions = SplitMix64(SALT_POSITION_SEED)
            salt = read(SALT_SIZE, pixels, taken, rgbCount) { saltPositions.next() }
        }

        /** Null if the tag doesn't verify; the reader can then try other keys. */
        fun openMeta(keys: Keys): OpenedMeta? {
            val positions = KeystreamRng(keys.positions)
            val used = IntArray(SEALED_META_SIZE * 8)
            var count = 0
            val sealedMeta = read(SEALED_META_SIZE, pixels, taken, rgbCount, onTaken = { used[count++] = it }) {
                positions.next()
            }
            val meta = try {
                CryptoService.decrypt(sealedMeta, EncryptionAlgorithm.AES_GCM, keys.meta, FIXED_NONCE, aad = salt)
            } catch (_: StegoError.WrongPasswordOrCorrupted) {
                // Only the salt's positions stay taken for the next key.
                for (position in used) taken.remove(position)
                return null
            }
            return OpenedMeta(meta, keys, positions)
        }

        fun readBody(opened: OpenedMeta): Extracted {
            val meta = opened.meta
            if (meta.size != META_SIZE) throw StegoError.WrongPasswordOrCorrupted
            if (meta[0] != VERSION) throw StegoError.UnsupportedVersion(meta[0].toInt() and 0xFF)
            val encryption = EncryptionAlgorithm.fromRaw(meta[1])
                ?.takeIf { it.requiresPassword } ?: throw StegoError.UnsupportedAlgorithm
            val compression = CompressionAlgorithm.fromRaw(meta[2]) ?: throw StegoError.UnsupportedAlgorithm

            var bodySizeLong = 0L
            for (i in 3..6) bodySizeLong = (bodySizeLong shl 8) or (meta[i].toLong() and 0xFF)
            if (bodySizeLong > Int.MAX_VALUE || !fits(bodySizeLong.toInt(), rgbCount)) {
                throw StegoError.WrongPasswordOrCorrupted
            }

            val body = read(bodySizeLong.toInt(), pixels, taken, rgbCount) { opened.positions.next() }
            val plaintext = CryptoService.decrypt(
                body, encryption, opened.keys.body, FIXED_NONCE, aad = salt + meta
            )
            return Extracted(encryption, compression, plaintext)
        }
    }

    /**
     * The bytes that would be the salt if the image holds a v4 payload. Any
     * image has them, so this says nothing about whether one is there. Used
     * only to tell images apart.
     */
    fun candidateSalt(pixels: ByteArray, rgbCount: Int): ByteArray? {
        if (rgbCount <= SALT_BIT_COUNT) return null
        val taken = PositionSet(rgbCount)
        val saltPositions = SplitMix64(SALT_POSITION_SEED)
        return read(SALT_SIZE, pixels, taken, rgbCount) { saltPositions.next() }
    }

    // ─── Keys ─────────────────────────────────────────────────────────────

    /** The body key is derived only when a body is actually read or written. */
    class Keys(master: ByteArray) {
        val meta: ByteArray = expand(master, "veilix.v4.meta")
        val positions: ByteArray = expand(master, "veilix.v4.positions")
        val body: ByteArray by lazy(LazyThreadSafetyMode.NONE) { expand(master, "veilix.v4.body") }

        private fun expand(master: ByteArray, label: String) = CryptoService.hkdfSha256(
            ikm = master,
            salt = ByteArray(0),
            info = label.toByteArray(Charsets.UTF_8),
            outputLen = CryptoService.KEY_SIZE
        )
    }

    fun deriveKeys(secret: StegoSecret, salt: ByteArray): Keys = Keys(deriveMaster(secret, salt))

    internal fun deriveMaster(secret: StegoSecret, salt: ByteArray): ByteArray = when (secret) {
        is StegoSecret.Password -> {
            val password = passwordBytes(secret.text)
            if (password.isEmpty()) throw StegoError.PasswordRequired
            pbkdf2Sha256(password, salt, KDF_ROUNDS)
        }
        is StegoSecret.ContactKey -> CryptoService.hkdfSha256(
            ikm = secret.key,
            salt = salt,
            info = "veilix.v4.contact".toByteArray(Charsets.UTF_8),
            outputLen = CryptoService.KEY_SIZE
        )
    }

    /**
     * The same password can arrive as different bytes depending on the
     * keyboard and platform ("й" as one code point or two).
     */
    internal fun passwordBytes(password: String): ByteArray =
        Normalizer.normalize(password, Normalizer.Form.NFC).toByteArray(Charsets.UTF_8)

    /**
     * PBKDF2-HMAC-SHA256 with a single 32-byte block, on the platform `Mac`
     * (much faster than a hand-rolled HMAC). The key is never empty here. The
     * password-based key factories aren't used because how they turn `char[]`
     * into bytes differs between providers.
     */
    internal fun pbkdf2Sha256(password: ByteArray, salt: ByteArray, rounds: Int): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(password, "HmacSHA256"))
        mac.update(salt)
        mac.update(byteArrayOf(0, 0, 0, 1))
        var u = mac.doFinal()
        val result = u.copyOf()
        repeat(rounds - 1) {
            u = mac.doFinal(u)
            for (j in result.indices) result[j] = (result[j].toInt() xor u[j].toInt()).toByte()
        }
        return result
    }

    // ─── Bit plumbing ─────────────────────────────────────────────────────

    private inline fun nextFreeOffset(taken: PositionSet, range: Int, next: () -> Long): Int {
        var offset: Int
        do {
            offset = java.lang.Long.remainderUnsigned(next(), range.toLong()).toInt()
        } while (!taken.insert(offset))
        return offset
    }

    private inline fun read(
        byteCount: Int,
        pixels: ByteArray,
        taken: PositionSet,
        range: Int,
        onTaken: (Int) -> Unit = {},
        next: () -> Long
    ): ByteArray {
        val out = ByteArray(byteCount)
        for (i in 0 until byteCount) {
            var byte = 0
            repeat(8) {
                val offset = nextFreeOffset(taken, range, next)
                onTaken(offset)
                byte = (byte shl 1) or (pixels[byteIndexFor(offset)].toInt() and 1)
            }
            out[i] = byte.toByte()
        }
        return out
    }

    /** Most significant bit of each byte first. */
    private inline fun forEachBit(data: ByteArray, action: (Int) -> Unit) {
        for (byte in data) {
            val b = byte.toInt() and 0xFF
            for (shift in 7 downTo 0) action((b ushr shift) and 1)
        }
    }

    internal fun byteIndexFor(rgbOffset: Int): Int = (rgbOffset / 3) * 4 + rgbOffset % 3

    /**
     * LSB matching: a channel whose LSB is already right is left alone, any
     * other one moves by ±1 in a random direction. Only the LSB carries data,
     * so the direction needs no agreement with the reader.
     */
    private class MatchingWriter {
        private val random = SecureRandom()
        private var directionBits = 0L
        private var directionsLeft = 0

        fun write(bit: Int, offset: Int, pixels: ByteArray) {
            val index = byteIndexFor(offset)
            val value = pixels[index].toInt() and 0xFF
            if (value and 1 == bit) return
            val moveUp = when (value) {
                0 -> true
                255 -> false
                else -> {
                    if (directionsLeft == 0) {
                        directionBits = random.nextLong()
                        directionsLeft = 64
                    }
                    val up = directionBits and 1L == 1L
                    directionBits = directionBits ushr 1
                    directionsLeft--
                    up
                }
            }
            pixels[index] = (if (moveUp) value + 1 else value - 1).toByte()
        }
    }
}
