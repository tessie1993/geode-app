package dev.geode.billing

import dev.geode.data.prefs.RecordingPrefs
import dev.geode.pro.BillingRepository
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The entitlement cache belongs to the installation that wrote it. The signed purchase in it is the
 * same bytes anywhere, so a file restored from a backup, moved from another phone or copied from
 * another install used to be Pro there too, under whatever Play account that phone has. These pin
 * the seal that stops it, and the backup rules that keep the file from travelling at all.
 */
class EntitlementBindingTest {
    private val purchase = SignedPurchase("""{"productId":"${BillingRepository.PRO_PRODUCT_ID}","purchaseToken":"t"}""", "sig")
    private val signedAnything: (String, String) -> Boolean = { _, sig -> sig == purchase.signature }
    private val owned = CachedEntitlement(owned = true, verifiedAtMs = 1_000L, purchase.json, purchase.signature)

    private fun install(name: String) = InstallBinding { "$name:${it.hashCode()}" }

    private val file = RecordingPrefs()
    private val here = PrefsEntitlementStore(file.prefs, install("here"))

    @Test
    fun `a cache this installation saved vouches for Pro`() {
        here.save(owned)
        assertEquals(owned, here.load())
        assertTrue(here.load().vouchesForPro(signedAnything))
    }

    @Test
    fun `the same file on another installation is not Pro until Play lists the purchase there`() {
        here.save(owned)
        val there = PrefsEntitlementStore(file.prefs, install("there"))
        assertFalse(there.load().owned)
        assertFalse(there.load().vouchesForPro(signedAnything))

        there.save(there.load().after(PlayAnswer.NoAnswer, 2_000L))
        assertFalse("Play out of reach confirms nothing", there.load().vouchesForPro(signedAnything))

        there.save(there.load().after(PlayAnswer.FullList(purchase), 3_000L))
        assertTrue(there.load().vouchesForPro(signedAnything))
        assertFalse("and it is the new installation's now", here.load().owned)
    }

    @Test
    fun `a restored cache Play does not confirm is dropped, not kept for later`() {
        here.save(owned)
        val there = PrefsEntitlementStore(file.prefs, install("there"))
        there.save(there.load().after(PlayAnswer.FullList(genuine = null), 2_000L))
        assertEquals("", there.load().purchaseJson)
        assertFalse(here.load().owned)
    }

    @Test
    fun `a seal copied with another purchase does not carry over`() {
        here.save(owned)
        file.values["pro_purchase_json"] = purchase.json.replace("\"t\"", "\"another\"")
        assertFalse(here.load().owned)
    }

    @Test
    fun `an installation that cannot seal vouches for nothing`() {
        val broken = PrefsEntitlementStore(file.prefs, InstallBinding { null })
        broken.save(owned)
        assertFalse(broken.load().owned)
    }

    @Test
    fun `the cache of the version before is taken over on an update and only then`() {
        fun legacyFile() =
            RecordingPrefs().also {
                it.values["pro_owned"] = true
                it.values["pro_purchase_json"] = purchase.json
                it.values["pro_purchase_signature"] = purchase.signature
            }

        val updated = legacyFile()
        assertTrue(PrefsEntitlementStore(updated.prefs, install("here"), adoptUnsealed = true).load().owned)
        assertTrue("sealed from then on", PrefsEntitlementStore(updated.prefs, install("here")).load().owned)
        assertFalse(PrefsEntitlementStore(updated.prefs, install("there"), adoptUnsealed = true).load().owned)

        val restored = legacyFile()
        assertFalse("a fresh install holding one got it from a backup", PrefsEntitlementStore(restored.prefs, install("here")).load().owned)
        assertFalse(
            "and a later update does not change that",
            PrefsEntitlementStore(restored.prefs, install("here"), adoptUnsealed = true).load().owned,
        )
    }

    @Test
    fun `the install id is random, stable and what the backend accepts`() {
        val id = here.installId()
        assertEquals(id, here.installId())
        assertTrue(id, Regex("^[A-Za-z0-9_-]{16,64}$").matches(id))
        assertNotEquals(id, PrefsEntitlementStore(RecordingPrefs().prefs, install("here")).installId())
    }

    private fun xml(name: String): Element {
        val file = listOf(File("src/main/res/xml/$name"), File("app/src/main/res/xml/$name")).first { it.isFile }
        return DocumentBuilderFactory
            .newInstance()
            .newDocumentBuilder()
            .parse(file)
            .documentElement
    }

    private fun Element.leavesOutProPrefs(): Boolean {
        val nodes = getElementsByTagName("exclude")
        return (0 until nodes.length).map { nodes.item(it) as Element }.any {
            it.getAttribute("domain") == "sharedpref" && it.getAttribute("path") == "${PrefsEntitlementStore.PREFS_FILE}.xml"
        }
    }

    @Test
    fun `no backup and no device transfer carries the Pro prefs file`() {
        assertTrue(xml("backup_rules.xml").leavesOutProPrefs())
        val rules = xml("data_extraction_rules.xml")
        for (section in listOf("cloud-backup", "device-transfer")) {
            assertTrue(section, (rules.getElementsByTagName(section).item(0) as Element).leavesOutProPrefs())
        }
    }
}
