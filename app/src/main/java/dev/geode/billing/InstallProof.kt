package dev.geode.billing

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import dev.geode.RingLog
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.util.Base64

/**
 * The key that is this installation's identity towards the verification backend, which counts
 * installs per purchase by the keys that proved themselves (backend/README.md, "Client contract").
 */
interface InstallKey {
    /** The public half as DER SubjectPublicKeyInfo, or null when this installation has no key. */
    fun publicKey(): ByteArray?

    /** The DER `SHA256withECDSA` signature of [message], or null when it could not be made. */
    fun sign(message: ByteArray): ByteArray?
}

/** The three `install*` request fields: Base64 with padding, as the backend's pattern wants. */
data class InstallProof(
    val key: String,
    val signedAtMs: Long,
    val signature: String,
) {
    companion object {
        /** What the backend's `installProofMessage` rebuilds and checks the signature over. */
        fun message(
            packageName: String,
            purchaseToken: String,
            signedAtMs: Long,
        ): ByteArray = "install-proof-v1\n$packageName\n$purchaseToken\n$signedAtMs".toByteArray(Charsets.UTF_8)

        /** [key]'s proof for [purchaseToken] at [signedAtMs], or null when it has no key or cannot sign. */
        fun by(
            key: InstallKey,
            packageName: String,
            purchaseToken: String,
            signedAtMs: Long,
        ): InstallProof? {
            val public = key.publicKey() ?: return null
            val signature = key.sign(message(packageName, purchaseToken, signedAtMs)) ?: return null
            val base64 = Base64.getEncoder()
            return InstallProof(base64.encodeToString(public), signedAtMs, base64.encodeToString(signature))
        }
    }
}

/**
 * [InstallKey] on an Android Keystore P-256 key: made on first use, not exportable, and never part
 * of a backup. A Keystore that will not answer gives no proof; the request then goes without one.
 */
object KeystoreInstallKey : InstallKey {
    private const val TAG = "InstallKey"
    private const val STORE = "AndroidKeyStore"
    private const val ALIAS = "geode-install-proof"

    private var warned = false

    override fun publicKey(): ByteArray? = guarded { keys().second }

    override fun sign(message: ByteArray): ByteArray? =
        guarded {
            Signature.getInstance("SHA256withECDSA").run {
                initSign(keys().first)
                update(message)
                sign()
            }
        }

    private fun <T> guarded(block: () -> T): T? =
        runCatching(block)
            .onFailure {
                if (!warned) RingLog.note(TAG, "no install key: ${it.javaClass.simpleName}")
                warned = true
            }.getOrNull()

    @Synchronized
    private fun keys(): Pair<PrivateKey, ByteArray> {
        val store = KeyStore.getInstance(STORE).apply { load(null) }
        val private = store.getKey(ALIAS, null) as? PrivateKey
        val public = store.getCertificate(ALIAS)?.publicKey
        if (private != null && public != null) return private to public.encoded
        val spec =
            KeyGenParameterSpec
                .Builder(ALIAS, KeyProperties.PURPOSE_SIGN)
                .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                .setDigests(KeyProperties.DIGEST_SHA256)
                .build()
        val made = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, STORE).apply { initialize(spec) }.generateKeyPair()
        return made.private to made.public.encoded
    }
}
