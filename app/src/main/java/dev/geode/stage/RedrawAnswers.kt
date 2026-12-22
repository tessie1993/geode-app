package dev.geode.stage

/**
 * The `surfaceRedrawNeededAsync` callbacks still owed an answer, by the number the stage gave each request. Android
 * holds a window's first or resized picture back until it is told the surface has drawn, so each one runs exactly once:
 * it leaves here before it runs, whichever of the frame, the surface's end or the time limit comes first. One thread.
 */
internal class RedrawAnswers {
    private class Owed(
        val sequence: Long,
        val answer: Runnable,
    )

    private val owed = ArrayDeque<Owed>()

    /** Requests come in the order of their numbers. */
    fun ask(
        sequence: Long,
        answer: Runnable,
    ) {
        owed.addLast(Owed(sequence, answer))
    }

    /** Answers every request up to [sequence]; how many there were. */
    fun answerThrough(sequence: Long): Int {
        var answered = 0
        while (true) {
            val next = owed.firstOrNull() ?: break
            if (next.sequence > sequence) break
            owed.removeFirst()
            next.answer.run()
            answered++
        }
        return answered
    }

    /** No frame will come any more: the surface went, or the stage did. */
    fun answerAll() {
        answerThrough(Long.MAX_VALUE)
    }
}
