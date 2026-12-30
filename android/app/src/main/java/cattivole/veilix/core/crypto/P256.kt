package cattivole.veilix.core.crypto

import java.math.BigInteger
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.interfaces.ECPublicKey
import java.security.spec.ECFieldFp
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import javax.crypto.KeyAgreement

/** One side's one-time key for an exchange. */
class EphemeralKey(val publicPoint: ByteArray, private val privateKey: PrivateKey) {
    /**
     * ECDH: the X coordinate of the shared point. [peerPoint] must have passed
     * [P256.isOnCurve].
     */
    fun sharedSecret(peerPoint: ByteArray): ByteArray {
        val agreement = KeyAgreement.getInstance("ECDH")
        agreement.init(privateKey)
        agreement.doPhase(P256.publicKey(peerPoint), true)
        val secret = agreement.generateSecret()
        if (secret.size == P256.FIELD_SIZE) return secret
        // Providers should pad to the field size; a short X would otherwise
        // give the two phones different keys once in 256 exchanges.
        return P256.toField(BigInteger(1, secret)).also { secret.fill(0) }
    }
}

/** P-256 points as they travel in a QR code: `04 || X || Y`, 65 bytes. */
object P256 {
    const val FIELD_SIZE = 32
    const val POINT_SIZE = 1 + 2 * FIELD_SIZE
    private const val UNCOMPRESSED: Byte = 4

    private val parameters: ECParameterSpec by lazy {
        AlgorithmParameters.getInstance("EC")
            .apply { init(ECGenParameterSpec("secp256r1")) }
            .getParameterSpec(ECParameterSpec::class.java)
    }

    fun generate(): EphemeralKey {
        val pair = KeyPairGenerator.getInstance("EC")
            .apply { initialize(ECGenParameterSpec("secp256r1")) }
            .generateKeyPair()
        val point = (pair.public as ECPublicKey).w
        val encoded = byteArrayOf(UNCOMPRESSED) + toField(point.affineX) + toField(point.affineY)
        return EphemeralKey(encoded, pair.private)
    }

    /**
     * Checked by hand rather than left to the provider: a point off the curve
     * can leak the private key, and providers differ in what they verify. The
     * curve has cofactor 1, so any point on it is a valid key.
     */
    fun isOnCurve(point: ByteArray): Boolean {
        if (point.size != POINT_SIZE || point[0] != UNCOMPRESSED) return false
        val curve = parameters.curve
        val p = (curve.field as ECFieldFp).p
        val x = coordinate(point, 0)
        val y = coordinate(point, 1)
        if (x >= p || y >= p) return false
        val right = x.multiply(x).add(curve.a).multiply(x).add(curve.b).mod(p)
        return y.multiply(y).mod(p) == right
    }

    internal fun publicKey(point: ByteArray) = KeyFactory.getInstance("EC").generatePublic(
        ECPublicKeySpec(ECPoint(coordinate(point, 0), coordinate(point, 1)), parameters)
    )

    private fun coordinate(point: ByteArray, index: Int): BigInteger {
        val from = 1 + index * FIELD_SIZE
        return BigInteger(1, point.copyOfRange(from, from + FIELD_SIZE))
    }

    /** Fixed 32 bytes, big-endian. */
    internal fun toField(value: BigInteger): ByteArray {
        val bytes = value.toByteArray()   // may carry a sign byte or be short
        val out = ByteArray(FIELD_SIZE)
        val count = minOf(bytes.size, FIELD_SIZE)
        System.arraycopy(bytes, bytes.size - count, out, FIELD_SIZE - count, count)
        return out
    }
}
