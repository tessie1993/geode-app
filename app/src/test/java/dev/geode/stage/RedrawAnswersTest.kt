package dev.geode.stage

import org.junit.Assert.assertEquals
import org.junit.Test

/** Android holds a window's picture back for each of these: one lost freezes it, one given twice breaks its count. */
class RedrawAnswersTest {
    private val answers = RedrawAnswers()
    private val ran = mutableListOf<String>()

    private fun ask(
        sequence: Long,
        name: String,
    ) = answers.ask(sequence) { ran += name }

    @Test
    fun aFrameAnswersEveryRequestUpToItsOwn() {
        ask(3, "first")
        ask(4, "second")
        ask(7, "third")
        assertEquals("nothing drawn yet", 0, answers.answerThrough(2))
        assertEquals(2, answers.answerThrough(4))
        assertEquals(listOf("first", "second"), ran)
        assertEquals(1, answers.answerThrough(9))
        assertEquals(listOf("first", "second", "third"), ran)
    }

    @Test
    fun theLimitAndTheSurfacesEndAnswerOnlyWhatIsStillOwed() {
        ask(1, "drawn")
        ask(2, "late")
        answers.answerThrough(1)
        assertEquals("the limit of a drawn one finds nothing", 0, answers.answerThrough(1))
        answers.answerAll()
        answers.answerAll()
        assertEquals("its frame comes after all", 0, answers.answerThrough(2))
        assertEquals(listOf("drawn", "late"), ran)
    }

    @Test
    fun anAnswerThatEndsTheSurfaceRunsNoOtherTwice() {
        answers.ask(1) {
            ran += "first"
            answers.answerAll()
        }
        ask(2, "second")
        answers.answerThrough(2)
        assertEquals(listOf("first", "second"), ran)
    }
}
