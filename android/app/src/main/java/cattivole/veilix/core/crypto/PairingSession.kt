package cattivole.veilix.core.crypto

import cattivole.veilix.core.crypto.ContactPairing.Message
import cattivole.veilix.core.crypto.ContactPairing.Role
import cattivole.veilix.core.stego.ContactKeys

/**
 * One phone's side of an exchange, from the first QR code to the shared keys.
 * Lives in memory only; [discard] ends it and wipes what it holds.
 *
 * @param clock milliseconds that never jump back
 */
class PairingSession(
    private val clock: () -> Long,
    private val newKey: () -> EphemeralKey = P256::generate
) {
    enum class Phase {
        /** Showing an offer, or scanning someone else's. */
        OFFERING,
        /** Showing an answer; the other phone has yet to scan it. */
        ANSWERED,
        /** Scanned the answer, nothing more to show. */
        COMPLETE,
        DISCARDED
    }

    enum class Problem {
        FOREIGN, NEWER, OWN,
        /** An answer to an offer that isn't shown now: someone else's or expired. */
        OTHER_OFFER,
        /** Each phone scanned the other's offer, so neither can go on. */
        BOTH_ANSWERED
    }

    var phase = Phase.OFFERING
        private set

    /** Text of the QR code to show, or null once there's nothing to show. */
    var qrText: String? = null
        private set

    var keys: ContactKeys? = null
        private set

    /** Input of [ContactPairing.code]. */
    var transcript: ByteArray? = null
        private set

    private var ownKey: EphemeralKey? = null
    private var offer = ByteArray(0)
    private var answer: ByteArray? = null
    private var offeredAt = 0L

    init {
        startOffer()
    }

    /** Until the offer runs out; null when no offer is shown. */
    @Synchronized
    fun millisUntilExpiry(): Long? =
        if (phase == Phase.OFFERING) (offeredAt + OFFER_LIFETIME_MS - clock()).coerceAtLeast(0) else null

    /** Replaces an offer that ran out with one on a new key. True if it did. */
    @Synchronized
    fun refreshIfExpired(): Boolean {
        if (phase != Phase.OFFERING || !isOfferExpired()) return false
        startOffer()
        return true
    }

    /** Takes a scanned code. Null means it moved the exchange forward. */
    @Synchronized
    fun accept(text: String): Problem? {
        if (phase == Phase.COMPLETE || phase == Phase.DISCARDED) return Problem.OTHER_OFFER
        return when (val message = ContactPairing.parse(text)) {
            Message.Foreign -> Problem.FOREIGN
            Message.Newer -> Problem.NEWER
            is Message.Offer -> acceptOffer(message)
            is Message.Answer -> acceptAnswer(message)
        }
    }

    @Synchronized
    fun discard() {
        clearExchange()
        qrText = null
        phase = Phase.DISCARDED
    }

    private fun acceptOffer(message: Message.Offer): Problem? {
        if (message.bytes.contentEquals(offer)) return Problem.OWN
        // A new pair for every scan, so no key ever serves two exchanges.
        val own = newKey()
        val reply = ContactPairing.answer(message.bytes, own.publicPoint)
        clearExchange()
        derive(own, message.publicPoint, ContactPairing.transcript(message.bytes, reply), Role.RESPONDER)
        answer = reply
        qrText = ContactPairing.qrText(reply)
        phase = Phase.ANSWERED
        return null
    }

    private fun acceptAnswer(message: Message.Answer): Problem? {
        if (answer?.contentEquals(message.bytes) == true) return Problem.OWN
        val isForOwnOffer = message.offerId.contentEquals(ContactPairing.offerId(offer))
        if (phase == Phase.ANSWERED) {
            if (!isForOwnOffer) return Problem.OTHER_OFFER
            startOffer()
            return Problem.BOTH_ANSWERED
        }
        if (isOfferExpired()) {
            // Too late even if it matches: the lifetime is what limits the
            // time to look for a colliding code.
            startOffer()
            return Problem.OTHER_OFFER
        }
        val own = ownKey
        if (!isForOwnOffer || own == null) return Problem.OTHER_OFFER
        val transcript = ContactPairing.transcript(offer, message.bytes)
        clearExchange()
        derive(own, message.publicPoint, transcript, Role.INITIATOR)
        qrText = null
        phase = Phase.COMPLETE
        return null
    }

    private fun derive(own: EphemeralKey, peerPoint: ByteArray, transcript: ByteArray, role: Role) {
        val shared = own.sharedSecret(peerPoint)
        keys = ContactPairing.deriveKeys(shared, transcript, role)
        shared.fill(0)
        this.transcript = transcript
    }

    private fun startOffer() {
        clearExchange()
        val key = newKey()
        ownKey = key
        offer = ContactPairing.offer(key.publicPoint)
        offeredAt = clock()
        qrText = ContactPairing.qrText(offer)
        phase = Phase.OFFERING
    }

    /**
     * The private key object can only be dropped: Java has no reliable way to
     * wipe it. [offer] stays, it is public and tells apart later scans.
     */
    private fun clearExchange() {
        ownKey = null
        answer = null
        keys?.wipe()
        keys = null
        transcript = null
    }

    private fun isOfferExpired() = clock() - offeredAt >= OFFER_LIFETIME_MS

    companion object {
        const val OFFER_LIFETIME_MS = 5 * 60 * 1000L
    }
}
