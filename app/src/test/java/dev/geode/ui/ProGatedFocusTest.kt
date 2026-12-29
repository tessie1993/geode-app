package dev.geode.ui

import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.test.junit4.v2.createComposeRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The layer over a locked Pro block takes every touch; a keyboard and a remote have to be kept out as well. */
@RunWith(RobolectricTestRunner::class)
class ProGatedFocusTest {
    @get:Rule
    val compose = createComposeRule()

    private lateinit var focus: FocusManager
    private lateinit var input: InputModeManager
    private val visited = mutableListOf<String>()

    private fun Modifier.named(name: String) = onFocusChanged { if (it.isFocused) visited += name }

    private fun show(unlocked: Boolean) {
        val lock = ProLock(unlocked = unlocked, free = emptySet(), onLocked = {})
        compose.setContent {
            focus = LocalFocusManager.current
            input = LocalInputModeManager.current
            MaterialTheme {
                CompositionLocalProvider(LocalProLock provides lock) {
                    Column {
                        Button({}, Modifier.named(BEFORE)) { Text(BEFORE) }
                        ProGated("Colours") {
                            OutlinedTextField("", {}, Modifier.named(FIELD))
                            Column(Modifier.focusGroup()) { Button({}, Modifier.named(NESTED)) { Text(NESTED) } }
                        }
                        Button({}, Modifier.named(AFTER)) { Text(AFTER) }
                    }
                }
            }
        }
    }

    private fun walk(direction: FocusDirection): List<String> {
        compose.runOnIdle { assertTrue("keys, not touch", input.requestInputMode(InputMode.Keyboard)) }
        repeat(STEPS) {
            compose.runOnIdle { focus.moveFocus(direction) }
            compose.waitForIdle()
        }
        return visited.distinct()
    }

    @Test
    fun tabPassesOverALockedBlock() {
        show(unlocked = false)
        assertEquals(listOf(BEFORE, AFTER), walk(FocusDirection.Next))
    }

    @Test
    fun aRemotePassesOverALockedBlock() {
        show(unlocked = false)
        assertEquals(listOf(BEFORE, AFTER), walk(FocusDirection.Down))
    }

    @Test
    fun anUnlockedBlockTakesTheFocus() {
        show(unlocked = true)
        assertEquals(listOf(BEFORE, FIELD, NESTED, AFTER), walk(FocusDirection.Next))
    }

    private companion object {
        const val BEFORE = "before"
        const val FIELD = "field"
        const val NESTED = "nested"
        const val AFTER = "after"
        const val STEPS = 5
    }
}
