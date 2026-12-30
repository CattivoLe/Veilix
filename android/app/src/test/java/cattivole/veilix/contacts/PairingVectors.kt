package cattivole.veilix.contacts

import cattivole.veilix.core.TestImages
import cattivole.veilix.core.crypto.ContactPairing
import cattivole.veilix.core.crypto.EphemeralKey
import cattivole.veilix.core.stego.ContactKeys
import java.math.BigInteger
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPrivateKeySpec

/** Control values shared with the iOS app (test-vectors/pairing-v1.txt). */
internal object PairingVectors {
    /** `name value` per line, names may have spaces, `#` starts a comment. */
    private val values: Map<String, String> = String(TestImages.resource("pairing-v1.txt")).lines()
        .filter { it.isNotBlank() && !it.startsWith("#") }
        .associate { it.substringBeforeLast(' ') to it.substringAfterLast(' ') }

    private fun value(name: String) = values[name] ?: error("no control value: $name")
    private fun bytes(name: String) = hex(value(name))

    val OFFER_QR = value("offer qr")
    val ANSWER_QR = value("response qr")
    val SHARED = bytes("shared")
    val TRANSCRIPT = bytes("transcript hash")
    val TO_RESPONDER = bytes("initiator-to-responder")
    val TO_INITIATOR = bytes("responder-to-initiator")
    val CODE = value("code")

    val MASTER = bytes("master")
    val META = bytes("meta")
    val BODY = bytes("body")
    val POSITIONS = bytes("positions")

    val offer = ContactPairing.parse(OFFER_QR) as ContactPairing.Message.Offer
    val answer = ContactPairing.parse(ANSWER_QR) as ContactPairing.Message.Answer

    val initiatorKey = EphemeralKey(
        offer.publicPoint, privateKey(value("initiator private"))
    )
    val responderKey = EphemeralKey(
        answer.publicPoint, privateKey(value("responder private"))
    )

    fun initiator() = ContactKeys(send = TO_RESPONDER.copyOf(), receive = TO_INITIATOR.copyOf())
    fun responder() = ContactKeys(send = TO_INITIATOR.copyOf(), receive = TO_RESPONDER.copyOf())

    fun hex(text: String) = ByteArray(text.length / 2) { text.substring(it * 2, it * 2 + 2).toInt(16).toByte() }

    private fun privateKey(scalar: String) = KeyFactory.getInstance("EC").generatePrivate(
        ECPrivateKeySpec(
            BigInteger(scalar, 16),
            AlgorithmParameters.getInstance("EC").apply { init(ECGenParameterSpec("secp256r1")) }
                .getParameterSpec(ECParameterSpec::class.java)
        )
    )
}
