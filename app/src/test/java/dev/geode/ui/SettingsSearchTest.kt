package dev.geode.ui

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Settings' search: every row can be found, by what is written on it, and is said to be where it is. */
@RunWith(RobolectricTestRunner::class)
class SettingsSearchTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val settings = everySetting { context.getString(it) }

    @Test
    fun everyRowCanBeFoundByItsOwnName() {
        assertEquals(SettingsRowKey.entries.toSet(), settings.map { it.row }.toSet())
        for (setting in settings) {
            assertTrue("${setting.row} has a bare name: '${setting.title}'", setting.title.isNotBlank() && '%' !in setting.title)
            assertTrue("'${setting.title}' finds ${setting.row}", setting in settings.matching(setting.title))
        }
    }

    @Test
    fun aRowIsFoundOnTheTabAndSectionThatDrawIt() {
        val corners = settings.matching("corner style").first()
        assertEquals(SettingsGroupKey.LOOK, corners.group)
        assertEquals(SettingsSectionKey.LOOK_LAYOUT, corners.section)
        assertEquals("Appearance › Layout", corners.place)

        val crossfade = settings.matching("Crossfade").first()
        assertEquals("Crossfade", crossfade.title)
        assertEquals(null, crossfade.section)
        assertEquals("Playback", crossfade.place)
    }

    @Test
    fun wordsMatchInAnyOrderAndCaseAndTheNameComesFirst() {
        assertEquals(SettingsRowKey.LOOK_TEXT, settings.matching("SIZE text").first().row)
        // "Battery" is only in a description.
        assertTrue(settings.matching("battery").any { it.row == SettingsRowKey.PERFORMANCE_DETAILS })
        assertEquals(settings.matching("accent color"), settings.matching("accent colour"))
    }

    @Test
    fun nothingTypedAndNothingFoundAreEmpty() {
        assertEquals(emptyList<FoundSetting>(), settings.matching("  "))
        assertEquals(emptyList<FoundSetting>(), settings.matching("quantum"))
    }
}
