package dev.geode.data

import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * #1570: a template link's offer is read before the library's first refresh at a cold start, so it could say "add"
 * for a link that replaces a saved template. Whatever the offer said, the write itself now refuses a replace the
 * user was not asked about.
 */
class TemplateReplaceConfirmTest {
    @Test
    fun `an import offered as an add never replaces a saved template`() {
        assertNotNull(TemplateRepository.unconfirmedReplace("Night drive", allowReplace = false))
    }

    @Test
    fun `a confirmed replace and a plain add go through`() {
        assertNull(TemplateRepository.unconfirmedReplace("Night drive", allowReplace = true))
        assertNull(TemplateRepository.unconfirmedReplace(null, allowReplace = false))
    }
}
