package dev.geode.billing

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import dev.geode.RingLog
import java.security.KeyStore
import java.util.Base64
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKey

/**
 * Seals the entitlement cache to this installation. A seal is a MAC of what was cached under a key
 * that never leaves the device, so a cache copied here from somewhere else (a cloud restore, a
 * phone-to-phone transfer, a prefs file from another install) carries a seal this installation
 * cannot reproduce.
 */
fun interface InstallBinding {
    /** The seal for [payload], or null when this installation cannot make one; then nothing counts as sealed. */
    fun seal(payload: String): String?
}

/**
 * [InstallBinding] on an Android Keystore HMAC key: made on first use, not exportable, not part of
 * any backup, and gone with the app's data. Fails closed: a Keystore that will not answer seals
 * nothing, and Pro then waits for Play to list the purchase.
 */
object KeystoreInstallBinding : InstallBinding {
    private val shared = SharedSeal(make = ::make)

    override fun seal(payload: String): String? = shared.seal(payload)

    private const val TAG = "InstallBinding"
    private const val STORE = "AndroidKeyStore"
    private const val ALIAS = "geode-pro-binding"
    private const val MAC = "HmacSHA256"

    private var warned = false

    private fun make(payload: String): String? {
        val made =
            runCatching {
                val mac = Mac.getInstance(MAC).apply { init(key()) }
                Base64.getEncoder().encodeToString(mac.doFinal(payload.toByteArray(Charsets.UTF_8)))
            }
        made.onFailure {
            if (!warned) RingLog.note(TAG, "no install key: ${it.javaClass.simpleName}")
            warned = true
        }
        return made.getOrNull()
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance(STORE).apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_SIGN).build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_HMAC_SHA256, STORE).apply { init(spec) }.generateKey()
    }
}

/**
 * Remembers the last two seals [make] made: [ProSnapshot] reads the cache on playback and export paths, and
 * one Keystore round trip per payload is enough. Two, because taking in a purchase reads the cache as it was and
 * writes the new one, and Play signs a purchase again once it is acknowledged.
 *
 * One thread makes it at a time, so a first read on the main thread that meets the start-up warm-up
 * (`GeodeContainer`) waits for that seal instead of asking the Keystore for a second one; the key, too,
 * is only ever made once. [make] must not wait on another thread that seals.
 *
 * A failure is remembered for [RETRY_AFTER_NS]: on a phone whose Keystore refuses, every read of the cache asked it
 * again, and those reads are on the main thread at each new track.
 */
internal class SharedSeal(
    private val nowNs: () -> Long = System::nanoTime,
    private val make: (payload: String) -> String?,
) : InstallBinding {
    private class Made(
        val payload: String,
        val seal: String?,
        val atNs: Long,
    )

    @Volatile
    private var made: List<Made> = emptyList()

    override fun seal(payload: String): String? = (known(payload) ?: synchronized(this) { known(payload) ?: madeNow(payload) }).seal

    private fun known(payload: String): Made? =
        made.firstOrNull { it.payload == payload && (it.seal != null || nowNs() - it.atNs < RETRY_AFTER_NS) }

    private fun madeNow(payload: String): Made =
        Made(payload, make(payload), nowNs()).also { fresh -> made = (listOf(fresh) + made.filter { it.payload != payload }).take(KEPT) }

    companion object {
        private const val KEPT = 2
        internal const val RETRY_AFTER_NS = 30_000_000_000L
    }
}
