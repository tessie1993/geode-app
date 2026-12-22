package dev.geode.account

import dev.geode.BuildConfig

/**
 * The Firebase project and backend a build signs in against (backend/README.md, "Sign-in"). None of
 * it is secret: these are the client identifiers every Firebase app ships.
 */
data class AccountConfig(
    val apiKey: String,
    val appId: String,
    val projectId: String,
    /** The OAuth client of type *Web application*, which is who Google issues the ID token to. */
    val webClientId: String,
    /** The deployed `account` function. */
    val accountUrl: String,
) {
    /** Whether every value is there; app/build.gradle.kts refuses a build given only some of them. */
    val isComplete: Boolean
        get() = listOf(apiKey, appId, projectId, webClientId).none { it.isEmpty() } && accountUrl.startsWith("https://")

    companion object {
        /** This build's settings, or null, the default: such a build offers no sign-in and starts no Firebase. */
        fun forBuild(): AccountConfig? =
            AccountConfig(
                apiKey = BuildConfig.FIREBASE_API_KEY,
                appId = BuildConfig.FIREBASE_APP_ID,
                projectId = BuildConfig.FIREBASE_PROJECT_ID,
                webClientId = BuildConfig.GOOGLE_WEB_CLIENT_ID,
                accountUrl = BuildConfig.ACCOUNT_URL,
            ).takeIf { it.isComplete }
    }
}
