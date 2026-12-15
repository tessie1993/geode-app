package dev.geode

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * What the manifest lets other apps reach, read from the source manifests: which components are
 * exported, what guards the content provider, the network policy and the backup rules.
 */
class ManifestSecurityTest {
    private val android = "http://schemas.android.com/apk/res/android"

    private fun parse(path: String): Element =
        DocumentBuilderFactory
            .newInstance()
            .apply { isNamespaceAware = true }
            .newDocumentBuilder()
            .parse(File(path))
            .documentElement

    private val manifest = parse("src/main/AndroidManifest.xml")

    private fun Element.all(tag: String): List<Element> =
        getElementsByTagName(tag).let { list -> (0 until list.length).map { list.item(it) as Element } }

    private fun Element.attr(name: String): String = getAttributeNS(android, name)

    private val components = listOf("activity", "service", "receiver", "provider").flatMap { manifest.all(it) }

    /** Each one is driven by another process; a component added to this list needs that reason too. */
    @Test
    fun onlyTheComponentsOtherProcessesDriveAreExported() {
        val exported = components.filter { it.attr("exported") == "true" }.map { it.attr("name") }.toSet()
        assertEquals(
            setOf(
                ".ui.GeodeGameActivity",
                ".playback.PlaybackService",
                ".playback.ResumeButtonReceiver",
                ".tile.PlaybackTileService",
                ".tile.TileLongPressActivity",
            ),
            exported,
        )
        val tile = components.single { it.attr("name") == ".tile.PlaybackTileService" }
        assertEquals("android.permission.BIND_QUICK_SETTINGS_TILE", tile.attr("permission"))
    }

    /** An intent filter without android:exported is a build error from API 31; this keeps the answer explicit. */
    @Test
    fun everyComponentWithAnIntentFilterSaysWhetherItIsExported() {
        components.filter { it.all("intent-filter").isNotEmpty() }.forEach {
            assertTrue(it.attr("name"), it.attr("exported") in setOf("true", "false"))
        }
    }

    /** #1543: an activity cannot identify the sender, so voice search goes through the session only. */
    @Test
    fun noActivityTakesAVoiceSearch() {
        val actions = manifest.all("activity").flatMap { it.all("action") }.map { it.attr("name") }
        assertFalse("android.media.action.MEDIA_PLAY_FROM_SEARCH" in actions)
    }

    @Test
    fun everyProviderIsUnexportedBehindASignaturePermission() {
        val signature =
            manifest
                .all("permission")
                .filter { it.attr("protectionLevel") == "signature" }
                .map { it.attr("name") }
                .toSet()
        val providers = manifest.all("provider")
        assertTrue(providers.isNotEmpty())
        providers.forEach { provider ->
            assertEquals("false", provider.attr("exported"))
            assertTrue(provider.attr("readPermission") in signature)
            assertTrue(provider.attr("writePermission") in signature)
        }
    }

    @Test
    fun bothManifestsNameTheNetworkPolicy() {
        listOf(manifest, parse("src/sideload/AndroidManifest.xml")).forEach {
            assertEquals("@xml/network_security_config", it.all("application").single().attr("networkSecurityConfig"))
        }
    }

    @Test
    fun theNetworkPolicyIsTlsWithSystemAuthoritiesOnly() {
        val config = parse("src/main/res/xml/network_security_config.xml")
        assertEquals("false", config.all("base-config").single().getAttribute("cleartextTrafficPermitted"))
        assertEquals(listOf("system"), config.all("certificates").map { it.getAttribute("src") })
        assertEquals(0, config.all("domain-config").size + config.all("debug-overrides").size)
    }

    /** Backup stays on only with both rule sets attached (Android 11 and below, and 12+). */
    @Test
    fun backupIsHeldToTheRulesFiles() {
        val application = manifest.all("application").single()
        assertEquals("true", application.attr("allowBackup"))
        assertEquals("@xml/backup_rules", application.attr("fullBackupContent"))
        assertEquals("@xml/data_extraction_rules", application.attr("dataExtractionRules"))
    }
}
