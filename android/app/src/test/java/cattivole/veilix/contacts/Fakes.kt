package cattivole.veilix.contacts

import cattivole.veilix.core.crypto.PairingSession
import cattivole.veilix.core.crypto.SlowHash
import cattivole.veilix.core.qr.QrMatrix
import cattivole.veilix.data.ContactStore
import cattivole.veilix.data.ContactsAttempts
import cattivole.veilix.data.DuressGuard
import cattivole.veilix.data.OwnerKey
import cattivole.veilix.data.PrivateFiles
import cattivole.veilix.ui.contacts.ContactsModel
import com.google.zxing.BinaryBitmap
import com.google.zxing.Binarizer
import com.google.zxing.DecodeHintType
import com.google.zxing.LuminanceSource
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.BitArray
import com.google.zxing.common.BitMatrix
import com.google.zxing.qrcode.QRCodeReader
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlin.coroutines.EmptyCoroutineContext
import java.io.IOException
import java.security.MessageDigest

internal class FakeFiles : PrivateFiles {
    val stored = HashMap<String, ByteArray>()
    /** Called before every change; may throw to fail it or to "kill the app". */
    var beforeChange: (String) -> Unit = {}

    override fun exists(name: String) = name in stored
    override fun read(name: String) = stored[name]?.copyOf()
    override fun write(name: String, data: ByteArray) {
        beforeChange("write $name")
        stored[name] = data.copyOf()
    }
    override fun delete(name: String) {
        beforeChange("delete $name")
        stored.remove(name)
    }
}

internal class CountingHash : SlowHash {
    var calls = 0
    override fun derive(password: String, salt: ByteArray): ByteArray {
        calls++
        return MessageDigest.getInstance("SHA-256").digest(salt + password.toByteArray())
    }
}

/** A Keystore key whose owner answers as told. */
internal class FakeOwnerKey : OwnerKey {
    override var isAvailable = true
    var confirms = true
    /** Set to hold the answer back, as while the system screen is up. */
    var pending: CompletableDeferred<Boolean>? = null
    var prompts = 0
    var key: Byte? = null
    private var nextKey: Byte = 1
    var beforeDelete: () -> Unit = {}

    override suspend fun confirm(): Boolean {
        prompts++
        return pending?.await() ?: confirms
    }

    override suspend fun wrap(secret: ByteArray): ByteArray? {
        if (!confirm()) return null
        val made = nextKey++
        key = made
        return byteArrayOf(made) + secret.map { (it.toInt() xor made.toInt()).toByte() }
    }

    override suspend fun unwrap(wrapped: ByteArray): OwnerKey.Unwrapped {
        if (!confirm()) return OwnerKey.Unwrapped.Denied
        val current = key?.takeIf { it == wrapped[0] } ?: return OwnerKey.Unwrapped.Lost
        return OwnerKey.Unwrapped.Secret(
            wrapped.drop(1).map { (it.toInt() xor current.toInt()).toByte() }.toByteArray()
        )
    }

    override fun delete() {
        beforeDelete()
        key = null
    }
}

internal class FakeLog : ContactsAttempts.Log {
    override var failures = 0
    override var lastFailureMs = 0L
    override var lockedUntilMs = 0L
    val isUntouched get() = failures == 0 && lastFailureMs == 0L && lockedUntilMs == 0L
    override fun clear() {
        failures = 0
        lastFailureMs = 0
        lockedUntilMs = 0
    }
}

/** The app's storage and models, wired as in MainViewModel but in memory. */
internal class ContactsWorld {
    val files = FakeFiles()
    val hash = CountingHash()
    val ownerKey = FakeOwnerKey()
    val log = FakeLog()
    var now = 10_000_000L
    var secretsCleared = 0
    var otherFilesDeleted = 0

    /** One run of the app. Making another is what a restart does. */
    inner class Run {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        val store = ContactStore(files, hash)
        val attempts = ContactsAttempts(log) { now }
        val guard = DuressGuard(files, object : DuressGuard.Storage {
            override fun deleteKey() = ownerKey.delete()
            override fun deleteFiles() {
                store.delete()
                attempts.clear()
                otherFilesDeleted++
            }
        }, hash)
        val model: ContactsModel

        init {
            guard.prepare()
            model = ContactsModel(
                scope, store, ownerKey, guard, attempts,
                newSession = { PairingSession({ now }) },
                clearOpenSecrets = { secretsCleared++ },
                main = EmptyCoroutineContext,
                worker = EmptyCoroutineContext
            )
        }

        /** Exchanges keys with a phone that isn't there and saves the contact. */
        fun pair(name: String): PairingSession {
            val other = PairingSession({ now })
            model.startPairing()
            model.pairing.openScanner()
            model.pairing.onScanned(other.qrText!!)
            model.pairing.codesMatch()
            other.accept(lastQr())
            model.savePaired(name)
            return other
        }

        /** Text of the QR code on screen, read as the other phone would. */
        fun lastQr(): String = readQr(model.pairing.qr!!)

        fun setContactsPassword(password: String) {
            model.showProtection()
            model.protection.openForm(cattivole.veilix.ui.contacts.ProtectionModel.Form.CONTACTS_PASSWORD)
            model.protection.submit(password, password)
        }

        fun setWipePassword(password: String) {
            model.showProtection()
            model.protection.openForm(cattivole.veilix.ui.contacts.ProtectionModel.Form.WIPE_PASSWORD)
            model.protection.submit(password, password)
        }
    }

    fun failing(what: String): (String) -> Unit = { if (it == what) throw IOException(what) }
}

/**
 * Reads a code as drawn. A camera gets many tries at slightly different sizes
 * and angles; in a single one ZXing misses a code now and then, so here it is
 * told that the image is nothing but the code.
 */
internal fun readQr(matrix: QrMatrix): String {
    val side = matrix.size + 8
    val pixels = BitMatrix(side)
    for (y in 0 until matrix.size) for (x in 0 until matrix.size) {
        if (matrix.isDark(x, y)) pixels.set(x + 4, y + 4)
    }
    val image = object : Binarizer(PlanarYUVLuminanceSource(ByteArray(side * side), side, side, 0, 0, side, side, false)) {
        override fun getBlackRow(y: Int, row: BitArray?): BitArray = pixels.getRow(y, row)
        override fun getBlackMatrix(): BitMatrix = pixels
        override fun createBinarizer(source: LuminanceSource): Binarizer = this
    }
    return QRCodeReader().decode(BinaryBitmap(image), mapOf(DecodeHintType.PURE_BARCODE to true)).text
}
