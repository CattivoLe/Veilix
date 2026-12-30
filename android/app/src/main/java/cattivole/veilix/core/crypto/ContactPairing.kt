package cattivole.veilix.core.crypto

import cattivole.veilix.core.stego.ContactKeys
import cattivole.veilix.core.stego.StealthFormat
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.Base64

/**
 * Key exchange by two QR codes. The initiator (I) shows an offer, the
 * responder (R) scans it and shows an answer, I scans the answer. Both then
 * compare a 12-digit code, which is what catches someone in the middle.
 *
 * MUST stay byte-compatible with iOS `ContactPairing.swift`.
 */
object ContactPairing {
    private const val QR_PREFIX = "VEILIX:"
    private const val VERSION: Byte = 1
    private const val TYPE_OFFER: Byte = 1
    private const val TYPE_ANSWER: Byte = 2
    private const val OFFER_ID_SIZE = 16
    private const val OFFER_SIZE = 2 + P256.POINT_SIZE
    private const val ANSWER_SIZE = 2 + OFFER_ID_SIZE + P256.POINT_SIZE

    private const val CODE_ROUNDS = 600_000
    private const val CODE_RANGE = 1_000_000_000_000uL
    private const val CODE_DIGITS = 12

    // ─── Messages ─────────────────────────────────────────────────────────

    /** What a scanned QR code turned out to be. */
    sealed interface Message {
        class Offer(val bytes: ByteArray) : Message {
            val publicPoint: ByteArray get() = bytes.copyOfRange(2, OFFER_SIZE)
        }

        class Answer(val bytes: ByteArray) : Message {
            val offerId: ByteArray get() = bytes.copyOfRange(2, 2 + OFFER_ID_SIZE)
            val publicPoint: ByteArray get() = bytes.copyOfRange(2 + OFFER_ID_SIZE, ANSWER_SIZE)
        }

        /** Made by a version of Veilix this one doesn't know. */
        data object Newer : Message

        /** Not a Veilix code, or a damaged one. */
        data object Foreign : Message
    }

    fun offer(publicPoint: ByteArray): ByteArray = byteArrayOf(VERSION, TYPE_OFFER) + publicPoint

    fun answer(offer: ByteArray, publicPoint: ByteArray): ByteArray =
        byteArrayOf(VERSION, TYPE_ANSWER) + offerId(offer) + publicPoint

    /** Ties an answer to one offer. */
    fun offerId(offer: ByteArray): ByteArray = sha256(offer).copyOf(OFFER_ID_SIZE)

    /** Plain text, not a link: the system camera has nothing to open. */
    fun qrText(message: ByteArray): String =
        QR_PREFIX + Base64.getUrlEncoder().withoutPadding().encodeToString(message)

    fun parse(text: String): Message {
        if (!text.startsWith(QR_PREFIX)) return Message.Foreign
        val bytes = try {
            Base64.getUrlDecoder().decode(text.substring(QR_PREFIX.length))
        } catch (_: IllegalArgumentException) {
            return Message.Foreign
        }
        // One spelling per message: no padding, no stray bits at the end.
        if (qrText(bytes) != text || bytes.isEmpty()) return Message.Foreign
        val version = bytes[0].toInt() and 0xFF
        if (version > VERSION) return Message.Newer
        if (version < VERSION || bytes.size < 2) return Message.Foreign
        return when {
            bytes[1] == TYPE_OFFER && bytes.size == OFFER_SIZE ->
                Message.Offer(bytes).takeIf { P256.isOnCurve(it.publicPoint) }
            bytes[1] == TYPE_ANSWER && bytes.size == ANSWER_SIZE ->
                Message.Answer(bytes).takeIf { P256.isOnCurve(it.publicPoint) }
            else -> null
        } ?: Message.Foreign
    }

    // ─── Keys and code ────────────────────────────────────────────────────

    enum class Role { INITIATOR, RESPONDER }

    fun transcript(offer: ByteArray, answer: ByteArray): ByteArray = sha256(offer + answer)

    fun deriveKeys(shared: ByteArray, transcript: ByteArray, role: Role): ContactKeys {
        fun key(direction: String) = CryptoService.hkdfSha256(
            ikm = shared,
            salt = transcript,
            info = "veilix.pair.v1.$direction".toByteArray(Charsets.UTF_8),
            outputLen = CryptoService.KEY_SIZE
        )
        val toResponder = key("initiator-to-responder")
        val toInitiator = key("responder-to-initiator")
        return when (role) {
            Role.INITIATOR -> ContactKeys(send = toResponder, receive = toInitiator)
            Role.RESPONDER -> ContactKeys(send = toInitiator, receive = toResponder)
        }
    }

    /**
     * Twelve digits to compare. Slow on purpose: someone in the middle would
     * have to try about 10^12 of these before the offer runs out.
     */
    fun code(transcript: ByteArray): String {
        val derived = StealthFormat.pbkdf2Sha256(
            password = transcript,
            salt = "veilix.pair.v1.code".toByteArray(Charsets.UTF_8),
            rounds = CODE_ROUNDS
        )
        val number = ByteBuffer.wrap(derived).long.toULong() % CODE_RANGE   // first 8 bytes, big-endian
        return number.toString().padStart(CODE_DIGITS, '0')
    }

    /** `3341 0804 0832`: easier to read out loud. */
    fun grouped(code: String): String = code.chunked(4).joinToString(" ")

    private fun sha256(data: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(data)
}
