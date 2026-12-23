package dev.geode.ui.tour

import androidx.compose.ui.geometry.Rect
import org.junit.Assert.assertEquals
import org.junit.Test

class HintDropTest {
    private val names = Rect(0f, 270f, 300f, 320f)

    @Test
    fun aHintAboveThePageNamesStays() {
        assertEquals(0f, hintDrop(Rect(10f, 84f, 380f, 214f), names, GAP), 0f)
    }

    @Test
    fun aHintOverThePageNamesGoesUnderThem() {
        assertEquals(320f + GAP - 84f, hintDrop(Rect(10f, 84f, 380f, 300f), names, GAP), 0f)
    }

    @Test
    fun aHintBesideThePageNamesStays() {
        assertEquals(0f, hintDrop(Rect(310f, 84f, 700f, 300f), names, GAP), 0f)
    }

    @Test
    fun aScreenWithoutPageNamesLeavesTheHintAlone() {
        assertEquals(0f, hintDrop(Rect(10f, 84f, 380f, 300f), null, GAP), 0f)
    }

    private companion object {
        const val GAP = 8f
    }
}
