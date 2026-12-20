package dev.geode.billing

import java.security.MessageDigest

/** What the verification backend said about one purchase token (backend/README.md, "Client contract"). */
enum class ServerAnswer {
    /** `200` with `entitled: true`. */
    ENTITLED,

    /** `200` with `state: "refunded"`: the only answer that takes Pro away. */
    REFUNDED,

    /** `200` otherwise (pending, not this product, over the install cap): grants nothing, revokes nothing. */
    NOT_ENTITLED,

    /** Any error, a timeout, no network: says nothing, and the cached entitlement stands. */
    NO_ANSWER,
}

/**
 * The optional second opinion on a purchase Play handed over: the `verifyPurchase` function in
 * `backend/`, which asks Google Play's servers and so also learns of a refund that Play's list on
 * the device has not caught up with.
 *
 * The contract's reading side lives here: what each answer may change. [HttpServerVerifier] makes
 * the request, and only in a build given the function's URL (`VERIFY_URL`); without one, the
 * default, nothing is sent.
 *
 * It cannot stop a modified copy of the app from ignoring every check made on the device,
 * this one included; nothing that runs on the user's phone can.
 */
fun interface ServerVerifier {
    suspend fun check(purchaseToken: String): ServerAnswer

    companion object {
        /** How a purchase token is remembered ([CachedEntitlement.refundedToken]): never the token itself. */
        fun tokenHash(purchaseToken: String): String =
            MessageDigest
                .getInstance("SHA-256")
                .digest(purchaseToken.toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it) }

        private const val HTTP_OK = 200
        private val STATE = Regex(""""state"\s*:\s*"([a-z]+)"""")
        private val ENTITLED = Regex(""""entitled"\s*:\s*true""")

        /** The contract's reading of an HTTP [status] and [body]. */
        fun answerOf(
            status: Int,
            body: String,
        ): ServerAnswer =
            when {
                status != HTTP_OK -> ServerAnswer.NO_ANSWER
                STATE.find(body)?.groupValues?.get(1) == "refunded" -> ServerAnswer.REFUNDED
                ENTITLED.containsMatchIn(body) -> ServerAnswer.ENTITLED
                STATE.containsMatchIn(body) -> ServerAnswer.NOT_ENTITLED
                // A 200 that is not the contract's answer (a captive portal's page) says nothing.
                else -> ServerAnswer.NO_ANSWER
            }
    }
}
