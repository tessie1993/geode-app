package dev.geode.billing

import android.content.Context
import android.content.SharedPreferences
import dev.geode.data.GeodePrefsFiles
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys
import dev.geode.geodeContainer
import dev.geode.pro.BillingRepository
import java.security.MessageDigest

/**
 * The last entitlement Play confirmed, kept so Pro survives a slow, missing or offline Play Store.
 *
 * Pro is a one-time purchase, so once Play has handed over a purchase whose signature checks out,
 * the cache keeps vouching for it with no expiry. It used to lapse 30 days after the last
 * confirmation, which locked Pro for buyers who were simply
 * offline (a trip, a tablet that never sees Wi-Fi) and so punished exactly the people who paid.
 *
 * What keeps that from being a hole is [purchaseJson] and [signature]: the purchase as Play signed
 * it. [vouchesForPro] re-checks them against the licence key every time the cache is read, by the
 * same rule as the live check, so a hand-edited prefs file saying `owned` is worth nothing when a
 * key is configured. Pro is taken away only by Play itself: see [after].
 *
 * The signed purchase is the same bytes on every device, so on its own it would also vouch on an
 * install it was copied or restored to, under another Play account. [PrefsEntitlementStore] therefore
 * seals what it saves to this installation ([InstallBinding]) and reads anything else as not owned
 * until Play lists the purchase here.
 */
data class CachedEntitlement(
    val owned: Boolean,
    val verifiedAtMs: Long,
    /** The purchase's `originalJson` as Play signed it; empty in a cache written before it was kept. */
    val purchaseJson: String = "",
    val signature: String = "",
    /** When Play first listed this account's purchases without Pro while the cache held it; 0 while Play agrees. See [after]. */
    val missingSinceMs: Long = 0L,
    /** The wall clock at the last list without Pro, so a clock moved back is seen as one; 0 while Play agrees. */
    val missingSeenMs: Long = 0L,
    /** SHA-256 of a purchase token the verification backend reported refunded ([ServerVerifier]); it grants nothing. */
    val refundedToken: String = "",
) {
    /**
     * Whether the cache alone vouches for Pro, with [isGenuine] the licence-key check
     * ([PurchaseVerifier.isGenuine], which refuses everything when a real-billing build has no usable key).
     *
     * Nothing but the signed purchase counts. A cache holding `owned` without one used to get a
     * month from [verifiedAtMs]; that was Pro with no signature for anyone who wrote the two prefs,
     * and for good with a date in the future, so it is gone. Such a cache is not Pro until Play
     * answers with the purchase.
     *
     * The signature only says Play signed [purchaseJson] for this app, and Play signs a pending
     * payment and any other product the same way, so what it signed must also be a completed Pro
     * purchase ([SignedPurchase.isCompletedPro]).
     */
    fun vouchesForPro(isGenuine: (signedData: String, signature: String) -> Boolean): Boolean =
        owned && isGenuine(purchaseJson, signature) && SignedPurchase.isCompletedPro(purchaseJson)

    /**
     * The cache after [answer] from Play at [nowMs]. Only [PlayAnswer.FullList] (a successful
     * purchase query, which lists everything this account holds) may revoke: a refund or a revoked
     * order shows up as the product missing from it, or present but not PURCHASED.
     * [PlayAnswer.NoAnswer] (an error, Play unreachable, no connection) and [PlayAnswer.Update] (a
     * purchase-flow callback, which carries only what changed) never take Pro away.
     *
     * One list without Pro is not yet a refund: Play answers from its own cache, which is empty
     * after its data is cleared or right after signing in, and says OK all the same. So the first
     * such list only starts [missingSinceMs], and Pro goes when a list at least [REVOKE_GRACE_MS]
     * later still lacks it. A list with the purchase in between clears the mark.
     *
     * The wait is the wall clock's, which the user can set. A clock moved back takes the mark back
     * with it, so the time already waited still counts and only time the clock really ran is added:
     * rolling it back before each start no longer starts the day again.
     */
    fun after(
        answer: PlayAnswer,
        nowMs: Long,
    ): CachedEntitlement =
        when (answer) {
            PlayAnswer.NoAnswer -> this
            is PlayAnswer.Update -> answer.genuine?.let { owning(it, nowMs) } ?: this
            is PlayAnswer.FullList -> answer.genuine?.let { owning(it, nowMs) } ?: missing(nowMs)
        }

    private fun missing(nowMs: Long): CachedEntitlement =
        when {
            !owned -> revoked(nowMs)
            missingSinceMs <= 0L -> copy(missingSinceMs = nowMs, missingSeenMs = nowMs)
            else -> {
                val seen = maxOf(missingSeenMs, missingSinceMs)
                val since = if (nowMs < seen) (missingSinceMs - (seen - nowMs)).coerceAtLeast(1L) else missingSinceMs
                if (nowMs - since >= REVOKE_GRACE_MS) revoked(nowMs) else copy(missingSinceMs = since, missingSeenMs = nowMs)
            }
        }

    private fun revoked(nowMs: Long): CachedEntitlement =
        CachedEntitlement(owned = false, verifiedAtMs = nowMs, refundedToken = refundedToken)

    /**
     * The cache after the verification backend's [answer] about [purchaseToken]. Only
     * [ServerAnswer.REFUNDED] takes Pro away, and the token is then remembered ([refuses]): Play's
     * list on the device can go on naming a refunded purchase for a while, and its signature still
     * checks out. A later [ServerAnswer.ENTITLED] for the same token forgets it again. Every other
     * answer, an error above all, leaves the cache as it is.
     */
    fun after(
        answer: ServerAnswer,
        purchaseToken: String,
        nowMs: Long,
    ): CachedEntitlement {
        val hash = ServerVerifier.tokenHash(purchaseToken)
        return when (answer) {
            ServerAnswer.REFUNDED ->
                // Pro held through another purchase (bought again since) is not this refund's to take.
                if (owned && purchaseToken !in purchaseJson) copy(refundedToken = hash) else revoked(nowMs).copy(refundedToken = hash)
            ServerAnswer.ENTITLED -> if (refundedToken == hash) copy(refundedToken = "") else this
            ServerAnswer.NOT_ENTITLED, ServerAnswer.NO_ANSWER -> this
        }
    }

    /** Whether [purchaseToken] is the one the backend reported refunded, which grants nothing however Play lists it. */
    fun refuses(purchaseToken: String): Boolean = refundedToken.isNotEmpty() && refundedToken == ServerVerifier.tokenHash(purchaseToken)

    private fun owning(
        purchase: SignedPurchase,
        nowMs: Long,
    ): CachedEntitlement = CachedEntitlement(owned = true, verifiedAtMs = nowMs, purchase.json, purchase.signature)

    companion object {
        val NONE: CachedEntitlement = CachedEntitlement(owned = false, verifiedAtMs = 0L)

        /** How long Play's list must go on lacking a cached Pro purchase before the cache gives it up. */
        const val REVOKE_GRACE_MS: Long = 24L * 60L * 60L * 1000L
    }
}

/** A completed Pro purchase whose signature already passed [PurchaseVerifier], as Play signed it. */
data class SignedPurchase(
    val json: String,
    val signature: String,
) {
    companion object {
        private val PRODUCT_ID = Regex(""""productId"\s*:\s*"([^"]*)"""")
        private val PRODUCT_IDS = Regex(""""productIds"\s*:\s*\[([^\]]*)]""")
        private val TOKEN = Regex(""""purchaseToken"\s*:\s*"([^"]*)"""")
        private val STATE = Regex(""""purchaseState"\s*:\s*(\d+)""")

        // Play's purchaseState inside the signed JSON; the library reads every other value as purchased.
        private const val STATE_PENDING = "4"

        /** The purchase token in [json], or null when it names none (the fake's cache holds no purchase). */
        fun purchaseTokenOf(json: String): String? = TOKEN.find(json)?.groupValues?.get(1)

        /**
         * Whether [json], a purchase as Play signed it, is Pro paid for: it names
         * [BillingRepository.PRO_PRODUCT_ID] and is not a pending payment. Only an empty [json]
         * passes without naming it: the fake's unsigned cache, which only a fake-billing build's
         * verifier accepts (a keyed one refuses empty data). Read by pattern, not `org.json`, which
         * is a stub in JVM tests; a quote inside a JSON string is escaped, so a value cannot pass
         * for a field.
         */
        fun isCompletedPro(
            json: String,
            productId: String = BillingRepository.PRO_PRODUCT_ID,
        ): Boolean {
            if (json.isEmpty()) return true
            if (STATE.find(json)?.groupValues?.get(1) == STATE_PENDING) return false
            val single = PRODUCT_ID.find(json)?.groupValues?.get(1)
            val listed = PRODUCT_IDS.find(json)?.groupValues?.get(1)
            return single == productId || listed?.contains("\"$productId\"") == true
        }
    }
}

/** What one exchange with Play said about the Pro purchase; see [CachedEntitlement.after]. */
sealed interface PlayAnswer {
    /** The connection or the query failed: says nothing about ownership. */
    data object NoAnswer : PlayAnswer

    /** `onPurchasesUpdated`: only the purchases that changed. [genuine] is null when none is a genuine Pro. */
    data class Update(
        val genuine: SignedPurchase?,
    ) : PlayAnswer

    /** A successful `queryPurchasesAsync`: everything Play holds. [genuine] null means Pro is not owned. */
    data class FullList(
        val genuine: SignedPurchase?,
    ) : PlayAnswer
}

/** Storage for [CachedEntitlement]; an interface so the fake and tests can keep it in memory. */
interface EntitlementStore {
    fun load(): CachedEntitlement

    fun save(entitlement: CachedEntitlement)

    /** Makes what [save] will need for [purchase], which can be slow: called off the main thread, before it. */
    fun prepare(purchase: SignedPurchase) = Unit
}

class InMemoryEntitlementStore(
    private var value: CachedEntitlement = CachedEntitlement.NONE,
) : EntitlementStore {
    override fun load(): CachedEntitlement = value

    override fun save(entitlement: CachedEntitlement) {
        value = entitlement
    }
}

/**
 * The grant this process saved while the Keystore would not seal it, null when there is none.
 *
 * Without it the two readers of the cache disagreed on such a phone: Play confirmed the purchase and
 * the app said Pro, while [ProSnapshot] read the unsealed record back as not owned, so a buyer was
 * refused Cast and the auto-director for good. It lives in memory only and holds what
 * [PrefsEntitlementStore.save] was given, so nothing found on disk is ever believed for lack of a
 * seal: after a restart Play has to list the purchase again. Every save replaces it, a refund's too.
 */
class UnsealedGrant {
    @Volatile
    internal var saved: CachedEntitlement? = null
}

/**
 * The on-device cache, in its own small prefs file. Reads are synchronous on purpose: the
 * Cast, an export and the auto-director feed run outside the UI and its injection graph and must know at once
 * what is unlocked (see [ProSnapshot]).
 */
class PrefsEntitlementStore(
    private val prefs: SharedPreferences,
    private val binding: InstallBinding = KeystoreInstallBinding,
    /**
     * Whether an owned cache with no seal at all may be sealed here: only the first read after an
     * update from a version that wrote none ([of]). Anywhere else such a cache was put there.
     */
    private val adoptUnsealed: Boolean = false,
    /** Where a grant this installation could not seal is remembered; the app's stores share one ([of]), null remembers none. */
    private val unsealed: UnsealedGrant? = null,
) : EntitlementStore {
    /**
     * The cache, owned only while its seal is this installation's. One restored from a backup, moved
     * from another phone or copied into the file reads as not owned, so it grants nothing until Play
     * lists the purchase for the account signed in here.
     *
     * The one exception is the very record this process saved and could not seal ([UnsealedGrant]).
     */
    override fun load(): CachedEntitlement {
        val stored = stored()
        val vouchedFor = !stored.owned || stored == unsealed?.saved || sealedHere(stored)
        return if (vouchedFor) stored else stored.copy(owned = false)
    }

    /**
     * Makes the seal the next [load] compares with, off the main thread, so a buyer's start does not
     * wait on the Keystore there. Decides and writes nothing; without an owned cache it does nothing.
     */
    fun warmSeal() {
        val stored = stored()
        if (stored.owned) binding.seal(stored.sealPayload())
    }

    /** The file as it is, whoever wrote it: [load] says what it is worth. */
    private fun stored(): CachedEntitlement =
        CachedEntitlement(
            owned = prefs.getBoolean(KEY_OWNED, false),
            verifiedAtMs = prefs.getLong(KEY_VERIFIED_AT, 0L),
            purchaseJson = prefs.getString(KEY_PURCHASE_JSON, null).orEmpty(),
            signature = prefs.getString(KEY_SIGNATURE, null).orEmpty(),
            missingSinceMs = prefs.getLong(KEY_MISSING_SINCE, 0L),
            missingSeenMs = prefs.getLong(KEY_MISSING_SEEN, 0L),
            refundedToken = prefs.getString(KEY_REFUNDED_TOKEN, null).orEmpty(),
        )

    private fun sealedHere(stored: CachedEntitlement): Boolean {
        val expected = binding.seal(stored.sealPayload())
        if (prefs.contains(KEY_BINDING)) {
            val seal = prefs.getString(KEY_BINDING, null).orEmpty()
            return expected != null && seal.isNotEmpty() && MessageDigest.isEqual(seal.toByteArray(), expected.toByteArray())
        }
        // No seal was ever written: settle it once, so a later update cannot adopt what was refused here.
        val adopted = adoptUnsealed && expected != null
        prefs.edit().putString(KEY_BINDING, if (adopted) expected else "").apply()
        return adopted
    }

    override fun prepare(purchase: SignedPurchase) {
        binding.seal(sealPayload(purchase.json, purchase.signature))
    }

    override fun save(entitlement: CachedEntitlement) {
        val seal = if (entitlement.owned) binding.seal(entitlement.sealPayload()).orEmpty() else ""
        // Before the file: a reader on another thread never finds a revoked record still remembered.
        unsealed?.saved = entitlement.takeIf { it.owned && seal.isEmpty() }
        prefs
            .edit()
            .putBoolean(KEY_OWNED, entitlement.owned)
            .putLong(KEY_VERIFIED_AT, entitlement.verifiedAtMs)
            .putString(KEY_PURCHASE_JSON, entitlement.purchaseJson)
            .putString(KEY_SIGNATURE, entitlement.signature)
            .putLong(KEY_MISSING_SINCE, entitlement.missingSinceMs)
            .putLong(KEY_MISSING_SEEN, entitlement.missingSeenMs)
            .putString(KEY_REFUNDED_TOKEN, entitlement.refundedToken)
            .putString(KEY_BINDING, seal)
            .apply()
    }

    private fun CachedEntitlement.sealPayload(): String = sealPayload(purchaseJson, signature)

    private fun sealPayload(
        json: String,
        signature: String,
    ): String = "$json\n$signature"

    companion object {
        const val PREFS_FILE: String = GeodePrefsFiles.PRO
        private const val KEY_OWNED = "pro_owned"
        private const val KEY_VERIFIED_AT = "pro_verified_at"
        private const val KEY_PURCHASE_JSON = "pro_purchase_json"
        private const val KEY_SIGNATURE = "pro_purchase_signature"
        private const val KEY_MISSING_SINCE = "pro_missing_since"
        private const val KEY_MISSING_SEEN = "pro_missing_seen"
        private const val KEY_REFUNDED_TOKEN = "pro_refunded_token"
        private const val KEY_BINDING = "pro_binding"

        internal val PREF_KEYS =
            prefKeys(PREFS_FILE) {
                cache(PrefType.BOOLEAN, KEY_OWNED)
                cache(PrefType.LONG, KEY_VERIFIED_AT, KEY_MISSING_SINCE, KEY_MISSING_SEEN)
                cache(PrefType.STRING, KEY_PURCHASE_JSON, KEY_SIGNATURE, KEY_REFUNDED_TOKEN, KEY_BINDING)
            }

        /** One for the process: billing's store and every [ProSnapshot] must agree about an unsealed grant. */
        private val unsealedHere = UnsealedGrant()

        fun open(context: Context): SharedPreferences = context.geodeContainer.prefsFiles.pro

        /** The app's store: sealed to this installation, taking over the unsealed cache of the version before on an update. */
        fun of(context: Context): PrefsEntitlementStore =
            PrefsEntitlementStore(open(context), KeystoreInstallBinding, adoptUnsealed = wasUpdated(context), unsealed = unsealedHere)

        /**
         * Whether this installation has been updated since it was installed. A fresh install, which is
         * where a restored or transferred file lands, has one time for both.
         */
        private fun wasUpdated(context: Context): Boolean =
            runCatching {
                val info = context.packageManager.getPackageInfo(context.packageName, 0)
                info.lastUpdateTime > info.firstInstallTime
            }.getOrDefault(false)
    }
}
