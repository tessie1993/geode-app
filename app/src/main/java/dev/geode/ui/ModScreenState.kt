package dev.geode.ui

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.setValue

internal enum class ModTab { LFOS, ENVELOPES, ASSIGNMENTS }

/** Where the modulation screens are, kept across rotation and process death. */
@Stable
internal class ModScreenState(
    open: Boolean = false,
    tab: Int = 0,
    lfo: Int = 0,
    env: Int = 0,
    row: Int = NO_ROW,
) {
    var open by mutableStateOf(open)
        private set

    var tab by mutableIntStateOf(tab)

    var lfo by mutableIntStateOf(lfo)

    var env by mutableIntStateOf(env)

    /** The assignment opened out, or [NO_ROW]. */
    var row by mutableIntStateOf(row)

    fun show() {
        open = true
    }

    fun close() {
        open = false
    }

    /** Opens the Assignments tab with assignment [index] opened out. */
    fun showRow(index: Int) {
        tab = ModTab.ASSIGNMENTS.ordinal
        row = index
        open = true
    }

    companion object {
        const val NO_ROW = -1

        val Saver =
            listSaver<ModScreenState, Int>(
                save = { listOf(if (it.open) 1 else 0, it.tab, it.lfo, it.env, it.row) },
                restore = { ModScreenState(it[0] == 1, it[1], it[2], it[3], it[4]) },
            )
    }
}
