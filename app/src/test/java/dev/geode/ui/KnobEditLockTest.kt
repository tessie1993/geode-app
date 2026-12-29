package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * "Add to knob" is a knob edit, Pro like the knob editor. The lock was asked once, when the dialog
 * opened, so a dialog left up while the trial ran out went on adding and removing links. These pin
 * the lock at the write itself and the dialog coming down with it.
 */
class KnobEditLockTest {
    private var paywalls = 0
    private val locked = ProLock(unlocked = false, free = setOf("Speed"), onLocked = { paywalls++ })
    private val unlocked = ProLock(unlocked = true, free = emptySet(), onLocked = { paywalls++ })

    @Test
    fun `an edit runs only while the knob editor is unlocked`() {
        var edits = 0
        assertTrue(unlocked.knobEdit { edits++ })
        assertEquals(1, edits)
        assertFalse(locked.knobEdit { edits++ })
        assertEquals("a stale dialog's tap changes nothing", 1, edits)
    }

    @Test
    fun `a free Basics control does not unlock knob edits`() {
        assertTrue(locked.allows("Speed"))
        assertFalse(locked.knobEdit {})
    }

    @Test
    fun `the dialog is up only while asked for and still unlocked`() {
        assertTrue(knobDialogShowing(asking = true, lock = unlocked))
        assertFalse(knobDialogShowing(asking = false, lock = unlocked))
        assertFalse("the entitlement lapsed under it", knobDialogShowing(asking = true, lock = locked))
        assertEquals("closing it is not an upsell", 0, paywalls)
    }
}
