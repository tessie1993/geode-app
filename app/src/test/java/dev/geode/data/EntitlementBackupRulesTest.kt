package dev.geode.data

import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The Pro purchase cache must not ride in a backup or a phone-to-phone copy: either can land under
 * another Play account. Both rule files name this test.
 */
class EntitlementBackupRulesTest {
    private val proFile = "${GeodePrefsFiles.PRO}.xml"

    private fun xml(name: String): Element {
        val file = listOf(File("src/main/res/xml/$name"), File("app/src/main/res/xml/$name")).first { it.isFile }
        return DocumentBuilderFactory
            .newInstance()
            .newDocumentBuilder()
            .parse(file)
            .documentElement
    }

    private fun Element.excludesPro(): Boolean {
        val nodes = getElementsByTagName("exclude")
        return (0 until nodes.length)
            .map { nodes.item(it) as Element }
            .any { it.getAttribute("domain") == "sharedpref" && it.getAttribute("path") == proFile }
    }

    private fun Element.child(tag: String): Element = getElementsByTagName(tag).item(0) as Element

    @Test
    fun autoBackupLeavesOutThePurchase() {
        assertTrue(xml("backup_rules.xml").excludesPro())
    }

    @Test
    fun cloudBackupLeavesOutThePurchase() {
        assertTrue(xml("data_extraction_rules.xml").child("cloud-backup").excludesPro())
    }

    @Test
    fun deviceTransferLeavesOutThePurchase() {
        assertTrue(xml("data_extraction_rules.xml").child("device-transfer").excludesPro())
    }
}
