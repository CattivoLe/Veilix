package cattivole.veilix.data

import cattivole.veilix.core.contacts.Contact
import cattivole.veilix.core.contacts.ContactRecord
import cattivole.veilix.core.crypto.CryptoService
import cattivole.veilix.core.crypto.SlowHash
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.StegoError
import java.nio.ByteBuffer
import java.security.MessageDigest

/**
 * The contacts file. Its JSON is sealed with a random data key; the data key
 * itself is stored wrapped by [OwnerKey], so the owner confirms once per
 * opening and not at every save.
 *
 * ```
 * 0x01, size of the wrapped key (1 B), wrapped key, nonce (12 B), sealed content
 * content: length (4 B), body, zeros up to a multiple of 64 KiB
 * body:    0x00, JSON                                      no contacts password
 *          0x01, salt (16 B), nonce (12 B), sealed JSON    with one
 * ```
 *
 * The file alone tells neither how many contacts there are nor whether they
 * have a password: the first is hidden by the padding, the second is inside
 * the seal. The data key is in memory only between [open] and [lock].
 */
class ContactStore(
    private val files: PrivateFiles,
    private val hash: SlowHash = SlowHash.PBKDF2
) {
    private class Layer(val salt: ByteArray, val key: ByteArray)

    private class Session(val dataKey: ByteArray, val wrappedKey: ByteArray) {
        var layer: Layer? = null
        /** Content still closed with the contacts password. */
        var closed: ByteArray? = null
    }

    private var session: Session? = null

    class Unreadable : Exception()

    val exists: Boolean get() = files.exists(FILE)

    /** False until [open] or [start]: there's no key to seal the file with. */
    val canSave: Boolean @Synchronized get() = session?.let { it.closed == null } == true

    val hasPassword: Boolean @Synchronized get() = session?.layer != null

    fun wrappedKey(): ByteArray = parse(files.read(FILE)).wrappedKey

    /**
     * Opens the file. Null means the contacts password is needed next.
     *
     * @throws ContactRecord.NewerVersion if a later Veilix wrote it
     */
    @Synchronized
    fun open(dataKey: ByteArray): List<Contact>? {
        lock()
        val file = parse(files.read(FILE))
        val content = unpadded(unseal(dataKey, file.sealed) ?: throw Unreadable())
        val opened = Session(dataKey, file.wrappedKey)
        return when (content.firstOrNull()) {
            PLAIN -> ContactRecord.decode(content.copyOfRange(1, content.size)).also { session = opened }
            LAYERED -> {
                opened.closed = content.copyOfRange(1, content.size)
                session = opened
                null
            }
            null -> throw Unreadable()
            else -> throw ContactRecord.NewerVersion()
        }
    }

    /** Null if the password is wrong. Always one [SlowHash] call. */
    @Synchronized
    fun openWithPassword(password: String): List<Contact>? {
        val current = session
        val closed = current?.closed ?: throw Unreadable()
        if (closed.size < SlowHash.SALT_SIZE) throw Unreadable()
        val layer = layer(password, closed.copyOf(SlowHash.SALT_SIZE))
        val json = unseal(layer.key, closed.copyOfRange(SlowHash.SALT_SIZE, closed.size)) ?: return null
        val contacts = ContactRecord.decode(json)
        current.layer = layer
        current.closed = null
        return contacts
    }

    /** A new store. Nothing is written before the first [save]. */
    @Synchronized
    fun start(dataKey: ByteArray, wrappedKey: ByteArray) {
        lock()
        session = Session(dataKey, wrappedKey)
    }

    /** [record] is from [ContactRecord.encode]. */
    @Synchronized
    fun save(record: ByteArray) {
        val current = session?.takeIf { it.closed == null } ?: throw Unreadable()
        write(current, current.layer, record)
    }

    /** Sets, replaces or (with null) removes the contacts password. */
    @Synchronized
    fun setPassword(password: String?, record: ByteArray) {
        val current = session?.takeIf { it.closed == null } ?: throw Unreadable()
        val layer = password?.let { layer(it, CryptoService.randomBytes(SlowHash.SALT_SIZE)) }
        write(current, layer, record)
        current.layer?.key?.fill(0)
        current.layer = layer
    }

    /** Whether [password] is the contacts password in use. */
    @Synchronized
    fun isPassword(password: String): Boolean {
        val layer = session?.layer ?: return false
        return MessageDigest.isEqual(layer(password, layer.salt).key, layer.key)
    }

    @Synchronized
    fun lock() {
        session?.dataKey?.fill(0)
        session?.layer?.key?.fill(0)
        session = null
    }

    @Synchronized
    fun delete() {
        lock()
        files.delete(FILE)
    }

    // ─── File ─────────────────────────────────────────────────────────────

    private class Parsed(val wrappedKey: ByteArray, val sealed: ByteArray)

    private fun parse(data: ByteArray?): Parsed {
        if (data == null || data.size < 2) throw Unreadable()
        if (data[0] != FILE_VERSION) throw ContactRecord.NewerVersion()
        val keyEnd = 2 + (data[1].toInt() and 0xFF)
        if (data.size < keyEnd) throw Unreadable()
        return Parsed(data.copyOfRange(2, keyEnd), data.copyOfRange(keyEnd, data.size))
    }

    private fun write(session: Session, layer: Layer?, record: ByteArray) {
        val content = if (layer == null) {
            byteArrayOf(PLAIN) + record
        } else {
            byteArrayOf(LAYERED) + layer.salt + seal(layer.key, record)
        }
        val wrapped = session.wrappedKey
        files.write(FILE, byteArrayOf(FILE_VERSION, wrapped.size.toByte()) + wrapped + seal(session.dataKey, padded(content)))
    }

    private fun padded(body: ByteArray): ByteArray {
        val size = (LENGTH_SIZE + body.size + PADDING_STEP - 1) / PADDING_STEP * PADDING_STEP
        return ByteBuffer.allocate(size).putInt(body.size).put(body).array()
    }

    private fun unpadded(content: ByteArray): ByteArray {
        if (content.size < LENGTH_SIZE) throw Unreadable()
        val size = ByteBuffer.wrap(content).int
        if (size !in 0..content.size - LENGTH_SIZE) throw Unreadable()
        return content.copyOfRange(LENGTH_SIZE, LENGTH_SIZE + size)
    }

    private fun layer(password: String, salt: ByteArray) = Layer(salt, hash.derive(password, salt))

    /** A new nonce every time: the same key seals every version of the file. */
    private fun seal(key: ByteArray, data: ByteArray): ByteArray {
        val nonce = CryptoService.randomBytes(CryptoService.NONCE_SIZE)
        return nonce + CryptoService.encrypt(data, EncryptionAlgorithm.AES_GCM, key, nonce)
    }

    private fun unseal(key: ByteArray, sealed: ByteArray): ByteArray? {
        if (sealed.size < CryptoService.NONCE_SIZE) return null
        val nonce = sealed.copyOf(CryptoService.NONCE_SIZE)
        val body = sealed.copyOfRange(CryptoService.NONCE_SIZE, sealed.size)
        return try {
            CryptoService.decrypt(body, EncryptionAlgorithm.AES_GCM, key, nonce)
        } catch (_: StegoError.WrongPasswordOrCorrupted) {
            null
        }
    }

    companion object {
        const val FILE = "contacts"
        private const val FILE_VERSION: Byte = 1
        private const val LENGTH_SIZE = 4
        /** More than a hundred contacts normally take. */
        private const val PADDING_STEP = 1 shl 16
        private const val PLAIN: Byte = 0
        private const val LAYERED: Byte = 1
    }
}
