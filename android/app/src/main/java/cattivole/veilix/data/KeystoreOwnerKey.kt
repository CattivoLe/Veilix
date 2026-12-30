package cattivole.veilix.data

import android.app.KeyguardManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.security.keystore.StrongBoxUnavailableException
import android.security.keystore.UserNotAuthenticatedException
import cattivole.veilix.data.OwnerKey.Unwrapped
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * AES-256-GCM key in the Android Keystore that works only for a few seconds
 * after the owner has confirmed who they are.
 *
 * A key confirmed for every single use would be stricter, but the only way to
 * confirm one is `BiometricPrompt`, which needs the USE_BIOMETRIC permission,
 * and Veilix takes no new permissions. The system's own confirmation screen,
 * behind [askOwner], needs none and accepts a face, a finger or the code.
 */
class KeystoreOwnerKey(
    private val context: Context,
    private val askOwner: suspend () -> Boolean
) : OwnerKey {

    private val keyStore: KeyStore by lazy { KeyStore.getInstance(PROVIDER).apply { load(null) } }

    override val isAvailable: Boolean
        get() = context.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true

    override suspend fun confirm(): Boolean = askOwner()

    override suspend fun wrap(secret: ByteArray): ByteArray? {
        val key = withContext(Dispatchers.IO) { createKey() }
        if (!askOwner()) return null
        return withContext(Dispatchers.IO) {
            val cipher = Cipher.getInstance(TRANSFORMATION)
            try {
                cipher.init(Cipher.ENCRYPT_MODE, key)
                cipher.iv + cipher.doFinal(secret)
            } catch (_: UserNotAuthenticatedException) {
                null
            }
        }
    }

    override suspend fun unwrap(wrapped: ByteArray): Unwrapped {
        if (withContext(Dispatchers.IO) { savedKey() } == null) return Unwrapped.Lost
        if (!askOwner()) return Unwrapped.Denied
        return withContext(Dispatchers.IO) {
            val key = savedKey() ?: return@withContext Unwrapped.Lost
            val cipher = Cipher.getInstance(TRANSFORMATION)
            try {
                val nonce = GCMParameterSpec(TAG_BITS, wrapped, 0, NONCE_SIZE)
                cipher.init(Cipher.DECRYPT_MODE, key, nonce)
                Unwrapped.Secret(cipher.doFinal(wrapped, NONCE_SIZE, wrapped.size - NONCE_SIZE))
            } catch (_: KeyPermanentlyInvalidatedException) {
                Unwrapped.Lost
            } catch (_: GeneralSecurityException) {
                // Not confirmed as far as the Keystore is concerned, or a
                // passing failure. Nothing is erased over either.
                Unwrapped.Denied
            }
        }
    }

    override fun delete() = keyStore.deleteEntry(ALIAS)

    private fun savedKey(): SecretKey? = try {
        keyStore.getKey(ALIAS, null) as? SecretKey
    } catch (_: UnrecoverableKeyException) {
        null
    }

    /** In the separate security chip where the phone has one. */
    private fun createKey(): SecretKey {
        val hasStrongBox = context.packageManager.hasSystemFeature(PackageManager.FEATURE_STRONGBOX_KEYSTORE)
        if (hasStrongBox) {
            try {
                return generate(strongBox = true)
            } catch (_: StrongBoxUnavailableException) {
                // Present but can't take this key.
            }
        }
        return generate(strongBox = false)
    }

    private fun generate(strongBox: Boolean): SecretKey {
        val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setUserAuthenticationRequired(true)
            .setIsStrongBoxBacked(strongBox)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            spec.setUserAuthenticationParameters(
                CONFIRMED_FOR_SECONDS,
                KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL
            )
        } else {
            @Suppress("DEPRECATION")
            spec.setUserAuthenticationValidityDurationSeconds(CONFIRMED_FOR_SECONDS)
        }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER)
            .apply { init(spec.build()) }
            .generateKey()
    }

    private companion object {
        const val PROVIDER = "AndroidKeyStore"
        const val ALIAS = "veilix-contacts"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val NONCE_SIZE = 12
        const val TAG_BITS = 128
        const val CONFIRMED_FOR_SECONDS = 10
    }
}
